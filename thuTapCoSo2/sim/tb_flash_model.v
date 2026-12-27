`timescale 1ns/1ps
module tb_flash_model;
    reg clk=0,cs_n=1,sclk=0,mosi=1;
    wire miso;
    reg [7:0] received;
    integer i;
    always #5 clk=~clk;
    flash_model flash(clk,cs_n,sclk,mosi,miso,24'h20BA18,1'b0,1'b0,1'b0,1'b0,1'b0);
    task byte_transfer;
        input [7:0] value;
        integer b;
        begin
            for(b=7;b>=0;b=b-1) begin
                mosi=value[b]; #50; sclk=1; received[b]=miso; #50; sclk=0;
            end
        end
    endtask
    task select_flash; begin #100; cs_n=0; #100; end endtask
    task deselect_flash; begin #100; cs_n=1; #100; end endtask
    initial begin
        $dumpfile("tb_flash_model.vcd"); $dumpvars(0,tb_flash_model.clk,tb_flash_model.cs_n,tb_flash_model.sclk,tb_flash_model.mosi,tb_flash_model.miso);
        select_flash; byte_transfer(8'h02); byte_transfer(8'hFD); byte_transfer(0);
        byte_transfer(0); byte_transfer(8'h0B); deselect_flash;
        if(flash.read_memory(24'hFD0000)!==8'hFF || flash.mutation_count!=0)
            $fatal(1,"FAIL TC14 program without WEL changed Flash");
        $display("TC14 PASS program without WEL ignored");
        select_flash; byte_transfer(8'h06); deselect_flash;
        select_flash; byte_transfer(8'h02); byte_transfer(8'hFD); byte_transfer(0);
        byte_transfer(0); byte_transfer(8'h0B); deselect_flash;
        repeat(500) @(negedge clk);
        if(flash.read_memory(24'hFD0000)!==8'h0B) $fatal(1,"FAIL model program");
        select_flash; byte_transfer(8'h06); deselect_flash;
        select_flash; byte_transfer(8'h02); byte_transfer(8'hFD); byte_transfer(0);
        byte_transfer(0); byte_transfer(8'hFF); deselect_flash;
        repeat(500) @(negedge clk);
        if(flash.read_memory(24'hFD0000)!==8'h0B) $fatal(1,"FAIL NOR one-to-zero rule");
        $display("MODEL PASS independent NOR AND programming");
        $display("REGRESSION PASS tb_flash_model"); $finish;
    end
    initial begin #1000000; $fatal(1,"FAIL model timeout"); end
endmodule
