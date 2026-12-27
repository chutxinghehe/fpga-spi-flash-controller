`timescale 1ns/1ps
module tb_top;
    reg clk=0,reset_n=0;
    reg [3:0] sw=4'hB,btn=0;
    wire [3:0] led;
    wire r,g,b,tx,cs_n;
    tri [3:0] dq;
    wire model_miso;
    reg [23:0] identity=24'h20BA18;
    reg [7:0] capture [0:4095];
    reg [7:0] received;
    integer chars=0,j,k,n,log_file,before_transactions;
    localparam integer BIT_NS=100;
    always #5 clk=~clk;
    // WRITE_ENABLE intentionally omitted: exercise the default hardware lock.
    top #(.SIMULATION(1),.HALF_DIV(4),.POWER_UP_CYCLES(20),
        .DEBOUNCE_CYCLES(8),.BUTTON_WINDOW_CYCLES(8),.CLOCK_HZ(1000000),.UART_BAUD(100000)) dut(
        clk,reset_n,sw,btn,led,r,g,b,tx,cs_n,dq);
    assign dq[1]=model_miso;
    flash_model flash(clk,cs_n,dut.sim_cclk,dq[0],model_miso,identity,
        1'b0,1'b0,1'b0,1'b0,1'b0);
    always begin
        @(negedge tx); #(BIT_NS/2);
        if(tx!==0) $fatal(1,"FAIL top UART start");
        for(j=0;j<8;j=j+1) begin #(BIT_NS); received[j]=tx; end
        #(BIT_NS); if(tx!==1) $fatal(1,"FAIL top UART stop");
        if(received==0) $fatal(1,"FAIL top UART NUL / formatter length");
        if(received==10 && (chars==0 || capture[chars-1]!==8'd13))
            $fatal(1,"FAIL top UART CR LF sequence");
        capture[chars]=received; chars=chars+1; $fwrite(log_file,"%c",received);
    end
    function integer contains;
        input [8*64-1:0] needle;
        input integer size;
        integer a,c,match;
        begin
            contains=0;
            for(a=0;a<=chars-size;a=a+1) begin
                match=1;
                for(c=0;c<size;c=c+1)
                    if(capture[a+c]!==needle[8*(size-1-c)+:8]) match=0;
                if(match) contains=1;
            end
        end
    endfunction
    task settle;
        begin
            repeat(3) @(negedge clk);
            wait(!dut.fc_busy && !dut.fc_done && !dut.report_busy && !dut.report_trigger &&
                !dut.boot_pending && !dut.collecting && !dut.request);
            repeat(3) @(negedge clk);
        end
    endtask
    task press;
        input [3:0] buttons;
        integer before_chars;
        begin
            before_chars=chars;
            @(negedge clk); btn=buttons;
            repeat(30) @(negedge clk); btn=0;
            settle;
            if(chars!=before_chars+141) $fatal(1,"FAIL UI report lost or duplicated");
        end
    endtask
    initial begin
        $dumpfile("tb_top.vcd"); $dumpvars(0,clk,reset_n,sw,btn,led,r,g,b,tx,cs_n,dq);
        log_file=$fopen("uart_decoded.log","wb");
        repeat(5) @(negedge clk); reset_n=1; settle;
        if(!dut.ready || {r,g,b}!==3'b001 || dq[3:2]!==2'b11)
            $fatal(1,"FAIL top startup ready / pins");
        if(flash.idle_edges!=8) $fatal(1,"FAIL top startup physical clocks");
        if(chars!=277 || !contains("JEDEC ID: 20 BA 18",18) ||
            !contains("WRITE PROTECTION: LOCKED",24) || !contains("SYSTEM READY",12))
            $fatal(1,"FAIL boot UART snapshot chars=%d",chars);
        $display("TOP PASS startup, pin directions, actual UART identification/status");
        before_transactions=flash.transaction_count;
        repeat(5) begin btn=1; @(negedge clk); btn=0; @(negedge clk); end
        repeat(30) @(negedge clk);
        if(flash.transaction_count!=before_transactions || dut.collecting) $fatal(1,"FAIL TC21 bounce accepted");
        $display("TC21 PASS short button bounces ignored");
        press(4'b0010);
        if(dut.report_error!=1 || !contains("WRITE PROTECTED",15) || {r,g,b}!==3'b100)
            $fatal(1,"FAIL TC26 erase lock report");
        press(4'b0100);
        if(dut.report_error!=1 || flash.wren_count!=0 || flash.mutation_count!=0 ||
            flash.transaction_count!=before_transactions) $fatal(1,"FAIL TC26 default lock emits bus mutation");
        if(dut.write_value!==8'h0B) $fatal(1,"FAIL switch zero extension");
        $display("TC26 PASS default write/erase lock, no WREN/PP/SE, UART WRITE PROTECTED");
        press(4'b0011);
        if(dut.report_error!=10 || flash.transaction_count!=before_transactions ||
            !contains("MULTIPLE BUTTONS",16)) $fatal(1,"FAIL TC22 multiple buttons");
        $display("TC22 PASS simultaneous buttons rejected with UART error");
        @(negedge clk); btn=1; repeat(6) @(negedge clk); btn=9;
        repeat(30) @(negedge clk); btn=0; settle;
        if(dut.report_error!=10 || flash.transaction_count!=before_transactions)
            $fatal(1,"FAIL skewed simultaneous buttons accepted");
        $display("TOP PASS staggered button presses within collection window rejected");
        flash.memory[65536]=8'h0B;
        press(4'b1000);
        if(led!==4'hB || dut.report_error!=0 || {r,g,b}!==3'b010 || !contains("DATA: 0B",8))
            $fatal(1,"FAIL read UI / UART");
        $display("TOP PASS read button, LED low nibble and UART data");
        press(4'b0001);
        if(dut.id!==24'h20BA18 || dut.report_error!=0) $fatal(1,"FAIL ID button");
        // A held button generates one request; busy-time presses are discarded.
        before_transactions=flash.transaction_count;
        @(negedge clk); btn=8; repeat(30) @(negedge clk);
        wait(dut.fc_busy); repeat(20) @(negedge clk); btn=4;
        repeat(30) @(negedge clk); btn=0; settle;
        if(flash.transaction_count!=before_transactions+1 || flash.wren_count!=0)
            $fatal(1,"FAIL busy-time input accepted");
        $display("TOP PASS busy-time button ignored");
        identity=24'h123456;
        @(negedge clk); reset_n=0; repeat(5) @(negedge clk); reset_n=1; settle;
        if(dut.ready || dut.report_error!=2 || {r,g,b}!==3'b100 ||
            !contains("JEDEC ID: 12 34 56",18) || !contains("FLASH: UNKNOWN",14) || !contains("SYSTEM ERROR",12))
            $fatal(1,"FAIL unknown Flash UART / UI");
        identity=24'h20BA18; press(1);
        if(!dut.ready || dut.report_error!=0) $fatal(1,"FAIL ID retry UI recovery");
        $display("TOP PASS unknown Flash UART reports actual ID/error and button retry recovers");
        $fclose(log_file);
        $display("REGRESSION PASS tb_top"); $finish;
    end
    initial begin #20000000; $fatal(1,"FAIL top simulation timeout"); end
endmodule
