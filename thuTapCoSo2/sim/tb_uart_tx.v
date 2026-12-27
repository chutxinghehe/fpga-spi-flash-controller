`timescale 1ns/1ps
module tb_uart_tx;
    reg clk=0, reset_n=0, start=0;
    reg [7:0] data;
    wire tx,busy,done;
    integer i,n;
    reg [7:0] received;
    localparam integer DIV=868;
    always #5 clk=~clk;
    uart_tx dut(clk,reset_n,start,data,tx,busy,done);
    task send_check;
        input [7:0] value;
        begin
            @(negedge clk); data=value; start=1;
            @(negedge tx); #(DIV*10/2);
            if(tx!==0) $fatal(1,"FAIL UART start");
            for(i=0;i<8;i=i+1) begin #(DIV*10); received[i]=tx; end
            #(DIV*10); if(tx!==1 || received!==value) $fatal(1,"FAIL UART 8N1 %h / %h",received,value);
            wait(done); @(negedge clk); start=0;
            // start is deliberately held busy; dropping it before next idle edge avoids reacceptance.
            @(negedge clk);
        end
    endtask
    initial begin
        $dumpfile("tb_uart_tx.vcd"); $dumpvars(0,tb_uart_tx);
        repeat(4) @(negedge clk); reset_n=1;
        @(negedge clk); if(tx!==1 || busy) $fatal(1,"FAIL UART reset");
        send_check(8'h00); send_check(8'hFF); send_check(8'hA5); send_check(8'h0B);
        $display("TC23 PASS UART 115200 baud, 8N1, four frames");
        $display("REGRESSION PASS tb_uart_tx"); $finish;
    end
    initial begin #1000000; $fatal(1,"FAIL simulation timeout"); end
endmodule
