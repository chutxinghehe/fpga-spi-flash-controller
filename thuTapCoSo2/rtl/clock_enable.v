`timescale 1ns/1ps
module clock_enable #(parameter integer DIVISOR = 50)(
    input wire clk, reset_n, enable, output wire tick);
    localparam integer W = (DIVISOR < 2) ? 1 : $clog2(DIVISOR);
    reg [W-1:0] count;
    assign tick = enable && (count == DIVISOR-1);
    always @(posedge clk) begin
        if (!reset_n || !enable || tick) count <= 0;
        else count <= count + 1'b1;
    end
endmodule
