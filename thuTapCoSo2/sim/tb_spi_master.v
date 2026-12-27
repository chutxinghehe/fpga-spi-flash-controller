`timescale 1ns/1ps
module tb_spi_master;
    reg clk=0, reset_n=0, start=0;
    reg [7:0] tx_data=0;
    wire [7:0] rx_data;
    wire busy, done, sclk, mosi;
    reg miso=1;
    reg [7:0] observed=0, expected_rx=8'h3C;
    integer edges=0, n;
    time last_edge=0;
    always #5 clk=~clk;
    spi_master #(.HALF_DIV(50)) dut(clk,reset_n,start,tx_data,rx_data,busy,done,sclk,mosi,miso);
    always @(posedge sclk) begin
        if(edges>0 && $time-last_edge!=1000) $fatal(1,"FAIL SPI frequency");
        last_edge=$time; observed={observed[6:0],mosi}; edges=edges+1;
    end
    always @(negedge sclk) if(busy) miso=expected_rx[7-(edges%8)];
    initial begin
        $dumpfile("tb_spi_master.vcd"); $dumpvars(0,tb_spi_master);
        repeat(4) @(negedge clk); reset_n=1;
        @(negedge clk);
        if(sclk!==0 || busy!==0 || done!==0) $fatal(1,"FAIL TC01 reset");
        $display("TC01 PASS reset");
        tx_data=8'hA5; miso=expected_rx[7]; start=1;
        @(negedge clk); start=0;
        wait(done); @(negedge clk);
        if(observed!==8'hA5 || edges!=8 || sclk!==0) $fatal(1,"FAIL TC02 transmit / edge count");
        if(rx_data!==8'h3C) $fatal(1,"FAIL TC03 receive got %h",rx_data);
        $display("TC02 PASS SPI transmit, eight 1 MHz cycles, MSB first");
        $display("TC03 PASS SPI receive");
        @(negedge clk); if(done) $fatal(1,"FAIL done not a pulse");
        edges=0; last_edge=0; start=1; @(negedge clk); start=0;
        repeat(100) @(negedge clk); reset_n=0;
        @(negedge clk); if(busy || sclk || done) $fatal(1,"FAIL reset abort");
        $display("REGRESSION PASS tb_spi_master"); $finish;
    end
    initial begin #100000; $fatal(1,"FAIL simulation timeout"); end
endmodule
