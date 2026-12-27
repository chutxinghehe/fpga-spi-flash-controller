# Review the same project and the real connected device after batch tests close.
set root [file normalize [file join [file dirname [info script]] ..]]
open_project [file join $root thuTapCoSo2.xpr]
start_gui
open_hw_manager
connect_hw_server -url localhost:3121
open_hw_target
current_hw_device [lindex [get_hw_devices -filter {PART =~ xc7a35t*}] 0]
refresh_hw_device [current_hw_device]
puts "REAL HARDWARE REVIEW [current_hw_device] PART=[get_property PART [current_hw_device]]"
