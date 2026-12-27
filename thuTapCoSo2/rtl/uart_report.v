`timescale 1ns/1ps
`include "flash_config.vh"
// Snapshot one event. UI waits for report completion, so messages cannot be lost.
module uart_report #(parameter integer CLOCK_HZ=100000000, BAUD=115200, WRITE_ENABLE=0)(
    input wire clk, reset_n, trigger, boot_event,
    input wire [2:0] operation, input wire [3:0] error,
    input wire ready, input wire [23:0] jedec_id,
    input wire [7:0] status, flags, data,
    output wire tx, output reg busy);
    reg boot, valid_id, ready_snapshot;
    reg [2:0] op;
    reg [3:0] err;
    reg [23:0] id;
    reg [7:0] sr, fsr, value;
    reg [8:0] position;
    reg [1:0] state;
    reg tx_start;
    wire tx_busy, tx_done;
    reg [8*384-1:0] message;
    integer message_length;
    reg [8*24-1:0] result_text;
    reg [8*8-1:0] operation_text;
    reg [8*23-1:0] family_text;
    wire [7:0] character=message[8*(message_length-1-position)+:8];
    function [7:0] hex;
        input [3:0] nibble;
        begin
            case(nibble)
                0:hex="0"; 1:hex="1"; 2:hex="2"; 3:hex="3";
                4:hex="4"; 5:hex="5"; 6:hex="6"; 7:hex="7";
                8:hex="8"; 9:hex="9"; 10:hex="A"; 11:hex="B";
                12:hex="C"; 13:hex="D"; 14:hex="E"; 15:hex="F";
                default:hex="?";
            endcase
        end
    endfunction
    always @* begin
        case(err)
            `ERR_NONE: result_text="SUCCESS                 ";
            `ERR_LOCKED: result_text="WRITE PROTECTED         ";
            `ERR_ID: result_text="UNKNOWN / MISSING FLASH ";
            `ERR_ADDRESS: result_text="PROTECTED / BAD ADDRESS ";
            `ERR_BOUNDARY: result_text="BOUNDARY ERROR          ";
            `ERR_TIMEOUT: result_text="BUSY TIMEOUT            ";
            `ERR_WEL: result_text="WEL ERROR               ";
            `ERR_NEEDS_ERASE: result_text="ERASE REQUIRED          ";
            `ERR_VERIFY: result_text="VERIFY FAILED           ";
            `ERR_FLAGS: result_text="FLASH FLAGS ERROR       ";
            `ERR_BUTTONS: result_text="MULTIPLE BUTTONS        ";
            default: result_text="SYSTEM NOT READY        ";
        endcase
        case(op)
            `OP_ID: operation_text="JEDEC ID";
            `OP_STATUS: operation_text="STATUS  ";
            `OP_READ: operation_text="READ    ";
            `OP_PROGRAM: operation_text="WRITE   ";
            `OP_ERASE: operation_text="ERASE   ";
            default: operation_text="BUTTONS ";
        endcase
        family_text=valid_id?"MICRON 128MBIT FAMILY  ":"UNKNOWN                ";
        if(boot) begin
            message={"================================\015\nSPI FLASH CONTROLLER\015\nARTY A7-35T\015\nPURE VERILOG RTL\015\n================================\015\nJEDEC ID: ",
                hex(id[23:20]),hex(id[19:16])," ",hex(id[15:12]),hex(id[11:8])," ",hex(id[7:4]),hex(id[3:0]),
                "\015\nFLASH: ",family_text,"\015\nSTATUS: ",hex(sr[7:4]),hex(sr[3:0]),
                "\015\nFLAGS: ",hex(fsr[7:4]),hex(fsr[3:0]),"\015\nWRITE PROTECTION: ",
                (WRITE_ENABLE?64'h554E4C4F434B4544:64'h4C4F434B45442020),
                "\015\nSYSTEM ",(ready_snapshot?64'h5245414459202020:64'h4552524F52202020),
                "\015\nRESULT: ",result_text,"\015\n\015\n"};
            message_length=277;
        end else begin
            message={"OPERATION: ",operation_text,"\015\nADDRESS: FD0000\015\nDATA: ",hex(value[7:4]),hex(value[3:0]),
                "\015\nJEDEC ID: ",hex(id[23:20]),hex(id[19:16])," ",hex(id[15:12]),hex(id[11:8])," ",hex(id[7:4]),hex(id[3:0]),
                "\015\nSTATUS: ",hex(sr[7:4]),hex(sr[3:0]),"\015\nFLAGS: ",hex(fsr[7:4]),hex(fsr[3:0]),
                "\015\nRESULT: ",result_text,"\015\nVERIFY: ",
                ((op==`OP_PROGRAM || op==`OP_ERASE)?
                    (err==0?32'h50415353:(err==`ERR_VERIFY?32'h4641494C:32'h534B4950)):
                    32'h4E2F4120),"\015\n\015\n"};
            message_length=141;
        end
    end
    uart_tx #(.CLOCK_HZ(CLOCK_HZ),.BAUD(BAUD)) transmitter(
        clk,reset_n,tx_start,character,tx,tx_busy,tx_done);
    always @(posedge clk) begin
        if(!reset_n) begin
            boot<=0; valid_id<=0; ready_snapshot<=0; op<=0; err<=0; id<=0;
            sr<=0; fsr<=0; value<=0; position<=0; state<=0; tx_start<=0; busy<=0;
        end else begin
            tx_start<=0;
            case(state)
                0: if(trigger) begin
                    boot<=boot_event; valid_id<=(jedec_id===`EXPECTED_JEDEC_ID);
                    ready_snapshot<=ready; op<=operation; err<=error; id<=jedec_id;
                    sr<=status; fsr<=flags; value<=data; position<=0; busy<=1; state<=1;
                end
                1: begin tx_start<=1; state<=2; end
                2: if(tx_done) begin
                    if(position==message_length-1) begin busy<=0; state<=0; end
                    else begin position<=position+1'b1; state<=1; end
                end
                default: state<=0;
            endcase
        end
    end
endmodule
