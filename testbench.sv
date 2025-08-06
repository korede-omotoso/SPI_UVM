// Code your testbench here
// or browse Examples
`include "uvm_macros.svh"
 import uvm_pkg::*;
 

typedef enum bit[2:0]{readd = 0, writed = 1, rstdut = 2, writeerr = 3, 							  readerr = 4} op_mode;  
class transaction extends uvm_sequence_item;
  rand op_mode op;
  rand bit [7:0] din;
  randc bit [7:0] addr;
  rand  bit wr;
  		bit clk;
  		bit rst;
  		bit done;
  		bit error;
  bit [7:0] d_out;
  
  `uvm_object_utils_begin(transaction)
  `uvm_field_int(din, UVM_ALL_ON)
  `uvm_field_int(addr, UVM_ALL_ON)
  `uvm_field_int(wr, UVM_ALL_ON)
  `uvm_field_int(clk, UVM_ALL_ON)
  `uvm_field_int(rst, UVM_ALL_ON)
  `uvm_field_int(done, UVM_ALL_ON)
  `uvm_field_int(error, UVM_ALL_ON)
  `uvm_field_int(d_out, UVM_ALL_ON)
  `uvm_field_enum(op_mode,op, UVM_DEFAULT)
  `uvm_object_utils_end
  
  function new(string path = "transaction");
    super.new(path);
  endfunction
  
  constraint addr_c{ addr >= 10;
                    addr <32; };
    
endclass

class read_data extends uvm_sequence#(transaction);
  `uvm_object_utils(read_data)
  
  transaction tr;
  
  function new(string path = "read_data");
    super.new(path);
  endfunction
  
  virtual task body();
    repeat(5)begin
      tr = transaction ::type_id::create("tr");
      start_item(tr);
      assert(tr.randomize());
      `uvm_info("SEQ", "the read_data sequence has started", UVM_NONE);
      tr.op = readd;
      finish_item(tr);
    end
  endtask
  
endclass

class write_data extends uvm_sequence#(transaction);
  `uvm_object_utils(write_data)
  
  transaction tr;
  
  function new(string path = "write_data");
    super.new(path);
  endfunction
  
  virtual task body();
    repeat(5)begin
      tr = transaction ::type_id::create("tr");
      start_item(tr);
      assert(tr.randomize());
      `uvm_info("SEQ", "the read_data sequence has started", UVM_NONE);
      tr.op = writed;
      finish_item(tr);
    end
  endtask
  
endclass

