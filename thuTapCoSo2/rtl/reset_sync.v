`timescale 1ns/1ps
module reset_sync(input wire clk, input wire async_reset_n, output wire reset_n);
    (* ASYNC_REG = "TRUE" *) reg [1:0] pipe = 0;
    always @(posedge clk or negedge async_reset_n)
        if (!async_reset_n) pipe <= 0;
        else pipe <= {pipe[0], 1'b1};
    assign reset_n = pipe[1];
endmodule
