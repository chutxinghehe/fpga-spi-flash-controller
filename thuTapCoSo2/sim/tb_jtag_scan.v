`timescale 1ns/1ps
module tb_jtag_scan;
    reg tck=0, reset_n=0, cap=0,shift=0,upd=0,sel=0,tdi=0,dcap=0,dshift=0,dsel=0;
    reg [255:0] response=0;
    reg toggle=0;
    wire [255:0] command;
    wire command_toggle,tdo,dtdo;
    reg [15:0] start=16'h0120;
    wire [15:0] address;
    reg [7:0] memdata;
    reg [255:0] observed,packet;
    reg [95:0] stream;
    integer i;
    jtag_scan dut(reset_n,response,toggle,command,command_toggle,start,address,memdata,
        tck,cap,shift,upd,sel,tdi,tdo,dcap,dshift,dsel,dtdo);
    always @(posedge tck) memdata<=address[7:0]^8'hA6;
    task tick; begin #50; tck=1; #50; tck=0; end endtask
    initial begin
        $dumpfile("tb_jtag_scan.vcd"); $dumpvars(0,tb_jtag_scan);
        tick; reset_n=1;
        response={16'hD79F,16'h0001,8'h01,8'h00,24'h20BA18,8'h00,8'h80,8'h00,8'h01,152'b0};
        toggle=1; repeat(4) tick;
        sel=1; cap=1; tick; cap=0; shift=1;
        packet={16'hA79F,8'h06,16'h0123,216'b0};
        for(i=0;i<256;i=i+1) begin tdi=packet[i]; observed[i]=tdo; tick; end
        shift=0; upd=1; tick; upd=0; sel=0;
        if(observed!==response || command!==packet || command_toggle!==1) begin
            $display("observed=%h expected=%h command=%h packet=%h toggle=%b",observed,response,command,packet,command_toggle);
            $fatal(1,"FAIL JTAG mailbox or CDC response");
        end
        $display("JTAG PASS mailbox 256-bit capture/update and response handshake");
        dsel=1; dcap=1; tick; dcap=0; dshift=1;
        for(i=0;i<96;i=i+1) begin stream[i]=dtdo; tick; end
        dshift=0; dsel=0;
        if(stream[31:0]!==32'hB39A007E) $fatal(1,"FAIL JTAG stream header");
        for(i=0;i<8;i=i+1)
            if(stream[32+8*i+:8]!==((8'h20+i)^8'hA6)) $fatal(1,"FAIL JTAG stream byte %d actual %h",i,stream[32+8*i+:8]);
        $display("JTAG PASS synchronous BRAM prefetch, byte order and consecutive stream");
        reset_n=0; tick;
        if(command_toggle!==0 || command!==0) $fatal(1,"FAIL JTAG reset");
        $display("REGRESSION PASS tb_jtag_scan"); $finish;
    end
    initial begin #1000000; $fatal(1,"FAIL JTAG timeout"); end
endmodule
