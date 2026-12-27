`timescale 1ns/1ps
`include "flash_config.vh"
module tb_flash_controller;
    reg clk=0,reset_n=0,request=0;
    reg [2:0] operation=0;
    reg [24:0] address=25'h0FD0000;
    reg [16:0] length=1;
    reg [127:0] write_data=0;
    wire busy,done,ready,cs_n,raw_sclk,sclk,mosi,miso,eos;
    wire [3:0] error;
    wire [23:0] jedec_id;
    wire [7:0] status,flags,read_data;
    wire read_valid;
    wire [16:0] read_index;
    reg [23:0] identity=24'h20BA18;
    reg stuck_busy=0,reject_wren=0,corrupt_program=0,fail_program=0,fail_erase=0;
    reg [1:0] stuck_miso=0;
    wire model_miso;
    integer i,before_wren,before_mutation,before_transactions,read_count;
    reg [7:0] stream [0:255];
    always #5 clk=~clk;
    assign miso=(stuck_miso==1)?1'b1:(stuck_miso==2)?1'b0:(stuck_miso==3)?1'bz:model_miso;
    startup_wrapper #(.SIMULATION(1)) wrapper(clk,reset_n,raw_sclk,eos,sclk);
    flash_controller #(.WRITE_ENABLE(1),.HALF_DIV(4),.POWER_UP_CYCLES(20),
        .PROGRAM_TIMEOUT(10000),.ERASE_TIMEOUT(20000)) dut(
        clk,reset_n,eos,request,operation,address,length,write_data,busy,done,ready,error,
        jedec_id,status,flags,read_data,read_valid,read_index,cs_n,raw_sclk,mosi,miso);
    flash_model flash(clk,cs_n,sclk,mosi,model_miso,identity,stuck_busy,reject_wren,
        corrupt_program,fail_program,fail_erase);
    always @(posedge clk) if(read_valid) begin
        if(read_index<256) stream[read_index]=read_data;
        read_count=read_count+1;
    end
    task expect_error;
        input [3:0] expected;
        begin if(error!==expected) $fatal(1,"FAIL op=%d expected error %d actual %d",operation,expected,error); end
    endtask
    task command;
        input [2:0] op;
        input [24:0] a;
        input [16:0] n;
        input [127:0] data;
        begin
            wait(!busy); @(negedge clk);
            read_count=0; operation=op; address=a; length=n; write_data=data; request=1;
            @(negedge clk); request=0;
            wait(done); @(negedge clk);
        end
    endtask
    task reset_controller;
        begin
            @(negedge clk); reset_n=0; request=0;
            repeat(5) @(negedge clk);
            if(cs_n!==1 || raw_sclk!==0 || ready!==0) $fatal(1,"FAIL controller reset outputs");
            reset_n=1; wait(done); @(negedge clk);
        end
    endtask
    task no_mutation;
        begin
            if(flash.wren_count!=before_wren || flash.mutation_count!=before_mutation)
                $fatal(1,"FAIL forbidden mutation emitted");
        end
    endtask
    initial begin
        $dumpfile("tb_flash_controller.vcd");
        $dumpvars(0,clk,reset_n,request,operation,address,length,busy,done,ready,error,
            jedec_id,status,flags,read_data,read_valid,read_index,cs_n,sclk,raw_sclk,mosi,miso);
        read_count=0;
        repeat(5) @(negedge clk); reset_n=1;
        wait(done); @(negedge clk); expect_error(0);
        if(!ready || jedec_id!==24'h20BA18 || status!==0 || flags!==8'h80) $fatal(1,"FAIL identification");
        if(flash.idle_edges!=8 || flash.wren_count!=0 || flash.mutation_count!=0)
            $fatal(1,"FAIL TC04 startup idle clocks got %0d",flash.idle_edges);
        $display("TC04 PASS exactly eight external idle clocks after three handover cycles");
        $display("TC05 PASS JEDEC ID 20BA18");
        command(`OP_STATUS,0,1,0); expect_error(0);
        if(status!==0) $fatal(1,"FAIL TC06 status");
        $display("TC06 PASS status register");
        for(i=0;i<4;i=i+1) flash.memory[65536+i]=8'hA0+i;
        command(`OP_READ,25'h0FD0000,4,0); expect_error(0);
        if(read_count!=4) $fatal(1,"FAIL TC07 read length");
        for(i=0;i<4;i=i+1) if(stream[i]!==8'hA0+i) $fatal(1,"FAIL TC07 read byte %d",i);
        $display("TC07 PASS four-byte continuous-CS read");
        flash.memory[0]=8'h96; flash.memory[131071]=0;
        before_wren=flash.wren_count;
        command(`OP_ERASE,25'h0FD0000,1,0); expect_error(0);
        if(flash.wren_count!=before_wren+1 || flash.wel || flash.erase_count!=1)
            $fatal(1,"FAIL TC08 WREN / WEL");
        if(flash.memory[0]!==8'h96 || flash.read_memory(0)!==8'h5A || flash.read_memory(24'hFE0000)!==8'hA5)
            $fatal(1,"FAIL TC09 erase affected neighbor");
        for(i=65536;i<131072;i=i+1) if(flash.memory[i]!==8'hFF) $fatal(1,"FAIL TC09 erase data");
        $display("TC08 PASS WREN checked through WEL before mutation");
        $display("TC09 PASS erase full 64 KiB sector, neighbors intact");
        command(`OP_READ,25'h0FD0000,4,0); expect_error(0);
        for(i=0;i<4;i=i+1) if(stream[i]!==8'hFF) $fatal(1,"FAIL TC10 erased read");
        $display("TC10 PASS erased data FF");
        command(`OP_PROGRAM,25'h0FD0000,1,128'h0B); expect_error(0);
        if(flash.read_memory(24'hFD0000)!==8'h0B) $fatal(1,"FAIL TC11 program");
        $display("TC11 PASS program 0B");
        command(`OP_READ,25'h0FD0000,1,0); expect_error(0);
        if(read_data!==8'h0B || read_count!=1) $fatal(1,"FAIL TC12 readback");
        $display("TC12 PASS readback 0B");
        command(`OP_PROGRAM,25'h0FD0010,4,128'h0B3CA55A); expect_error(0);
        command(`OP_READ,25'h0FD0010,4,0); expect_error(0);
        if(stream[0]!==8'h5A || stream[1]!==8'hA5 || stream[2]!==8'h3C || stream[3]!==8'h0B)
            $fatal(1,"FAIL TC13 multibyte program verify");
        $display("TC13 PASS multibyte program and automatic verification");
        command(`OP_PROGRAM,25'h0FD00F0,16,128'h0123456789ABCDEFFEDCBA9876543210); expect_error(0);
        command(`OP_READ,25'h0FD00F0,16,0); expect_error(0);
        if(read_count!=16 || stream[0]!==8'h10 || stream[15]!==8'h01) $fatal(1,"FAIL page end valid transfer");
        $display("EXTRA PASS maximum configured payload ending exactly on page boundary");
        before_wren=flash.wren_count; before_mutation=flash.mutation_count;
        command(`OP_PROGRAM,0,1,128'h0B); expect_error(`ERR_ADDRESS); no_mutation;
        command(`OP_ERASE,25'h0FE0000,1,0); expect_error(`ERR_ADDRESS); no_mutation;
        command(`OP_READ,25'h1000000,1,0); expect_error(`ERR_ADDRESS);
        command(`OP_READ,25'h0FFFFFF,2,0); expect_error(`ERR_ADDRESS);
        command(`OP_READ,25'h0FD0000,0,0); expect_error(`ERR_ADDRESS);
        $display("TC16 PASS boot/reserved/out-of-range protection and widened upper bound");
        command(`OP_PROGRAM,25'h0FD00FF,2,128'h0B0B); expect_error(`ERR_BOUNDARY); no_mutation;
        $display("TC27 PASS page crossing rejected before WREN");
        command(`OP_ERASE,25'h0FD0001,1,0); expect_error(`ERR_ADDRESS); no_mutation;
        command(`OP_ERASE,25'h0FD0000,2,0); expect_error(`ERR_BOUNDARY); no_mutation;
        $display("TC28 PASS full-sector range and alignment protection");
        command(`OP_PROGRAM,25'h0FD0000,1,128'hFF); expect_error(`ERR_NEEDS_ERASE); no_mutation;
        if(flash.read_memory(24'hFD0000)!==8'h0B) $fatal(1,"FAIL TC24 data changed");
        $display("TC24 PASS erase-required write rejected without automatic erase");
        corrupt_program=1;
        command(`OP_PROGRAM,25'h0FD0020,1,128'h0B); expect_error(`ERR_VERIFY);
        corrupt_program=0;
        $display("TC29 PASS corruption detected by automatic readback");
        fail_program=1;
        command(`OP_PROGRAM,25'h0FD0021,1,128'h0B); expect_error(`ERR_FLAGS);
        fail_program=0; flash.fsr=8'h80;
        fail_erase=1;
        command(`OP_ERASE,25'h0FD0000,1,0); expect_error(`ERR_FLAGS);
        fail_erase=0; flash.fsr=8'h80;
        $display("EXTRA PASS Micron program and erase error flags");
        reject_wren=1; before_mutation=flash.mutation_count;
        command(`OP_PROGRAM,25'h0FD0022,1,128'h0B); expect_error(`ERR_WEL);
        if(flash.mutation_count!=before_mutation) $fatal(1,"FAIL WEL rejection mutated");
        reject_wren=0;
        $display("EXTRA PASS missing WEL blocks program");
        stuck_busy=1;
        command(`OP_PROGRAM,25'h0FD0030,1,128'h0B); expect_error(`ERR_TIMEOUT);
        if(ready) $fatal(1,"FAIL timeout leaves ready");
        stuck_busy=0; repeat(500) @(negedge clk);
        $display("TC15 PASS bounded busy timeout");
        reset_controller; expect_error(0);
        command(`OP_READ,25'h0FD0000,1,0); expect_error(0);
        if(read_data!==8'h0B) $fatal(1,"FAIL TC25 persistence");
        $display("TC25 PASS data survives controller reset");
        identity=24'h123456; reset_controller; expect_error(`ERR_ID);
        if(ready) $fatal(1,"FAIL TC17 unknown ID accepted");
        $display("TC17 PASS unknown identity rejected");
        identity=24'h20BA18;
        stuck_miso=1; reset_controller; expect_error(`ERR_ID);
        if(jedec_id!==24'hFFFFFF) $fatal(1,"FAIL TC18 stuck high not detected");
        $display("TC18 PASS MISO stuck high");
        stuck_miso=2; reset_controller; expect_error(`ERR_ID);
        if(jedec_id!==0) $fatal(1,"FAIL TC19 stuck low not detected");
        $display("TC19 PASS MISO stuck low");
        stuck_miso=3; reset_controller; expect_error(`ERR_ID);
        if(ready) $fatal(1,"FAIL floating MISO accepted");
        $display("EXTRA PASS disconnected floating MISO rejected, no unknown-as-success");
        stuck_miso=0;
        command(`OP_ID,0,1,0); expect_error(0);
        if(!ready || jedec_id!==24'h20BA18) $fatal(1,"FAIL TC30 recovery");
        $display("TC30 PASS startup identification failure and manual ID retry recovery");
        // Deliberately abort a byte: model timing assertions are disabled only for this reset.
        @(negedge clk); operation=`OP_READ; address=25'h0FD0000; length=64; request=1;
        @(negedge clk); request=0; wait(!cs_n); repeat(12) @(negedge clk);
        flash.timing_checks=0; reset_n=0; repeat(5) @(negedge clk);
        if(cs_n!==1 || raw_sclk!==0 || ready!==0) $fatal(1,"FAIL TC20 reset abort");
        flash.timing_checks=1; reset_n=1; wait(done); @(negedge clk); expect_error(0);
        command(`OP_READ,25'h0FD0000,1,0); expect_error(0);
        if(read_data!==8'h0B) $fatal(1,"FAIL TC20 data after abort");
        $display("TC20 PASS reset during transaction and recovery");
        stuck_busy=1;
        command(`OP_ERASE,25'h0FD0000,1,0); expect_error(`ERR_TIMEOUT);
        stuck_busy=0; repeat(1500) @(negedge clk);
        reset_controller; expect_error(0);
        $display("EXTRA PASS erase busy timeout and reidentification");
        $display("REGRESSION PASS tb_flash_controller"); $finish;
    end
    initial begin #200000000; $fatal(1,"FAIL controller simulation timeout"); end
endmodule
