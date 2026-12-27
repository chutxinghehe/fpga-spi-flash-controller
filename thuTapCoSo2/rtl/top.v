`timescale 1ns/1ps
`include "flash_config.vh"
module top #(
    parameter integer SIMULATION=0, WRITE_ENABLE=0, DEBUG_JTAG=0,
    HALF_DIV=`SPI_HALF_DIV, POWER_UP_CYCLES=`POWER_UP_CYCLES,
    DEBOUNCE_CYCLES=1000000, BUTTON_WINDOW_CYCLES=200000,
    CLOCK_HZ=100000000, UART_BAUD=115200)(
    input wire CLK100MHZ, RESET_N,
    input wire [3:0] SW, BTN,
    output wire [3:0] LED, output wire RGB_R, RGB_G, RGB_B,
    output wire UART_TX, QSPI_CS_N, inout wire [3:0] QSPI_DQ);
    wire reset_n, base_reset_n, eos, raw_eos, sim_cclk;
    wire sclk, mosi, fc_busy, fc_done, ready, report_busy;
    wire [3:0] fc_error;
    wire [23:0] id;
    wire [7:0] status, flags, read_data;
    wire read_valid;
    wire [16:0] read_index;
    wire [3:0] button_level, button_rise;
    (* ASYNC_REG="TRUE" *) reg [3:0] sw_meta, sw_sync;
    reg request, report_trigger, boot_event, boot_pending;
    reg [2:0] op;
    reg [3:0] report_error, pending_buttons;
    reg [7:0] write_value, display_data, report_data;
    reg [31:0] window_count;
    reg collecting, success, failed;
    wire dbg_request,dbg_direct,dbg_owner,dbg_cs,dbg_sclk,dbg_mosi,dbg_override,dbg_reset;
    wire [2:0] dbg_operation;
    wire [24:0] dbg_address;
    wire [16:0] dbg_length;
    wire [127:0] dbg_payload;
    wire [3:0] dbg_buttons,dbg_switches;
    wire [1:0] dbg_fault;
    wire miso_input=(dbg_fault==1)?1'b1:(dbg_fault==2)?1'b0:QSPI_DQ[1];
    wire fc_cs,fc_sclk,fc_mosi;
    wire physical_sclk=dbg_owner?dbg_sclk:fc_sclk;
    wire physical_mosi=dbg_owner?dbg_mosi:fc_mosi;
    wire [3:0] combined_buttons=pending_buttons|button_level|button_rise;
    wire available=!fc_busy && !fc_done && !report_busy && !request && !report_trigger && !dbg_owner && !dbg_direct && !dbg_request;
    reset_sync resetter(CLK100MHZ,RESET_N,base_reset_n);
    assign reset_n=base_reset_n && !dbg_reset;
    genvar i;
    generate for(i=0;i<4;i=i+1) begin: buttons
        debounce #(.STABLE_CYCLES(DEBOUNCE_CYCLES)) filter(
            CLK100MHZ,reset_n,BTN[i]|dbg_buttons[i],button_level[i],button_rise[i]);
    end endgenerate
    assign QSPI_DQ[0]=physical_mosi;
    assign QSPI_DQ[1]=1'bz;
    assign QSPI_DQ[3:2]=2'b11;
    startup_wrapper #(.SIMULATION(SIMULATION)) startup_io(
        CLK100MHZ,reset_n,physical_sclk,raw_eos,sim_cclk);
    assign eos=raw_eos;
    flash_controller #(.HALF_DIV(HALF_DIV),.POWER_UP_CYCLES(POWER_UP_CYCLES),
        .WRITE_ENABLE(WRITE_ENABLE)) flash(
        CLK100MHZ,reset_n,eos,request|dbg_request,dbg_request?dbg_operation:op,
        dbg_request?dbg_address:`TEST_ADDRESS,dbg_request?dbg_length:17'd1,
        dbg_request?dbg_payload:{120'b0,write_value},
        fc_busy,fc_done,ready,fc_error,id,status,flags,read_data,read_valid,read_index,
        fc_cs,fc_sclk,fc_mosi,miso_input);
    assign QSPI_CS_N=dbg_owner?dbg_cs:fc_cs;
    assign sclk=physical_sclk;
    assign mosi=physical_mosi;
    generate if(DEBUG_JTAG && !SIMULATION) begin: debug
        jtag_console #(.HALF_DIV(HALF_DIV),.WRITE_ENABLE(WRITE_ENABLE)) console(
            .clk(CLK100MHZ),.reset_n(base_reset_n),.available(available && !collecting && !boot_pending),
            .fc_busy(fc_busy),.fc_done(fc_done),.fc_ready(ready),.fc_error(fc_error),
            .id(id),.status(status),.flags(flags),.read_data(read_data),.read_valid(read_valid),.read_index(read_index),
            .request(dbg_request),.operation(dbg_operation),.address(dbg_address),.length(dbg_length),.payload(dbg_payload),
            .virtual_buttons(dbg_buttons),.virtual_switches(dbg_switches),.switch_override(dbg_override),
            .soft_reset(dbg_reset),.miso_fault(dbg_fault),.direct_active(dbg_direct),.owner(dbg_owner),
            .cs_n(dbg_cs),.sclk(dbg_sclk),.mosi(dbg_mosi),.miso(miso_input),
            .physical_buttons(BTN),.physical_switches(SW),.led(LED),.rgb({RGB_R,RGB_G,RGB_B}));
    end else begin: no_debug
        assign dbg_request=0; assign dbg_operation=0; assign dbg_address=0; assign dbg_length=0; assign dbg_payload=0;
        assign dbg_buttons=0; assign dbg_switches=0; assign dbg_override=0; assign dbg_reset=0; assign dbg_fault=0;
        assign dbg_direct=0; assign dbg_owner=0; assign dbg_cs=1; assign dbg_sclk=0; assign dbg_mosi=1;
    end endgenerate
    uart_report #(.CLOCK_HZ(CLOCK_HZ),.BAUD(UART_BAUD),.WRITE_ENABLE(WRITE_ENABLE)) reporter(
        CLK100MHZ,reset_n,report_trigger,boot_event,op,report_error,ready,id,status,flags,
        report_data,UART_TX,report_busy);
    led_controller indicator(ready,fc_busy|collecting,success,failed,display_data,
        LED,RGB_R,RGB_G,RGB_B);
    always @(posedge CLK100MHZ) begin
        if(!reset_n) begin
            sw_meta<=0; sw_sync<=0; request<=0; report_trigger<=0; boot_event<=0;
            boot_pending<=1; op<=`OP_ID; report_error<=0; pending_buttons<=0;
            write_value<=0; display_data<=0; report_data<=0; window_count<=0;
            collecting<=0; success<=0; failed<=0;
        end else begin
            sw_meta<=dbg_override?dbg_switches:SW; sw_sync<=sw_meta; request<=0; report_trigger<=0;
            if(read_valid) display_data<=read_data;
            if(fc_done && !dbg_direct) begin
                report_error<=fc_error; report_data<=(op==`OP_PROGRAM)?write_value:read_data;
                report_trigger<=1; boot_event<=boot_pending; boot_pending<=0;
                success<=(fc_error==0 && !boot_pending); failed<=(fc_error!=0);
            end
            // Collect stable presses over a short window to reject near-simultaneous buttons.
            if(!collecting && available && !boot_pending && |button_rise) begin
                pending_buttons<=button_level|button_rise;
                window_count<=0; collecting<=1; success<=0; failed<=0;
            end else if(collecting) begin
                pending_buttons<=combined_buttons;
                if(window_count==BUTTON_WINDOW_CYCLES-1) begin
                    collecting<=0;
                    case(combined_buttons)
                        4'b0001: begin op<=`OP_ID; request<=1; end
                        4'b0010: begin op<=`OP_ERASE; request<=1; end
                        4'b0100: begin op<=`OP_PROGRAM; write_value<={4'b0,sw_sync}; request<=1; end
                        4'b1000: begin op<=`OP_READ; request<=1; end
                        default: begin
                            op<=7; report_error<=`ERR_BUTTONS; report_data<=display_data;
                            report_trigger<=1; boot_event<=0; failed<=1;
                        end
                    endcase
                end else window_count<=window_count+1'b1;
            end
        end
    end
endmodule
