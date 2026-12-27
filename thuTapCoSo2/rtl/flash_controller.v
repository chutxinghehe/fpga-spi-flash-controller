`timescale 1ns/1ps
`include "flash_config.vh"
// Request fields are latched. A rejected request never reaches the SPI bus.
module flash_controller #(
    parameter integer HALF_DIV=`SPI_HALF_DIV, POWER_UP_CYCLES=`POWER_UP_CYCLES,
    PROGRAM_TIMEOUT=`PROGRAM_TIMEOUT_CYCLES, ERASE_TIMEOUT=`ERASE_TIMEOUT_CYCLES,
    MAX_BYTES=16, WRITE_ENABLE=0,
    parameter [24:0] SAFE_BEGIN=`TEST_ADDRESS, SAFE_END=`TEST_END)(
    input wire clk, reset_n, eos, request,
    input wire [2:0] operation, input wire [24:0] address,
    input wire [16:0] length, input wire [MAX_BYTES*8-1:0] write_data,
    output wire busy, output reg done, ready, output reg [3:0] error,
    output reg [23:0] jedec_id, output reg [7:0] status, flags, read_data,
    output reg read_valid, output reg [16:0] read_index,
    output wire cs_n, sclk, mosi, input wire miso);
    localparam BOOT=0, IDLE=1, ID_BEGIN=2, ID_CHECK=3, STATUS_BEGIN=4,
        STATUS_CHECK=5, FLAGS_BOOT=6, FLAGS_BOOT_CHECK=7, READ_BEGIN=8, FINISH=9,
        PRE_READ=10, PRE_CHECK=11, FLAGS_PRE=12, FLAGS_PRE_CHECK=13,
        WREN=14, WEL_READ=15, WEL_CHECK=16, MUTATE=17, POLL=18, POLL_CHECK=19,
        FLAGS_POST=20, FLAGS_POST_CHECK=21, VERIFY=22, VERIFY_CHECK=23,
        BUS_START=30, BUS_WAIT=31;
    localparam RX_ID=0, RX_STATUS=1, RX_FLAGS=2, RX_READ=3, RX_PRE=4, RX_VERIFY=5;
    reg [5:0] state, return_state;
    reg [2:0] op, rx_kind;
    reg [24:0] addr;
    reg [16:0] count;
    reg [MAX_BYTES*8-1:0] data;
    reg mismatch, needs_erase, boot_poll, timer_on;
    reg [31:0] timer, limit;
    reg bus_start, bus_addressed, bus_sending;
    reg [7:0] bus_opcode;
    reg [16:0] bus_length;
    wire bus_busy, bus_done, bus_cs, bus_sclk, bus_mosi, rx_valid;
    wire [7:0] rx_byte;
    wire [16:0] rx_index;
    (* ASYNC_REG="TRUE" *) reg [1:0] eos_sync;
    wire startup_sclk, startup_done;
    wire [25:0] request_end={1'b0,address}+{9'b0,length};
    wire [25:0] sector_end={1'b0,address}+26'd65536;
    assign busy=(state!=IDLE);
    assign cs_n=(!reset_n || !startup_done || !eos_sync[1])?1'b1:bus_cs;
    assign sclk=startup_done?bus_sclk:startup_sclk;
    assign mosi=startup_done?bus_mosi:1'b1;
    flash_startup #(.HALF_DIV(HALF_DIV),.POWER_UP_CYCLES(POWER_UP_CYCLES)) startup(
        clk,reset_n,eos_sync[1],startup_sclk,startup_done);
    spi_transaction #(.HALF_DIV(HALF_DIV),.MAX_BYTES(MAX_BYTES)) transaction(
        clk,reset_n,bus_start,bus_opcode,bus_addressed,bus_sending,addr[23:0],
        bus_length,data,bus_busy,bus_done,bus_cs,bus_sclk,bus_mosi,miso,
        rx_valid,rx_byte,rx_index);
    task transfer;
        input [7:0] code;
        input addressed, sending;
        input [16:0] n;
        input [2:0] kind;
        input [5:0] next_state;
        begin
            bus_opcode<=code; bus_addressed<=addressed; bus_sending<=sending;
            bus_length<=n; rx_kind<=kind; return_state<=next_state; state<=BUS_START;
        end
    endtask
    task finish_error;
        input [3:0] code;
        begin error<=code; done<=1; timer_on<=0; state<=IDLE; end
    endtask
    always @(posedge clk) begin
        if(!reset_n) begin
            state<=BOOT; return_state<=IDLE; op<=0; addr<=0; count<=0; data<=0;
            done<=0; ready<=0; error<=0; jedec_id<=0; status<=0; flags<=0;
            read_data<=0; read_valid<=0; read_index<=0; mismatch<=0; needs_erase<=0;
            boot_poll<=0; timer_on<=0; timer<=0; limit<=0; eos_sync<=0;
            bus_start<=0; bus_opcode<=0; bus_addressed<=0; bus_sending<=0;
            bus_length<=0; rx_kind<=0;
        end else begin
            eos_sync<={eos_sync[0],eos}; done<=0; bus_start<=0; read_valid<=0;
            if(timer_on) timer<=timer+1'b1;
            if(rx_valid) case(rx_kind)
                RX_ID: jedec_id<={jedec_id[15:0],rx_byte};
                RX_STATUS: status<=rx_byte;
                RX_FLAGS: flags<=rx_byte;
                RX_READ: begin read_data<=rx_byte; read_index<=rx_index; read_valid<=1; end
                RX_PRE: if((rx_byte & data[8*rx_index+:8])!==data[8*rx_index+:8]) needs_erase<=1;
                RX_VERIFY: begin
                    if(op==`OP_ERASE) begin if(rx_byte!==8'hFF) mismatch<=1; end
                    else if(rx_byte!==data[8*rx_index+:8]) mismatch<=1;
                end
                default: ;
            endcase
            case(state)
                BOOT: if(startup_done) begin boot_poll<=1; state<=ID_BEGIN; end
                IDLE: if(request) begin
                    op<=operation; addr<=address; count<=length; data<=write_data;
                    error<=`ERR_NONE; mismatch<=0; needs_erase<=0;
                    if(operation==`OP_ID) begin ready<=0; boot_poll<=1; state<=ID_BEGIN; end
                    else if(!ready) finish_error(`ERR_NOT_READY);
                    else if(operation==`OP_STATUS) begin boot_poll<=0; state<=STATUS_BEGIN; end
                    else if(operation>`OP_ERASE) finish_error(`ERR_ADDRESS);
                    else if((operation==`OP_PROGRAM || operation==`OP_ERASE) && !WRITE_ENABLE)
                        finish_error(`ERR_LOCKED);
                    else if(address>=`FLASH_SIZE || length==0 || request_end>{1'b0,`FLASH_SIZE})
                        finish_error(`ERR_ADDRESS);
                    else if(operation==`OP_READ) state<=READ_BEGIN;
                    else if(address<SAFE_BEGIN || address>=SAFE_END ||
                            (operation==`OP_PROGRAM && request_end>{1'b0,SAFE_END}) ||
                            (operation==`OP_ERASE && sector_end>{1'b0,SAFE_END}) ||
                            (operation==`OP_ERASE && sector_end>{1'b0,`FLASH_SIZE}))
                        finish_error(`ERR_ADDRESS);
                    else if(operation==`OP_PROGRAM && (length>MAX_BYTES ||
                            ({1'b0,address[7:0]}+length)>`PAGE_SIZE)) finish_error(`ERR_BOUNDARY);
                    else if(operation==`OP_ERASE && (address[15:0]!=0 || length!=1))
                        finish_error(`ERR_BOUNDARY);
                    else if(operation==`OP_PROGRAM) state<=PRE_READ;
                    else state<=FLAGS_PRE;
                end
                ID_BEGIN: begin
                    jedec_id<=0; transfer(8'h9F,0,0,3,RX_ID,ID_CHECK);
                end
                ID_CHECK: if(jedec_id!==`EXPECTED_JEDEC_ID) begin ready<=0; finish_error(`ERR_ID); end
                    else begin timer_on<=1; timer<=0; limit<=ERASE_TIMEOUT; state<=STATUS_BEGIN; end
                STATUS_BEGIN: transfer(8'h05,0,0,1,RX_STATUS,STATUS_CHECK);
                STATUS_CHECK: if(boot_poll) begin
                    if(status[0]!==1'b0) begin
                        if(timer>=limit) begin ready<=0; finish_error(`ERR_TIMEOUT); end
                        else state<=STATUS_BEGIN;
                    end else begin timer_on<=0; state<=FLAGS_BOOT; end
                end else state<=FINISH;
                FLAGS_BOOT: transfer(8'h70,0,0,1,RX_FLAGS,FLAGS_BOOT_CHECK);
                FLAGS_BOOT_CHECK: if(flags[7]!==1'b1 || (flags & 8'h7E)!==8'h00) begin
                    ready<=0; finish_error(`ERR_FLAGS);
                end else begin ready<=1; state<=FINISH; end
                READ_BEGIN: transfer(8'h03,1,0,count,RX_READ,FINISH);
                PRE_READ: transfer(8'h03,1,0,count,RX_PRE,PRE_CHECK);
                PRE_CHECK: if(needs_erase) finish_error(`ERR_NEEDS_ERASE); else state<=FLAGS_PRE;
                FLAGS_PRE: transfer(8'h70,0,0,1,RX_FLAGS,FLAGS_PRE_CHECK);
                FLAGS_PRE_CHECK: if(flags[7]!==1'b1 || (flags & 8'h7E)!==8'h00) finish_error(`ERR_FLAGS);
                    else state<=WREN;
                WREN: transfer(8'h06,0,0,0,RX_STATUS,WEL_READ);
                WEL_READ: transfer(8'h05,0,0,1,RX_STATUS,WEL_CHECK);
                WEL_CHECK: if(status[1:0]!==2'b10) finish_error(`ERR_WEL); else state<=MUTATE;
                MUTATE: begin
                    timer<=0; timer_on<=1;
                    limit<=(op==`OP_ERASE)?ERASE_TIMEOUT:PROGRAM_TIMEOUT;
                    if(op==`OP_ERASE) transfer(`ERASE_OPCODE,1,0,0,RX_STATUS,POLL);
                    else transfer(8'h02,1,1,count,RX_STATUS,POLL);
                end
                POLL: transfer(8'h05,0,0,1,RX_STATUS,POLL_CHECK);
                POLL_CHECK: if(timer>=limit) begin ready<=0; finish_error(`ERR_TIMEOUT); end
                    else if(status[0]!==1'b0) state<=POLL;
                    else if(status[1]!==1'b0) finish_error(`ERR_WEL);
                    else begin timer_on<=0; state<=FLAGS_POST; end
                FLAGS_POST: transfer(8'h70,0,0,1,RX_FLAGS,FLAGS_POST_CHECK);
                FLAGS_POST_CHECK: if(flags[7]!==1'b1 || (flags & 8'h7E)!==8'h00) finish_error(`ERR_FLAGS);
                    else state<=VERIFY;
                VERIFY: transfer(8'h03,1,0,(op==`OP_ERASE)?17'd65536:count,RX_VERIFY,VERIFY_CHECK);
                VERIFY_CHECK: if(mismatch) finish_error(`ERR_VERIFY); else state<=FINISH;
                FINISH: begin done<=1; timer_on<=0; state<=IDLE; end
                BUS_START: begin bus_start<=1; state<=BUS_WAIT; end
                BUS_WAIT: if(bus_done) state<=return_state;
                default: begin ready<=0; finish_error(`ERR_NOT_READY); end
            endcase
        end
    end
endmodule
