`timescale 1ns/1ps
`include "flash_config.vh"
module flash_startup #(parameter integer HALF_DIV=`SPI_HALF_DIV,
    POWER_UP_CYCLES=`POWER_UP_CYCLES)(
    input wire clk, reset_n, eos, output reg sclk, output reg complete);
    reg [31:0] wait_count;
    reg [4:0] edges;
    wire tick;
    reg clocking;
    clock_enable #(.DIVISOR(HALF_DIV)) divider(clk,reset_n,clocking,tick);
    always @(posedge clk) begin
        if(!reset_n) begin wait_count<=0; edges<=0; sclk<=0; complete<=0; clocking<=0; end
        else if(!complete && eos) begin
            if(!clocking) begin
                if(wait_count==POWER_UP_CYCLES-1) clocking<=1;
                else wait_count<=wait_count+1'b1;
            end else if(tick) begin
                sclk<=!sclk;
                // Three CCLK handover cycles followed by eight idle cycles.
                if(edges==21) begin sclk<=0; clocking<=0; complete<=1; end
                else edges<=edges+1'b1;
            end
        end
    end
endmodule
