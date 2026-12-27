open_hw_manager
connect_hw_server -url localhost:3121
current_hw_target [lindex [get_hw_targets] 0]
open_hw_target -jtag_mode true
puts "JTAG COMMANDS: [info commands *jtag*]"
puts [help scan_ir_hw_jtag]
puts [help scan_dr_hw_jtag]
puts [help run_state_hw_jtag]
report_property [current_hw_target]
puts "IDCODE IR CAPTURE: [scan_ir_hw_jtag 6 -tdi 09]"
puts "IDCODE DR CAPTURE: [scan_dr_hw_jtag 32 -tdi 00000000]"
close_hw_target
close_hw_manager
