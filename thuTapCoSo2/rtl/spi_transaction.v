`timescale 1ns/1ps
// Owns CS; setup, hold and deselect intervals are each at least HALF_DIV clocks.
module spi_transaction #(parameter integer HALF_DIV=50, MAX_BYTES=16)(
    input wire clk, reset_n, start,
    input wire [7:0] opcode, input wire addressed, sending,
    input wire [23:0] address, input wire [16:0] length,
    input wire [MAX_BYTES*8-1:0] payload,
    output reg busy, done, output reg cs_n,
    output wire sclk, mosi, input wire miso,
    output reg rx_valid, output reg [7:0] rx_data,
    output reg [16:0] rx_index);
    localparam IDLE=0, SETUP=1, LAUNCH=2, WAIT_BYTE=3, HOLD=4, GAP=5;
    reg [2:0] state;
    reg [17:0] index, total;
    reg [2:0] header;
    localparam integer W=(HALF_DIV<2)?1:$clog2(HALF_DIV+1);
    reg [W-1:0] delay_count;
    reg byte_start;
    reg [7:0] byte_tx;
    wire byte_done, byte_busy;
    wire [7:0] byte_rx;
    spi_master #(.HALF_DIV(HALF_DIV)) spi(clk,reset_n,byte_start,byte_tx,
        byte_rx,byte_busy,byte_done,sclk,mosi,miso);
    // The caller holds the request fields stable until done.
    always @* begin
        if (index == 0) byte_tx=opcode;
        else if (header == 4 && index == 1) byte_tx=address[23:16];
        else if (header == 4 && index == 2) byte_tx=address[15:8];
        else if (header == 4 && index == 3) byte_tx=address[7:0];
        else if (sending && index-header < MAX_BYTES)
            byte_tx=payload[8*(index-header)+:8];
        else byte_tx=8'hFF;
    end
    always @(posedge clk) begin
        if (!reset_n) begin
            state<=IDLE; busy<=0; done<=0; cs_n<=1; byte_start<=0;
            index<=0; total<=0; header<=1; delay_count<=0;
            rx_valid<=0; rx_data<=0; rx_index<=0;
        end else begin
            done<=0; byte_start<=0; rx_valid<=0;
            case(state)
                IDLE: if(start) begin
                    busy<=1; cs_n<=0; index<=0;
                    header<=addressed?4:1; total<={1'b0,length}+(addressed?18'd4:18'd1);
                    delay_count<=HALF_DIV; state<=SETUP;
                end
                SETUP: if(delay_count==0) state<=LAUNCH; else delay_count<=delay_count-1'b1;
                LAUNCH: begin byte_start<=1; state<=WAIT_BYTE; end
                WAIT_BYTE: if(byte_done) begin
                    if(index>=header) begin
                        rx_valid<=1; rx_data<=byte_rx; rx_index<=index-header;
                    end
                    if(index+1==total) begin delay_count<=HALF_DIV; state<=HOLD; end
                    else begin index<=index+1'b1; state<=LAUNCH; end
                end
                HOLD: if(delay_count==0) begin cs_n<=1; delay_count<=HALF_DIV; state<=GAP; end
                      else delay_count<=delay_count-1'b1;
                GAP: if(delay_count==0) begin busy<=0; done<=1; state<=IDLE; end
                     else delay_count<=delay_count-1'b1;
                default: state<=IDLE;
            endcase
        end
    end
endmodule
