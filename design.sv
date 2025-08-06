// Code your design here
module SPI_TOP( input clk, input rst, input wr, input [7:0] addr, input [7:0] din, 
    output done, output [7:0] d_out, output error
    );
    
    //master output wires
    wire cs, mosi_mst;
    // slave output wire
    wire ready, op_done;
    wire  [7:0]mosi_slv;
    
    SPI_controller DUT1(.clk(clk), .rst(rst), .wr(wr), .addr(addr), .din(din), .miso(mosi_slv), .op_done(op_done),
                        .ready(ready), .mosi(mosi_mst), .cs(cs), .done(done), .d_out(d_out), .error(error));
    SPI_mem DUT2(.clk(clk), .miso(mosi_mst), .rst(rst), .cs(cs), .ready(ready), .op_done(op_done), .mosi(mosi_slv));                    
     
endmodule

interface Dif();
  logic clk, rst, wr;
  logic [7:0] addr, din;
  logic done, error;
  logic [7:0] d_out;
endinterface

module SPI_controller( input clk, input rst, input wr, input [7:0] addr, input [7:0] din, input [7:0] miso,
                       input op_done, input ready, output logic cs, output logic mosi, output logic [7:0] d_out, output reg done,
                       output logic error);
                       
     logic [2:0] state;
     logic [16:0] din_reg;
     
     int count = 0;
     
     parameter idle = 3'd0, load = 3'd1, check_op = 3'd2, send_data = 3'd3, send_addr = 3'd4,check_ready = 3'd5,read_data = 3'd6 , raise_error = 3'd7;// mem_ready = 3'd8;
     
     always @(posedge clk)begin
        if(rst)begin
           state <= idle;
           cs <= 1'b1;
           mosi <= 0;
           error <= 1'b0;
           d_out <= 8'h00;
           done <= 1'b0;
        end else begin 
            case(state)
               idle : begin//0
                        done <= 1'b0;
                        if(cs) begin
                        state <= load;
                        
                        end else begin
                        state <= idle;
                        end
                      end
               load : begin//1
                      din_reg = {din, addr, wr};
                      state <= check_op;
                      end
               check_op : begin//2 
                            if(wr && (addr < 32)) begin
                                state <= send_data;
                                cs <= 1'b0;
                            end else if(~wr && (addr < 32))begin
                                cs <= 1'b0;
                                state <= send_addr;
                                count <= 1'b0;
                            end else begin
                                state <= raise_error;
                            end
                            
                          end
                send_data : begin//3
                            
                            
                            if(count <= 16)begin
                                mosi <= din_reg[count];
                                count <= count +1;
                                cs <= 1'b0;
                                state <= send_data;
                            end else begin
                                mosi<=1'b0;
                                cs <= 1'b1;
                                if(op_done)begin 
                                    //mosi <= 1'b0;
                                    count <= 1'b0;
                                    done <= 1'b1;
                                    state <= idle;
                                end else begin
                                    state <= send_data;
                                end
                                
                            end    
                            end
                send_addr: begin // 4in this state we only read the data and send to MOSI line
                           if(count <= 8)begin
                               mosi  <= din_reg[count];//just send the addr only to mosi with no addres or op
                               count <= count +1;
                               state <= send_addr;
                           end else begin
                               state <= check_ready;
                               count<= 1'b0;
                           end
                           end
                check_ready : begin//5
                              if (ready) begin
                               state <= read_data; 
                               count <= 0;
                               end else begin state <= check_ready;
                              end
                              end           
                read_data : begin//6
                             if(count < 1)begin
                                count <= count +1;
                                d_out <= miso;
                                state <= read_data;
                             end else begin
                                done <= 1'b1;
                                state <= idle;
                             end
                             end           
                raise_error: begin//7
                             state <= idle;
                             error <= 1'b1;
                             end
            endcase
        end 
     end
endmodule


module SPI_mem( input miso, input cs, input clk, input rst, output logic ready, output logic op_done, output logic [7:0] mosi
    );
    
    logic [7:0] mem[31:0];
    logic [15:0] temp_reg = 0;// thes hold the {[1-8]din, [9-16]addr]} from our din_reg
    
    logic [7:0] data_reg = 8'h00;
    logic [7:0] addr_reg = 8'h00;
    int count = 0;
    
    logic [2:0] state;
    parameter idle = 3'd0, check_op =3'd1, write_mem = 3'd2, read_addr = 3'd3, send_data = 3'd4;
    
    always @(posedge clk)begin
        if(rst)begin
        op_done <= 1'b0;
        mosi <= 1'b0;
        count <= 0;
        state <= idle;
        mem = '{default:8'b0};;
        end else begin
            case(state)
            idle : begin//0
                       if(!cs)begin
                           op_done <= 1'b0;
                           ready <= 1'b0;//new_line
                           state <= check_op;
                       end else begin
                           state <= idle;
                       end
                   end
            check_op : begin//1
                       if(miso)begin
                          state <= write_mem; 
                       end else if(miso == 1'b0) begin 
                          state <= read_addr;
                       end else begin
                           state <= check_op;
                       end
                       end  
            write_mem : begin//2
                        if(count <=15)begin
                            temp_reg[count] <= miso;
                            count <= count +1;
                            state <= write_mem;
                        end else begin
                            mem[temp_reg[7:0]] <= temp_reg[15:8];
                            op_done = 1'b1;
                            state <= idle;
                            count <= 0;
                            ready <= 1'b1;
                            //temp_reg <= 16'h0000; 
                        end
                        end  
            read_addr: begin
            //3
                       //if(!cs) begin
                       if(count <=7 )begin
                           addr_reg[count] <= miso;
                           //addr_reg[7:0] <= temp_reg[7:0];
                           count <= count +1;
                           state <= read_addr;
                       end else begin
                           data_reg <= mem[addr_reg];
                           ready <= 1'b1;
                           state <= send_data;
                           count <= 0;
                       end
                        
                       //end else begin
                           //state <= read_addr;
                       //end
                       end
            send_data: begin //4
                         ready <= 1'b0;
                         if(count < 1)begin
                           mosi <= data_reg;
                           count <= count +1;
                           state <= send_data;
                         end else begin
                           ready <= 1'b1;
                           state <= idle;
                           //op_done <= 1'b1;
                         end
                       end              
            endcase
        end
        
    end
endmodule

