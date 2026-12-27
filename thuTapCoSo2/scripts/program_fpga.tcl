# Manual Phase 2 only; programs SRAM over JTAG, never writes onboard Flash.
set root [file normalize [file join [file dirname [info script]] ..]]
set bit [file join $root thuTapCoSo2.runs impl_1 top.bit]
if {[llength $argv]>0} {set bit [file normalize [lindex $argv 0]]}
if {![file exists $bit]} {error "Build bitstream first: $bit"}
open_hw_manager
connect_hw_server
open_hw_target
set devices [get_hw_devices -filter {PART =~ xc7a35t*}]
if {[llength $devices]!=1} {error "Expected exactly one xc7a35t device"}
set dev [lindex $devices 0]
current_hw_device $dev
refresh_hw_device $dev
set_property PROGRAM.FILE $bit $dev
program_hw_devices $dev
refresh_hw_device $dev
puts "SRAM PROGRAM PASS DEVICE=$dev BITSTREAM=$bit"
close_hw_target
close_hw_manager
