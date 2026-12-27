# Supplementary non-project synthesis check of the unlocked controller only.
# Creates no XPR, does not change the existing project or generate a bitstream.
set root [file normalize [file join [file dirname [info script]] ..]]
set stamp [clock format [clock seconds] -format %Y%m%d_%H%M%S]
set out [file join $root logs synthesis controller_unlocked_$stamp]
file mkdir $out
puts "UNLOCKED CONTROLLER SYNTHESIS START $stamp [version -short]"
read_verilog [glob [file join $root rtl *.v]]
set_property include_dirs [list [file join $root rtl]] [current_fileset]
synth_design -top flash_controller -part xc7a35ticsg324-1L -mode out_of_context -generic WRITE_ENABLE=1
create_clock -name controller_clk -period 10.0 [get_ports clk]
report_utilization -file [file join $out utilization.rpt]
report_timing_summary -file [file join $out estimated_timing.rpt]
write_checkpoint [file join $out flash_controller_unlocked.dcp]
puts "UNLOCKED CONTROLLER SYNTHESIS PASS $stamp [version -short]"
