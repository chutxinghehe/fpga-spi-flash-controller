`timescale 1ns/1ps
// Independent behavioral SPI EEPROM model (25LC256 / AT25256, 32 KiB, 64-byte page).
// Supports WREN(06), WRDI(04), RDSR(05), WRSR(01), READ(03), WRITE(02).
// Direct byte/page overwrite (no sector erase required).
module eeprom_model #(
    parameter integer EEPROM_SIZE  = 32768,
    parameter integer PAGE_SIZE    = 64,
    parameter integer WRITE_CYCLES = 120
)(
    input  wire       clk,
    input  wire       cs_n,
    input  wire       sclk,
    input  wire       mosi,
    output reg        miso,
    input  wire [2:0] fault_mode
);
    // fault_mode:
    //   0 = normal
    //   1 = MISO stuck high
    //   2 = MISO stuck low
    //   3 = corrupt readback byte (XOR 0x01)
    //   4 = WIP stuck high after write
    //   5 = ignore WREN (WEL stays 0)

    reg [7:0]  mem [0:EEPROM_SIZE-1];
    reg [7:0]  page_buf [0:PAGE_SIZE-1];
    reg [15:0] addr;
    reg [7:0]  opcode, rx_shift, tx_shift;
    reg [2:0]  bit_cnt;
    integer    byte_cnt, busy_cnt, i;
    reg        wel, wip, write_armed;

    initial begin
        for (i = 0; i < EEPROM_SIZE; i = i + 1)
            mem[i] = 8'hFF;
        miso        = 1'b1;
        wel         = 1'b0;
        wip         = 1'b0;
        write_armed = 1'b0;
        busy_cnt    = 0;
        opcode      = 8'd0;
        addr        = 16'd0;
        bit_cnt     = 3'd0;
        byte_cnt    = 0;
        rx_shift    = 8'd0;
        tx_shift    = 8'hFF;
    end

    // Simulate internal write cycle timer (tWC)
    always @(posedge clk) begin
        if (wip) begin
            if (fault_mode == 3'd4) begin
                wip <= 1'b1; // Stuck busy fault
            end else if (busy_cnt > 0) begin
                busy_cnt <= busy_cnt - 1;
            end else begin
                wip <= 1'b0;
            end
        end
    end

    function [7:0] status_reg;
        input dummy;
        begin
            status_reg = {6'b0, wel, wip};
        end
    endfunction

    function [7:0] read_mem_byte;
        input [15:0] a;
        reg [7:0] v;
        begin
            v = mem[a % EEPROM_SIZE];
            if (fault_mode == 3'd3)
                v = v ^ 8'h01;
            read_mem_byte = v;
        end
    endfunction

    // CS# asserted: start new transaction
    always @(negedge cs_n) begin
        bit_cnt     = 3'd0;
        byte_cnt    = 0;
        opcode      = 8'd0;
        write_armed = 1'b0;
        tx_shift    = 8'hFF;
        if (fault_mode == 3'd1)      miso = 1'b1;
        else if (fault_mode == 3'd2) miso = 1'b0;
        else                         miso = 1'b1;
    end

    // Mode 0: sample MOSI on rising edge of SCLK
    always @(posedge sclk) begin
        if (!cs_n) begin
            rx_shift = {rx_shift[6:0], mosi};
            if (bit_cnt == 3'd7) begin
                bit_cnt = 3'd0;
                if (byte_cnt == 0) begin
                    opcode = rx_shift;
                    if (opcode == 8'h05) begin
                        tx_shift = status_reg(1'b0);
                    end else begin
                        tx_shift = 8'hFF;
                    end
                end else begin
                    case (opcode)
                        8'h03: begin // READ
                            if (byte_cnt == 1) begin
                                addr[15:8] = rx_shift;
                            end else if (byte_cnt == 2) begin
                                addr[7:0] = rx_shift;
                                tx_shift  = read_mem_byte(addr);
                            end else begin
                                addr     = addr + 16'd1;
                                tx_shift = read_mem_byte(addr);
                            end
                        end
                        8'h02: begin // WRITE
                            if (byte_cnt == 1) begin
                                addr[15:8] = rx_shift;
                            end else if (byte_cnt == 2) begin
                                addr[7:0] = rx_shift;
                                if (wel && !wip) begin
                                    write_armed = 1'b1;
                                    // Pre-load current page for partial overwrite
                                    for (i = 0; i < PAGE_SIZE; i = i + 1)
                                        page_buf[i] = mem[(addr & ~(PAGE_SIZE - 1)) + i];
                                end
                            end else if (write_armed) begin
                                // Wrap within current page like real 25LCxxx/AT25xxx
                                page_buf[(addr[5:0] + (byte_cnt - 3)) & (PAGE_SIZE - 1)] = rx_shift;
                            end
                        end
                        default: ;
                    endcase
                end
                byte_cnt = byte_cnt + 1;
            end else begin
                bit_cnt = bit_cnt + 1'b1;
            end
        end
    end

    // Mode 0: drive MISO on falling edge of SCLK
    always @(negedge sclk) begin
        if (!cs_n) begin
            if (fault_mode == 3'd1) begin
                miso = 1'b1;
            end else if (fault_mode == 3'd2) begin
                miso = 1'b0;
            end else begin
                miso     = tx_shift[7];
                tx_shift = {tx_shift[6:0], 1'b1};
            end
        end
    end

    // CS# deasserted: commit WREN / WRDI / WRITE
    always @(posedge cs_n) begin
        if (fault_mode == 3'd1)      miso = 1'b1;
        else if (fault_mode == 3'd2) miso = 1'b0;
        else                         miso = 1'b1;

        if (byte_cnt == 1 && opcode == 8'h06 && !wip) begin
            if (fault_mode != 3'd5)
                wel = 1'b1;
        end else if (byte_cnt == 1 && opcode == 8'h04 && !wip) begin
            wel = 1'b0;
        end else if (opcode == 8'h02 && write_armed && byte_cnt > 3) begin
            for (i = 0; i < PAGE_SIZE; i = i + 1)
                mem[(addr & ~(PAGE_SIZE - 1)) + i] = page_buf[i];
            wel      = 1'b0;
            wip      = 1'b1;
            busy_cnt = WRITE_CYCLES;
        end
        write_armed = 1'b0;
    end
endmodule
