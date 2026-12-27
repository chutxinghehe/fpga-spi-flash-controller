`timescale 1ns/1ps
module uart_tx #(parameter integer CLOCK_HZ=100000000, BAUD=115200)(
    input wire clk, reset_n, start, input wire [7:0] data,
    output reg tx, busy, done);
    localparam integer DIV=(CLOCK_HZ+BAUD/2)/BAUD;
    localparam integer W=(DIV<2)?1:$clog2(DIV);
    reg [W-1:0] count;
    reg [9:0] frame;
    reg [3:0] bit_index;
    always @(posedge clk) begin
        if(!reset_n) begin tx<=1; busy<=0; done<=0; count<=0; frame<=10'h3FF; bit_index<=0; end
        else begin
            done<=0;
            if(!busy) begin
                tx<=1;
                if(start) begin frame<={1'b1,data,1'b0}; tx<=0; busy<=1; count<=0; bit_index<=0; end
            end else if(count==DIV-1) begin
                count<=0;
                if(bit_index==9) begin tx<=1; busy<=0; done<=1; end
                else begin bit_index<=bit_index+1'b1; frame<={1'b1,frame[9:1]}; tx<=frame[1]; end
            end else count<=count+1'b1;
        end
    end
endmodule
