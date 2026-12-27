`timescale 1ns/1ps
// Mode 0, MSB first. HALF_DIV >= 4 accommodates the MISO synchronizer.
module spi_master #(parameter integer HALF_DIV = 50)(
    input wire clk, reset_n, start, input wire [7:0] tx_data,
    output reg [7:0] rx_data, output reg busy, done, sclk, mosi,
    input wire miso);
    wire tick;
    reg [7:0] tx_shift, rx_shift;
    reg [2:0] bit_index;
    (* ASYNC_REG = "TRUE" *) reg [1:0] miso_sync;
    clock_enable #(.DIVISOR(HALF_DIV)) divider(clk,reset_n,busy,tick);
    always @(posedge clk) begin
        if (!reset_n) begin
            rx_data <= 0; busy <= 0; done <= 0; sclk <= 0; mosi <= 1;
            tx_shift <= 0; rx_shift <= 0; bit_index <= 0; miso_sync <= 0;
        end else begin
            miso_sync <= {miso_sync[0], miso}; done <= 0;
            if (!busy) begin
                sclk <= 0;
                if (start) begin
                    busy <= 1; tx_shift <= tx_data; mosi <= tx_data[7];
                    rx_shift <= 0; bit_index <= 7;
                end
            end else if (tick) begin
                if (!sclk) begin sclk <= 1; rx_shift <= {rx_shift[6:0],miso_sync[1]}; end
                else begin
                    sclk <= 0;
                    if (bit_index == 0) begin busy <= 0; done <= 1; rx_data <= rx_shift; end
                    else begin
                        bit_index <= bit_index - 1'b1;
                        tx_shift <= {tx_shift[6:0],1'b1}; mosi <= tx_shift[6];
                    end
                end
            end
        end
    end
endmodule
