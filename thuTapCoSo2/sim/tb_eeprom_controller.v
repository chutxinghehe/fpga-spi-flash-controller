`timescale 1ns/1ps
module tb_eeprom_controller;
    localparam integer HALF_DIV = 4;
    localparam integer MAX_BYTES = 16;

    localparam [2:0] OP_STATUS = 3'd1,
                     OP_READ   = 3'd2,
                     OP_WRITE  = 3'd3,
                     OP_WRDI   = 3'd4;

    localparam [3:0] ERR_NONE     = 4'd0,
                     ERR_LOCKED   = 4'd1,
                     ERR_ADDRESS  = 4'd3,
                     ERR_BOUNDARY = 4'd4,
                     ERR_WEL      = 4'd5,
                     ERR_TIMEOUT  = 4'd6,
                     ERR_VERIFY   = 4'd7;

    reg clk = 0;
    always #5 clk = ~clk; // 100 MHz

    reg reset_n = 0;
    reg request = 0;
    reg [2:0] operation = 0;
    reg [15:0] address = 0;
    reg [15:0] length = 0;
    reg [MAX_BYTES*8-1:0] write_data = 0;
    reg [2:0] fault_mode = 0;

    // Writable DUT
    wire busy, done, cs_n, sclk, mosi, miso;
    wire [3:0] error;
    wire [7:0] status, read_data;
    wire read_valid;
    wire [15:0] read_index;

    // Write-locked DUT (shares no pins; checks ERR_LOCKED)
    reg lock_req = 0;
    wire lock_busy, lock_done, lock_cs_n, lock_sclk, lock_mosi;
    wire [3:0] lock_err;
    wire [7:0] lock_status, lock_rd;
    wire lock_rv;
    wire [15:0] lock_ri;

    reg [7:0] rx_buf [0:31];
    integer i;
    integer tests_passed = 0;

    eeprom_controller #(
        .HALF_DIV(HALF_DIV),
        .WRITE_TIMEOUT(400),
        .MAX_BYTES(MAX_BYTES),
        .WRITE_ENABLE(1)
    ) dut (
        .clk(clk), .reset_n(reset_n), .request(request),
        .operation(operation), .address(address), .length(length),
        .write_data(write_data),
        .busy(busy), .done(done), .error(error),
        .status(status), .read_data(read_data),
        .read_valid(read_valid), .read_index(read_index),
        .cs_n(cs_n), .sclk(sclk), .mosi(mosi), .miso(miso)
    );

    eeprom_controller #(
        .HALF_DIV(HALF_DIV),
        .WRITE_TIMEOUT(400),
        .MAX_BYTES(MAX_BYTES),
        .WRITE_ENABLE(0)
    ) dut_locked (
        .clk(clk), .reset_n(reset_n), .request(lock_req),
        .operation(operation), .address(address), .length(length),
        .write_data(write_data),
        .busy(lock_busy), .done(lock_done), .error(lock_err),
        .status(lock_status), .read_data(lock_rd),
        .read_valid(lock_rv), .read_index(lock_ri),
        .cs_n(lock_cs_n), .sclk(lock_sclk), .mosi(lock_mosi), .miso(1'b1)
    );

    eeprom_model #(
        .EEPROM_SIZE(32768),
        .PAGE_SIZE(64),
        .WRITE_CYCLES(40)
    ) model (
        .clk(clk), .cs_n(cs_n), .sclk(sclk), .mosi(mosi),
        .miso(miso), .fault_mode(fault_mode)
    );

    always @(posedge clk) begin
        if (read_valid && read_index < 32)
            rx_buf[read_index] <= read_data;
    end

    task issue;
        input [2:0] op_i;
        input [15:0] addr_i;
        input [15:0] len_i;
        input [MAX_BYTES*8-1:0] data_i;
        begin
            @(posedge clk);
            operation  <= op_i;
            address    <= addr_i;
            length     <= len_i;
            write_data <= data_i;
            request    <= 1'b1;
            @(posedge clk);
            request    <= 1'b0;
            wait(done === 1'b1);
            @(posedge clk);
        end
    endtask

    task check_eq;
        input [127:0] name;
        input [31:0] actual;
        input [31:0] expected;
        begin
            if (actual !== expected) begin
                $display("FAIL %0s actual=%0h expected=%0h time=%0t", name, actual, expected, $time);
                $fatal(1);
            end
            tests_passed = tests_passed + 1;
            $display("PASS %0s (%0h)", name, actual);
        end
    endtask

    initial begin
        // TC_E01: Reset state
        repeat(5) @(posedge clk);
        check_eq("RST_CS_HIGH", cs_n, 1'b1);
        check_eq("RST_SCLK_LOW", sclk, 1'b0);
        reset_n = 1'b1;
        repeat(5) @(posedge clk);

        // TC_E02: Read initial status (WIP=0, WEL=0)
        issue(OP_STATUS, 16'd0, 16'd0, 0);
        check_eq("RDSR_INIT_ERR", error, ERR_NONE);
        check_eq("RDSR_INIT_VAL", status, 8'h00);

        // TC_E03: Single-byte write + auto-verify + manual readback
        issue(OP_WRITE, 16'h0010, 16'd1, 128'hA5);
        check_eq("WR_BYTE_ERR", error, ERR_NONE);
        issue(OP_READ, 16'h0010, 16'd1, 0);
        check_eq("RD_BYTE_ERR", error, ERR_NONE);
        check_eq("RD_BYTE_VAL", rx_buf[0], 8'hA5);

        // TC_E04: Direct overwrite without erase (0xA5 -> 0x5A, flips 0 -> 1)
        issue(OP_WRITE, 16'h0010, 16'd1, 128'h5A);
        check_eq("OVERWRITE_ERR", error, ERR_NONE);
        issue(OP_READ, 16'h0010, 16'd1, 0);
        check_eq("OVERWRITE_VAL", rx_buf[0], 8'h5A);

        // TC_E05: Multi-byte page write (16 bytes) + readback
        issue(OP_WRITE, 16'h0100, 16'd16, 128'h0F1E_2D3C_4B5A_6978_8796_A5B4_C3D2_E1F0);
        check_eq("PAGE_WR_ERR", error, ERR_NONE);
        issue(OP_READ, 16'h0100, 16'd16, 0);
        check_eq("PAGE_RD_ERR", error, ERR_NONE);
        check_eq("PAGE_RD_B0", rx_buf[0], 8'hF0);
        check_eq("PAGE_RD_B15", rx_buf[15], 8'h0F);

        // TC_E06: Write-locked controller rejects OP_WRITE
        @(posedge clk);
        operation  <= OP_WRITE;
        address    <= 16'h0020;
        length     <= 16'd1;
        write_data <= 128'h33;
        lock_req   <= 1'b1;
        @(posedge clk);
        lock_req   <= 1'b0;
        wait(lock_done === 1'b1);
        @(posedge clk);
        check_eq("LOCKED_ERR", lock_err, ERR_LOCKED);
        check_eq("LOCKED_CS_HIGH", lock_cs_n, 1'b1);

        // TC_E07: Page-crossing write rejected (0x0038 + 16 > 0x0040)
        issue(OP_WRITE, 16'h0038, 16'd16, 128'hAA);
        check_eq("PAGE_CROSS_ERR", error, ERR_BOUNDARY);

        // TC_E08: Out-of-range / zero-length rejected
        issue(OP_READ, 16'h8000, 16'd1, 0);
        check_eq("ADDR_OOR_ERR", error, ERR_ADDRESS);
        issue(OP_READ, 16'h7FFF, 16'd2, 0);
        check_eq("ADDR_END_ERR", error, ERR_ADDRESS);
        issue(OP_READ, 16'h0000, 16'd0, 0);
        check_eq("LEN_ZERO_ERR", error, ERR_ADDRESS);

        // TC_E09: Missing WEL rejected
        fault_mode = 3'd5;
        issue(OP_WRITE, 16'h0020, 16'd1, 128'h77);
        check_eq("NO_WEL_ERR", error, ERR_WEL);
        fault_mode = 3'd0;

        // TC_E10: Corrupt readback detected
        fault_mode = 3'd3;
        issue(OP_WRITE, 16'h0020, 16'd1, 128'h88);
        check_eq("VERIFY_ERR", error, ERR_VERIFY);
        fault_mode = 3'd0;

        // TC_E11: WIP stuck-busy timeout
        fault_mode = 3'd4;
        issue(OP_WRITE, 16'h0024, 16'd1, 128'h99);
        check_eq("TIMEOUT_ERR", error, ERR_TIMEOUT);
        fault_mode = 3'd0;
        model.wip  = 1'b0;

        // TC_E12: MISO stuck high / low on RDSR
        fault_mode = 3'd1;
        issue(OP_STATUS, 16'd0, 16'd0, 0);
        check_eq("MISO_HIGH_SR", status, 8'hFF);
        fault_mode = 3'd2;
        issue(OP_STATUS, 16'd0, 16'd0, 0);
        check_eq("MISO_LOW_SR", status, 8'h00);
        fault_mode = 3'd0;

        // TC_E13: WRDI completes cleanly
        issue(OP_WRDI, 16'd0, 16'd0, 0);
        check_eq("WRDI_ERR", error, ERR_NONE);
        issue(OP_STATUS, 16'd0, 16'd0, 0);
        check_eq("WRDI_WEL_ZERO", status[1], 1'b0);

        // TC_E14: Data persistence across controller reset
        reset_n = 1'b0;
        repeat(4) @(posedge clk);
        check_eq("RST2_CS_HIGH", cs_n, 1'b1);
        reset_n = 1'b1;
        repeat(4) @(posedge clk);
        issue(OP_READ, 16'h0010, 16'd1, 0);
        check_eq("PERSIST_VAL", rx_buf[0], 8'h5A);

        $display("REGRESSION PASS tb_eeprom_controller (%0d checks)", tests_passed);
        $finish;
    end
endmodule
