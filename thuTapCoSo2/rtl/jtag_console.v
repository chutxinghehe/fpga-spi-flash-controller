`timescale 1ns/1ps
`include "flash_config.vh"
// Debug transport only. Mutations always go through flash_controller protection.
module jtag_console #(parameter integer HALF_DIV=50, WRITE_ENABLE=0)(
    input wire clk, reset_n, available,
    input wire fc_busy, fc_done, fc_ready, input wire [3:0] fc_error,
    input wire [23:0] id, input wire [7:0] status,flags,read_data,
    input wire read_valid, input wire [16:0] read_index,
    output reg request, output reg [2:0] operation,
    output reg [24:0] address, output reg [16:0] length,
    output reg [127:0] payload,
    output reg [3:0] virtual_buttons, virtual_switches,
    output reg switch_override, soft_reset, output reg [1:0] miso_fault,
    output reg direct_active, output wire owner,
    output wire cs_n,sclk,mosi, input wire miso,
    input wire [3:0] physical_buttons,physical_switches,led,
    input wire [2:0] rgb);
    wire tck, c_capture,c_shift,c_update,c_select,c_tdi,c_tdo;
    wire d_capture,d_shift,d_select,d_tdo;
    wire [255:0] command;
    wire command_toggle;
    reg [255:0] response;
    reg response_toggle;
    (* ASYNC_REG="TRUE" *) reg [1:0] command_sync;
    reg command_seen;
    reg [15:0] tag, stream_start;
    wire [15:0] memory_address;
    reg [7:0] memory_data;
    (* ram_style="block" *) reg [7:0] memory [0:65535];
    reg [16:0] captured;
    reg [3:0] state;
    reg [7:0] diag_opcode;
    reg diag_addressed, diag_start;
    reg [16:0] diag_length;
    wire diag_busy,diag_done,diag_valid;
    wire [7:0] diag_data;
    wire [16:0] diag_index;
    reg [3:0] result;
    wire [15:0] diag_memory_index=diag_index[15:0]-((diag_opcode==8'h5A)?16'd1:16'd0);
    wire diag_store=diag_valid && owner && (diag_opcode!=8'h5A || diag_index!=0);
    wire memory_write=reset_n && (diag_store || read_valid);
    wire [15:0] memory_write_address=diag_store?diag_memory_index:read_index[15:0];
    wire [7:0] memory_write_data=diag_store?diag_data:read_data;
    localparam IDLE=0, FC_START=1,FC_WAIT=2,RAW_START=3,RAW_WAIT=4,REPLY=5;
    assign owner=(state==RAW_START || state==RAW_WAIT);
    BSCANE2 #(.JTAG_CHAIN(2)) command_port(.CAPTURE(c_capture),.DRCK(),.RESET(),
        .RUNTEST(),.SEL(c_select),.SHIFT(c_shift),.TCK(tck),.TDI(c_tdi),.TMS(),
        .UPDATE(c_update),.TDO(c_tdo));
    BSCANE2 #(.JTAG_CHAIN(3)) stream_port(.CAPTURE(d_capture),.DRCK(),.RESET(),
        .RUNTEST(),.SEL(d_select),.SHIFT(d_shift),.TCK(),.TDI(),.TMS(),
        .UPDATE(),.TDO(d_tdo));
    jtag_scan transport(reset_n,response,response_toggle,command,command_toggle,
        stream_start,memory_address,memory_data,tck,c_capture,c_shift,c_update,
        c_select,c_tdi,c_tdo,d_capture,d_shift,d_select,d_tdo);
    // Stable buffer is read only after completion; two independent BRAM ports.
    always @(posedge tck) memory_data<=memory[memory_address];
    always @(posedge clk) if(memory_write) memory[memory_write_address]<=memory_write_data;
    spi_transaction #(.HALF_DIV(HALF_DIV)) diagnostic_bus(
        clk,reset_n,diag_start,diag_opcode,diag_addressed,1'b0,address[23:0],
        diag_length,128'b0,diag_busy,diag_done,cs_n,sclk,mosi,miso,
        diag_valid,diag_data,diag_index);
    task reply;
        input [3:0] code;
        begin result<=code; state<=REPLY; end
    endtask
    always @(posedge clk) begin
        if(!reset_n) begin
            command_sync<=0; command_seen<=0; response<=0; response_toggle<=0;
            tag<=0; stream_start<=0; state<=IDLE; result<=0; captured<=0;
            request<=0; operation<=0; address<=0; length<=0; payload<=0;
            virtual_buttons<=0; virtual_switches<=0; switch_override<=0;
            soft_reset<=0; miso_fault<=0; direct_active<=0;
            diag_opcode<=0; diag_addressed<=0; diag_start<=0; diag_length<=0;
        end else begin
            command_sync<={command_sync[0],command_toggle}; request<=0; diag_start<=0;
            if(diag_valid && owner) begin
                if(diag_opcode!=8'h5A || diag_index!=0) begin
                    captured<=(diag_opcode==8'h5A)?diag_index:(diag_index+1'b1);
                end
            end else if(read_valid) begin
                captured<=read_index+1'b1;
            end
            case(state)
                IDLE: if(command_sync[1]!=command_seen) begin
                    command_seen<=command_sync[1]; tag<=command[231:216];
                    address<=command[207:183]; length<=command[182:166]; payload<=command[165:38];
                    case(command[239:232])
                        8'h01: begin
                            virtual_buttons<=command[21:18]; virtual_switches<=command[17:14];
                            switch_override<=command[13]; soft_reset<=command[12];
                            miso_fault<=command[11:10]; reply(0);
                        end
                        8'h02: if(available && !soft_reset) begin
                            operation<=command[210:208]; direct_active<=1; captured<=0; state<=FC_START;
                        end else reply(12);
                        8'h03: if(available && !soft_reset && command[182:166]!=0 &&
                            command[182:166]<=65536 &&
                            ((command[215:208]==8'h9F) || (command[215:208]==8'h05) ||
                             (command[215:208]==8'h70) || (command[215:208]==8'h03) ||
                             (command[215:208]==8'h5A) || (command[215:208]==8'hE8) ||
                             (command[215:208]==8'hB5) || (command[215:208]==8'h85) ||
                             (command[215:208]==8'h65))) begin
                            diag_opcode<=command[215:208]; captured<=0;
                            diag_addressed<=(command[215:208]==8'h03 || command[215:208]==8'h5A || command[215:208]==8'hE8);
                            diag_length<=command[182:166]+((command[215:208]==8'h5A)?17'd1:17'd0);
                            state<=RAW_START;
                        end else reply(13);
                        8'h04: begin stream_start<=command[37:22]; reply(0); end
                        8'h06: reply(0);
                        default: reply(13);
                    endcase
                end
                FC_START: begin request<=1; state<=FC_WAIT; end
                FC_WAIT: if(fc_done) begin direct_active<=0; reply(fc_error); end
                RAW_START: begin diag_start<=1; state<=RAW_WAIT; end
                RAW_WAIT: if(diag_done) reply(0);
                REPLY: begin
                    response<={16'hD79F,tag,8'h01,4'b0,result,id,status,flags,
                        7'b0,WRITE_ENABLE!=0,7'b0,fc_ready,7'b0,fc_busy,
                        15'b0,captured,physical_buttons,physical_switches,led,rgb,
                        soft_reset,miso_fault,94'b0};
                    response_toggle<=!response_toggle; state<=IDLE;
                end
                default: state<=IDLE;
            endcase
        end
    end
endmodule
