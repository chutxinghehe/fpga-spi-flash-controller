`timescale 1ns/1ps
// Pure RTL SPI EEPROM controller (25LCxxx / AT25xxx family, 16-bit addressing).
// Reuses spi_master directly; does NOT modify flash_controller or top.
// Supports direct byte/page overwrite without sector erase.
module eeprom_controller #(
    parameter integer HALF_DIV      = 50,
    parameter integer EEPROM_SIZE   = 32768,
    parameter integer PAGE_SIZE     = 64,
    parameter integer MAX_BYTES     = 16,
    parameter integer WRITE_TIMEOUT = 1000000,
    parameter integer WRITE_ENABLE  = 0
)(
    input  wire                   clk,
    input  wire                   reset_n,
    input  wire                   request,
    input  wire [2:0]             operation,
    input  wire [15:0]            address,
    input  wire [15:0]            length,
    input  wire [MAX_BYTES*8-1:0] write_data,
    output wire                   busy,
    output reg                    done,
    output reg  [3:0]             error,
    output reg  [7:0]             status,
    output reg  [7:0]             read_data,
    output reg                    read_valid,
    output reg  [15:0]            read_index,
    output reg                    cs_n,
    output wire                   sclk,
    output wire                   mosi,
    input  wire                   miso
);
    // Operations
    localparam [2:0] OP_STATUS = 3'd1,
                     OP_READ   = 3'd2,
                     OP_WRITE  = 3'd3,
                     OP_WRDI   = 3'd4;

    // Error codes
    localparam [3:0] ERR_NONE     = 4'd0,
                     ERR_LOCKED   = 4'd1,
                     ERR_ADDRESS  = 4'd3,
                     ERR_BOUNDARY = 4'd4,
                     ERR_WEL      = 4'd5,
                     ERR_TIMEOUT  = 4'd6,
                     ERR_VERIFY   = 4'd7;

    // Standard 25LCxxx / AT25xxx opcodes
    localparam [7:0] CMD_WRITE = 8'h02,
                     CMD_READ  = 8'h03,
                     CMD_WRDI  = 8'h04,
                     CMD_RDSR  = 8'h05,
                     CMD_WREN  = 8'h06;

    // High-level FSM states
    localparam [4:0] ST_IDLE        = 5'd0,
                     ST_STATUS      = 5'd1,
                     ST_READ        = 5'd2,
                     ST_WRDI        = 5'd3,
                     ST_WREN        = 5'd4,
                     ST_WEL_READ    = 5'd5,
                     ST_WEL_CHECK   = 5'd6,
                     ST_WRITE       = 5'd7,
                     ST_POLL        = 5'd8,
                     ST_POLL_CHECK  = 5'd9,
                     ST_VERIFY      = 5'd10,
                     ST_VERIFY_CHK  = 5'd11,
                     ST_FINISH      = 5'd12,
                     ST_TX_SETUP    = 5'd20,
                     ST_TX_LAUNCH   = 5'd21,
                     ST_TX_WAIT     = 5'd22,
                     ST_TX_HOLD     = 5'd23,
                     ST_TX_GAP      = 5'd24;

    localparam [1:0] RX_NONE   = 2'd0,
                     RX_STATUS = 2'd1,
                     RX_READ   = 2'd2,
                     RX_VERIFY = 2'd3;

    localparam integer DW = (HALF_DIV < 2) ? 1 : $clog2(HALF_DIV + 1);

    reg [4:0]  state, ret_state;
    reg [2:0]  op;
    reg [1:0]  rx_kind;
    reg [15:0] addr, req_len;
    reg [MAX_BYTES*8-1:0] data_buf;
    reg        mismatch, timer_on;
    reg [31:0] timer;

    // Low-level 16-bit-address SPI transaction fields
    reg        tx_addressed, tx_sending;
    reg [7:0]  tx_opcode;
    reg [15:0] tx_len, tx_idx, tx_total;
    reg [1:0]  tx_hdr;
    reg [DW-1:0] delay_cnt;
    reg        byte_start;
    reg [7:0]  byte_tx;
    wire       byte_busy, byte_done;
    wire [7:0] byte_rx;

    wire [16:0] req_end = {1'b0, address} + {1'b0, length};
    wire [16:0] page_offset = {11'b0, address[5:0]} + {1'b0, length};

    assign busy = (state != ST_IDLE);

    spi_master #(.HALF_DIV(HALF_DIV)) u_spi (
        .clk    (clk),
        .reset_n(reset_n),
        .start  (byte_start),
        .tx_data(byte_tx),
        .rx_data(byte_rx),
        .busy   (byte_busy),
        .done   (byte_done),
        .sclk   (sclk),
        .mosi   (mosi),
        .miso   (miso)
    );

    always @* begin
        if (tx_idx == 16'd0)
            byte_tx = tx_opcode;
        else if (tx_addressed && tx_idx == 16'd1)
            byte_tx = addr[15:8];
        else if (tx_addressed && tx_idx == 16'd2)
            byte_tx = addr[7:0];
        else if (tx_sending && (tx_idx - {14'd0, tx_hdr}) < MAX_BYTES)
            byte_tx = data_buf[8 * (tx_idx - {14'd0, tx_hdr}) +: 8];
        else
            byte_tx = 8'hFF;
    end

    task start_tx;
        input [7:0]  opcode_i;
        input        addressed_i;
        input        sending_i;
        input [15:0] len_i;
        input [1:0]  kind_i;
        input [4:0]  next_i;
        begin
            tx_opcode    <= opcode_i;
            tx_addressed <= addressed_i;
            tx_sending   <= sending_i;
            tx_len       <= len_i;
            tx_hdr       <= addressed_i ? 2'd3 : 2'd1;
            tx_total     <= len_i + (addressed_i ? 16'd3 : 16'd1);
            tx_idx       <= 16'd0;
            rx_kind      <= kind_i;
            ret_state    <= next_i;
            cs_n         <= 1'b0;
            delay_cnt    <= HALF_DIV[DW-1:0];
            state        <= ST_TX_SETUP;
        end
    endtask

    task finish_err;
        input [3:0] code;
        begin
            error    <= code;
            done     <= 1'b1;
            timer_on <= 1'b0;
            cs_n     <= 1'b1;
            state    <= ST_IDLE;
        end
    endtask

    always @(posedge clk) begin
        if (!reset_n) begin
            state        <= ST_IDLE;
            ret_state    <= ST_IDLE;
            op           <= 3'd0;
            rx_kind      <= RX_NONE;
            addr         <= 16'd0;
            req_len      <= 16'd0;
            data_buf     <= {MAX_BYTES*8{1'b0}};
            mismatch     <= 1'b0;
            timer_on     <= 1'b0;
            timer        <= 32'd0;
            tx_addressed <= 1'b0;
            tx_sending   <= 1'b0;
            tx_opcode    <= 8'd0;
            tx_len       <= 16'd0;
            tx_idx       <= 16'd0;
            tx_total     <= 16'd0;
            tx_hdr       <= 2'd1;
            delay_cnt    <= {DW{1'b0}};
            byte_start   <= 1'b0;
            cs_n         <= 1'b1;
            done         <= 1'b0;
            error        <= ERR_NONE;
            status       <= 8'd0;
            read_data    <= 8'd0;
            read_valid   <= 1'b0;
            read_index   <= 16'd0;
        end else begin
            done       <= 1'b0;
            byte_start <= 1'b0;
            read_valid <= 1'b0;

            if (timer_on)
                timer <= timer + 32'd1;

            case (state)
                ST_IDLE: if (request) begin
                    op       <= operation;
                    addr     <= address;
                    req_len  <= length;
                    data_buf <= write_data;
                    error    <= ERR_NONE;
                    mismatch <= 1'b0;
                    if (operation == OP_STATUS) begin
                        state <= ST_STATUS;
                    end else if (operation == OP_WRDI) begin
                        state <= ST_WRDI;
                    end else if (operation == OP_READ) begin
                        if (length == 16'd0 || {1'b0, address} >= EEPROM_SIZE || req_end > EEPROM_SIZE)
                            finish_err(ERR_ADDRESS);
                        else
                            state <= ST_READ;
                    end else if (operation == OP_WRITE) begin
                        if (!WRITE_ENABLE)
                            finish_err(ERR_LOCKED);
                        else if (length == 16'd0 || {1'b0, address} >= EEPROM_SIZE || req_end > EEPROM_SIZE)
                            finish_err(ERR_ADDRESS);
                        else if (length > MAX_BYTES || page_offset > PAGE_SIZE)
                            finish_err(ERR_BOUNDARY);
                        else
                            state <= ST_WREN;
                    end else begin
                        finish_err(ERR_ADDRESS);
                    end
                end

                ST_STATUS: start_tx(CMD_RDSR, 1'b0, 1'b0, 16'd1, RX_STATUS, ST_FINISH);
                ST_READ:   start_tx(CMD_READ, 1'b1, 1'b0, req_len, RX_READ, ST_FINISH);
                ST_WRDI:   start_tx(CMD_WRDI, 1'b0, 1'b0, 16'd0, RX_NONE, ST_FINISH);

                ST_WREN:      start_tx(CMD_WREN, 1'b0, 1'b0, 16'd0, RX_NONE, ST_WEL_READ);
                ST_WEL_READ:  start_tx(CMD_RDSR, 1'b0, 1'b0, 16'd1, RX_STATUS, ST_WEL_CHECK);
                ST_WEL_CHECK: begin
                    if (status[1] !== 1'b1 || status[0] !== 1'b0)
                        finish_err(ERR_WEL);
                    else
                        state <= ST_WRITE;
                end

                ST_WRITE: begin
                    timer    <= 32'd0;
                    timer_on <= 1'b1;
                    start_tx(CMD_WRITE, 1'b1, 1'b1, req_len, RX_NONE, ST_POLL);
                end

                ST_POLL: start_tx(CMD_RDSR, 1'b0, 1'b0, 16'd1, RX_STATUS, ST_POLL_CHECK);
                ST_POLL_CHECK: begin
                    if (status[0] === 1'b0) begin
                        timer_on <= 1'b0;
                        state    <= ST_VERIFY;
                    end else if (timer >= WRITE_TIMEOUT) begin
                        finish_err(ERR_TIMEOUT);
                    end else begin
                        state <= ST_POLL;
                    end
                end

                ST_VERIFY:     start_tx(CMD_READ, 1'b1, 1'b0, req_len, RX_VERIFY, ST_VERIFY_CHK);
                ST_VERIFY_CHK: begin
                    if (mismatch)
                        finish_err(ERR_VERIFY);
                    else
                        state <= ST_FINISH;
                end

                ST_FINISH: begin
                    done     <= 1'b1;
                    timer_on <= 1'b0;
                    state    <= ST_IDLE;
                end

                // Low-level SPI transaction engine (16-bit address)
                ST_TX_SETUP: begin
                    if (delay_cnt == 0)
                        state <= ST_TX_LAUNCH;
                    else
                        delay_cnt <= delay_cnt - 1'b1;
                end
                ST_TX_LAUNCH: begin
                    byte_start <= 1'b1;
                    state      <= ST_TX_WAIT;
                end
                ST_TX_WAIT: if (byte_done) begin
                    if (tx_idx >= {14'd0, tx_hdr}) begin
                        case (rx_kind)
                            RX_STATUS: status <= byte_rx;
                            RX_READ: begin
                                read_data  <= byte_rx;
                                read_index <= tx_idx - {14'd0, tx_hdr};
                                read_valid <= 1'b1;
                            end
                            RX_VERIFY: begin
                                if (byte_rx !== data_buf[8 * (tx_idx - {14'd0, tx_hdr}) +: 8])
                                    mismatch <= 1'b1;
                            end
                            default: ;
                        endcase
                    end
                    if (tx_idx + 16'd1 == tx_total) begin
                        delay_cnt <= HALF_DIV[DW-1:0];
                        state     <= ST_TX_HOLD;
                    end else begin
                        tx_idx <= tx_idx + 16'd1;
                        state  <= ST_TX_LAUNCH;
                    end
                end
                ST_TX_HOLD: begin
                    if (delay_cnt == 0) begin
                        cs_n      <= 1'b1;
                        delay_cnt <= HALF_DIV[DW-1:0];
                        state     <= ST_TX_GAP;
                    end else begin
                        delay_cnt <= delay_cnt - 1'b1;
                    end
                end
                ST_TX_GAP: begin
                    if (delay_cnt == 0)
                        state <= ret_state;
                    else
                        delay_cnt <= delay_cnt - 1'b1;
                end

                default: state <= ST_IDLE;
            endcase
        end
    end
endmodule