class driver extends uvm_driver#(transaction);
  `uvm_component_utils(driver)
  
  transaction tr;
  virtual Dif aif;
  
  function new(input string path = "driver", uvm_component parent = null);
    super.new(path, parent);
  endfunction
  
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    tr = transaction::type_id::create("tr");
    `uvm_info("DRV","send stimulis into the DUT interface",UVM_NONE);
    if(!uvm_config_db#(virtual Dif)::get(this,"","aif",aif))//uvm_test_top.env.agent.drv.aif
      `uvm_error("drv","Unable to access Interface");
  endfunction
  
  // create 2 task for the driver. to start the stimuli we need to first rst high the drive the seqr stimuli
  //remember driver on drives the input 
  
  task rst_dut();
    repeat(5)begin
      tr.rst <= 1'b1;
   	  tr.wr <= 1'b0;
   	  tr.din <= 8'h00;
      tr.addr <= 8'h00;
      @(posedge aif.clk);
    end
    
  endtask
  
  task run_dut();
    rst_dut();
    forever begin
      seq_item_port.get_next_item(tr);
      if(tr.op == readd)begin
        aif.din <= tr.din;
        aif.addr <= tr.addr;
        aif.wr <= 1'b0;
        aif.rst<= 1'b0;
        @(posedge aif.clk);
      end
      else if(tr.op == writed)begin
        aif.din <= tr.din;
        aif.addr <= tr.addr;
        aif.wr <= 1'b1;
        aif.rst<= 1'b0;
        @(posedge aif.clk);
      end
      seq_item_port.item_done();
    end
  endtask
  
  virtual task run_phase(uvm_phase phase);
    run_dut;
  endtask
  
endclass
  
class mon extends uvm_monitor;
  `uvm_component_utils(mon)
  
  transaction tr;
  virtual Dif aif;
  uvm_analysis_port#(transaction) send; 
  
  function new(input string path = "mon", uvm_component parent = null);
    super.new(path, parent);
  endfunction
  
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    tr = transaction::type_id::create("tr");
    send = new("send", this);
    `uvm_info("MON","send stimulis into the DUT interface",UVM_NONE);
    if(!uvm_config_db#(virtual Dif)::get(this,"","aif",aif))//uvm_test_top.env.agent.drv.aif
      `uvm_error("drv","Unable to access Interface");
  endfunction
  
  virtual task run_phase(uvm_phase phase);
    forever begin
      @(posedge aif.clk);
      if(aif.rst)begin
        tr.op = rstdut;
        send.write(tr);
      end else if(aif.wr && !aif.rst) begin //write op_mode
        tr.op = writed;//update the op_mode to be used in scoreboard test
        tr.din = aif.din;
        tr.addr = aif.addr;
        tr.done = aif.done;
        tr.d_out = aif.d_out;
        tr.error = aif.error;
        send.write(tr);
      end else if(!aif.wr && !aif.rst) begin//read op_mode
        tr.op = readd;//update again if you remember from the code this is how we read
        tr.din = aif.din;
        tr.addr = aif.addr;
        tr.done = aif.done;
        tr.d_out = aif.d_out;
        tr.error = aif.error;
        send.write(tr);
      end
      
    end
  endtask
 
endclass

class sco extends uvm_scoreboard;
  `uvm_component_utils(sco)
  
  transaction tr;
  virtual Dif aif;
  uvm_analysis_imp#(transaction, sco) recv; 
  
  function new(input string path = "sco", uvm_component parent = null);
    super.new(path, parent);
  endfunction
  
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    //tr = transaction::type_id::create("tr");
    recv = new("recv", this);
  endfunction
  
  virtual function void write(transaction tr);
    bit [31:0] temp_addr = 0;// we are using 32 bit to store the addr because its an int in 
    bit [31:0] temp_d_out =0;  //the factory
    bit [31:0] temp_mem[32] = '{default:8'b0};;
    
    // we use the op_mode to test run the values on the score baord
    
    if(tr.op == rstdut)begin
      `uvm_info("SCO","op has started reset enable",UVM_NONE);
      
    end else if(tr.op == writed) begin
      if(tr.error) begin
        `uvm_error("SCO","We have an error int the write code");
      end else begin
        temp_addr = tr.addr;
        temp_mem[temp_addr] = tr.din;
        `uvm_info("SCO",$sformatf("MEM has recieved addr = %0d, din = %0d", tr.addr,tr.din) , UVM_NONE);
      end 
    end else if(tr.op == readd) begin
      if(tr.error) begin
        `uvm_error("SCO","We have an error int the write code");
      end else begin
        temp_d_out = tr.d_out;
        if ( temp_d_out == temp_mem[tr.addr]) begin
          `uvm_info("SCO",$sformatf("DUT has recieved d_out = %0d", tr.d_out) , UVM_NONE);
        end else begin
          `uvm_info("SCO","data not recieved by memory",UVM_NONE);
        end
      end 
    end
    
  endfunction
  
endclass

class agent extends uvm_agent;
  `uvm_component_utils(agent)
  
  mon m;
  driver d;
  uvm_sequencer#(transaction) seqr;
  
  
  function new(input string path = "agent", uvm_component parent = null);
    super.new(path, parent);
  endfunction
  
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    m = mon::type_id::create("m", this);
    d = driver::type_id::create("d", this);
    seqr = uvm_sequencer#(transaction)::type_id::create("seqr", this);
  endfunction
  
  virtual function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    d.seq_item_port.connect(seqr.seq_item_export);
  endfunction
  
endclass  

class env extends uvm_env;
  `uvm_component_utils(env)
  
  agent a;
  sco   s;
  
  function new(input string path = "env", uvm_component parent = null);
    super.new(path, parent);
  endfunction
  
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    a = agent::type_id::create("a", this);
    s = sco::type_id::create("sco", this);
  endfunction
  
  virtual function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    a.m.send.connect(s.recv);
  endfunction
  
endclass

class test extends uvm_test;
  `uvm_component_utils(test)
  
  env e;
  read_data rrd;
  write_data wrd;
  
  function new(input string path = "test", uvm_component parent = null);
    super.new(path, parent);
  endfunction
  
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    e = env::type_id::create("e", this);
    rrd = read_data::type_id::create("rrd");
    wrd = write_data::type_id::create("wrd");
  endfunction
  
  virtual task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    wrd.start(e.a.seqr);
    #20;
    rrd.start(e.a.seqr);
    #100;
    phase.drop_objection(this);//always and this in the objection raise and drop method
  endtask
endclass






module tb;

  
  Dif aif();//() is a must
  
  SPI_TOP DUT(.din(aif.din), .addr(aif.addr), .clk(aif.clk), .rst(aif.rst), .wr(aif.wr), .done(aif.done), .d_out(aif.d_out), .error(aif.error));
  
  always #10 aif.clk = ~aif.clk;
  
  initial begin 
    aif.clk = 1'b0;
    uvm_config_db#(virtual Dif)::set(null, "*", "aif", aif);//virtual is need 
    run_test("test");
    $display(" ");
    #100;
    $display("done");
  end
  initial begin
    $dumpfile("dump.vcd");
    $dumpvars;
  end
endmodule



  
  
    
  
  