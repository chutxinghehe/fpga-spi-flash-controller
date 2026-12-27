# Read-only JTAG inventory; never writes configuration Flash.
set root [file normalize [file join [file dirname [info script]] ..]]
puts "HARDWARE PROBE [clock format [clock seconds] -format {%Y-%m-%dT%H:%M:%S%z}] [version -short]"
open_hw_manager
connect_hw_server -url localhost:3121
set targets [get_hw_targets -quiet]
puts "TARGETS: $targets"
if {[llength $targets]!=1} {error "Expected exactly one connected JTAG target"}
current_hw_target [lindex $targets 0]
set_property PARAM.FREQUENCY 10000000 [current_hw_target]
open_hw_target -jtag_mode true
run_state_hw_jtag RESET
run_state_hw_jtag IDLE
scan_ir_hw_jtag 6 -tdi 09
set idcode [scan_dr_hw_jtag 32 -tdi 0]
puts "FPGA IDCODE: $idcode"
foreach device [get_hw_devices] {
    puts "DEVICE: $device PART=[get_property PART $device]"
    refresh_hw_device $device
    report_property $device
}
puts "HARDWARE PROBE PASS"
close_hw_target
disconnect_hw_server
close_hw_manager
