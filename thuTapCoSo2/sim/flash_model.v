`timescale 1ns/1ps
// Independent pin-level Micron profile. No DUT headers or FSM dependencies.
// Two physical 64 KiB sectors are backed, plus boot/reserved sentinels.
module flash_model #(parameter integer PROGRAM_CYCLES=400, ERASE_CYCLES=1000)(
    input wire clk, cs_n, sclk, mosi, output wire miso,
    input wire [23:0] identity, input wire stuck_busy, reject_wren,
    corrupt_program, fail_program, fail_erase);
    reg [7:0] memory [0:131071];
    reg [7:0] page [0:255];
    reg [7:0] command, shift_in, output_byte, fsr;
    reg wel, wip, miso_reg;
    reg [23:0] addr;
    integer bit_count, byte_count, page_count, busy_remaining;
    integer i, a, base, mutation_count, wren_count, erase_count, program_count;
    integer transaction_count, selected_edges, idle_edges;
    time last_rising, last_falling, last_cs_rise, last_mosi_change, last_cs_fall;
    reg timing_checks;
    assign #7 miso=cs_n?1'bz:miso_reg;
    function [7:0] read_memory;
        input integer address;
        begin
            if(address>=24'hFC0000 && address<24'hFE0000) read_memory=memory[address-24'hFC0000];
            else if(address==0) read_memory=8'h5A;
            else if(address==24'hFE0000) read_memory=8'hA5;
            else read_memory=8'hFF;
        end
    endfunction
    initial begin
        for(i=0;i<131072;i=i+1) memory[i]=8'hFF;
        command=0; shift_in=0; output_byte=8'hFF; fsr=8'h80;
        wel=0; wip=0; miso_reg=1; addr=0; bit_count=0; byte_count=0;
        page_count=0; busy_remaining=0; mutation_count=0; wren_count=0;
        erase_count=0; program_count=0; transaction_count=0; selected_edges=0; idle_edges=0;
        last_rising=0; last_falling=0; last_cs_rise=0; last_mosi_change=0; last_cs_fall=0; timing_checks=1;
    end
    // A controller reset is deliberately absent from this model.
    always @(posedge clk) begin
        if(wip && !stuck_busy) begin
            if(busy_remaining==0) begin wip=0; fsr[7]=1; end
            else busy_remaining=busy_remaining-1;
        end
    end
    always @(mosi) begin
        if(timing_checks && !cs_n && last_rising>0 && $time-last_rising<3)
            $fatal(1,"FAIL MOSI hold");
        last_mosi_change=$time;
    end
    always @(negedge cs_n) begin
        if(timing_checks && $time>0 && sclk!==0) $fatal(1,"FAIL CS asserted while SCLK high");
        if(timing_checks && last_cs_rise>0 && $time-last_cs_rise<((command==8'h03 || command==8'h9F || command==8'h05 || command==8'h70)?20:50))
            $fatal(1,"FAIL CS high interval");
        last_cs_fall=$time;
        command=0; shift_in=0; addr=0; bit_count=0; byte_count=0; page_count=0;
        selected_edges=0; output_byte=8'hFF; miso_reg=1;
        transaction_count=transaction_count+1;
    end
    always @(posedge sclk) begin
        last_rising=$time;
        if(cs_n) idle_edges=idle_edges+1;
        else begin
            if(timing_checks && selected_edges==0 && $time-last_cs_fall<4) $fatal(1,"FAIL CS setup");
            if(timing_checks && $time-last_mosi_change<10) $fatal(1,"FAIL MOSI setup");
            selected_edges=selected_edges+1;
            shift_in={shift_in[6:0],mosi};
            if(bit_count==7) begin
                bit_count=0;
                if(byte_count==0) begin
                    command=shift_in;
                    if(command==8'hC7 || command==8'h60) $fatal(1,"FAIL bulk erase prohibited");
                end else if(command==8'h03 || command==8'h02 || command==8'hD8) begin
                    if(byte_count<=3) addr={addr[15:0],shift_in};
                    else if(command==8'h02) begin
                        page[page_count%256]=shift_in; page_count=page_count+1;
                    end
                end
                byte_count=byte_count+1;
            end else bit_count=bit_count+1;
        end
    end
    always @(negedge sclk) begin
        last_falling=$time;
        if(!cs_n) begin
            output_byte=8'hFF;
            case(command)
                8'h9F: case(byte_count-1)
                    0: output_byte=identity[23:16];
                    1: output_byte=identity[15:8];
                    2: output_byte=identity[7:0];
                    default: output_byte=0;
                endcase
                8'h05: output_byte={6'b0,wel,wip};
                8'h70: output_byte=fsr;
                8'h03: if(byte_count>=4 && !wip) output_byte=read_memory((addr+byte_count-4)&24'hFFFFFF);
                default: output_byte=8'hFF;
            endcase
            miso_reg=output_byte[7-bit_count];
        end
    end
    always @(posedge cs_n) begin
        last_cs_rise=$time;
        if(selected_edges>0) begin
            if(timing_checks && sclk!==0) $fatal(1,"FAIL CS released while SCLK high");
            if(timing_checks && bit_count!=0) $fatal(1,"FAIL incomplete SPI byte");
            if(timing_checks && $time-last_falling<20) $fatal(1,"FAIL CS hold");
            if(timing_checks) case(command)
                8'h9F: if(byte_count!=4) $fatal(1,"FAIL ID transaction clock count");
                8'h05,8'h70: if(byte_count!=2) $fatal(1,"FAIL register transaction clock count");
                8'h06: if(byte_count!=1) $fatal(1,"FAIL WREN transaction clock count");
                8'hD8: if(byte_count!=4) $fatal(1,"FAIL erase transaction clock count");
                8'h02,8'h03: if(byte_count<5) $fatal(1,"FAIL data transaction clock count");
                default: ;
            endcase
            if(command==8'h06 && byte_count==1 && !wip) begin
                wren_count=wren_count+1;
                if(!reject_wren) wel=1;
            end
            if((command==8'h02 || command==8'hD8) && wel && !wip && byte_count>=4) begin
                wel=0; wip=1; fsr=0; mutation_count=mutation_count+1;
                if(command==8'h02 && page_count>0) begin
                    program_count=program_count+1; busy_remaining=PROGRAM_CYCLES;
                    if(fail_program) fsr[4]=1;
                    else for(a=0;a<page_count && a<256;a=a+1) begin
                        base=(addr & 24'hFFFF00)|((addr+a)&255);
                        if(base>=24'hFC0000 && base<24'hFE0000)
                            memory[base-24'hFC0000]=memory[base-24'hFC0000]&page[a];
                    end
                    if(corrupt_program && addr>=24'hFC0000 && addr<24'hFE0000)
                        memory[addr-24'hFC0000]=8'h00;
                end else if(command==8'hD8) begin
                    erase_count=erase_count+1; busy_remaining=ERASE_CYCLES;
                    if(fail_erase) fsr[5]=1;
                    else begin
                        base=addr & 24'hFF0000;
                        for(a=0;a<65536;a=a+1)
                            if(base+a>=24'hFC0000 && base+a<24'hFE0000)
                                memory[base+a-24'hFC0000]=8'hFF;
                    end
                end
            end
        end
    end
endmodule
