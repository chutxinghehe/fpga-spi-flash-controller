`timescale 1ns/1ps
// USER2 mailbox, USER3 buffered read stream. No processor or SPI commands here.
module jtag_scan(input wire reset_n, input wire [255:0] response,
    input wire response_toggle, output reg [255:0] command,
    output reg command_toggle, input wire [15:0] stream_start,
    output reg [15:0] memory_address, input wire [7:0] memory_data,
    input wire tck, cmd_capture, cmd_shift, cmd_update, cmd_select, cmd_tdi,
    output wire cmd_tdo,
    input wire data_capture, data_shift, data_select, output wire data_tdo);
    reg [255:0] shift_reg, response_copy;
    (* ASYNC_REG="TRUE" *) reg [1:0] response_sync;
    reg response_seen;
    reg [5:0] header_count;
    reg [2:0] data_bit;
    reg streaming;
    reg [7:0] stream_byte;
    localparam [31:0] HEADER=32'hB39A007E;
    assign cmd_tdo=shift_reg[0];
    assign data_tdo=streaming?stream_byte[data_bit]:HEADER[header_count];
    always @(posedge tck or negedge reset_n) begin
        if(!reset_n) begin
            shift_reg<=0; response_copy<=0; command<=0; command_toggle<=0;
            response_sync<=0; response_seen<=0; memory_address<=0;
            header_count<=0; data_bit<=0; streaming<=0; stream_byte<=0;
        end else begin
            response_sync<={response_sync[0],response_toggle};
            if(response_sync[1]!=response_seen) begin
                response_copy<=response; response_seen<=response_sync[1];
            end
            if(cmd_select) begin
                if(cmd_capture) shift_reg<=response_copy;
                else if(cmd_shift) shift_reg<={cmd_tdi,shift_reg[255:1]};
                if(cmd_update && shift_reg[255:240]==16'hA79F) begin
                    command<=shift_reg; command_toggle<=!command_toggle;
                end
            end
            if(data_select) begin
                if(data_capture) begin
                    memory_address<=stream_start; header_count<=0;
                    streaming<=0; data_bit<=0;
                end else if(data_shift) begin
                    if(!streaming) begin
                        if(header_count==30) memory_address<=memory_address+1'b1;
                        if(header_count==31) begin
                            stream_byte<=memory_data; streaming<=1; data_bit<=0;
                        end else header_count<=header_count+1'b1;
                    end else begin
                        if(data_bit==6) memory_address<=memory_address+1'b1;
                        if(data_bit==7) begin stream_byte<=memory_data; data_bit<=0; end
                        else data_bit<=data_bit+1'b1;
                    end
                end
            end
        end
    end
endmodule
