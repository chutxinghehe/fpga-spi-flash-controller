`timescale 1ns/1ps
module debounce #(parameter integer STABLE_CYCLES = 1000000)(
    input wire clk, reset_n, noisy, output reg level, output reg rise);
    (* ASYNC_REG = "TRUE" *) reg [1:0] sync;
    localparam integer W = (STABLE_CYCLES < 2) ? 1 : $clog2(STABLE_CYCLES);
    reg [W-1:0] count;
    always @(posedge clk) begin
        if (!reset_n) begin sync <= 0; level <= 0; rise <= 0; count <= 0; end
        else begin
            sync <= {sync[0], noisy}; rise <= 0;
            if (sync[1] == level) count <= 0;
            else if (count == STABLE_CYCLES-1) begin
                level <= sync[1]; rise <= sync[1]; count <= 0;
            end else count <= count + 1'b1;
        end
    end
endmodule
