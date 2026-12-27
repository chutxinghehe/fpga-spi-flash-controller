source [file join [file dirname [info script]] setup_project.tcl]
set stamp [clock format [clock seconds] -format %Y%m%d_%H%M%S]
puts "BUILD START $stamp [version -short]"
foreach stage {synth_1 impl_1} {
    set oldlog [file join $project_root thuTapCoSo2.runs $stage runme.log]
    if {[file exists $oldlog]} {
        set category [expr {$stage eq "synth_1"?"synthesis":"implementation"}]
        file copy $oldlog [file join $project_root logs $category before_${stamp}.log]
    }
}
check_syntax -fileset sources_1
set_property generic {SIMULATION=0 WRITE_ENABLE=0 DEBUG_JTAG=0} [get_filesets sources_1]
reset_run synth_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {error "Synthesis failed"}
open_run synth_1
report_utilization -file [file join $project_root reports synthesis_utilization.rpt]
close_design
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "Implementation/bitstream failed"}
open_run impl_1
source [file join $project_root scripts generate_reports.tcl]
set violations [get_drc_violations -quiet -filter {SEVERITY == "Error" || SEVERITY == "Critical Warning"}]
if {[llength $violations]>0} {error "DRC errors or critical warnings remain"}
set setup_paths [get_timing_paths -delay_type max -max_paths 1]
set hold_paths [get_timing_paths -delay_type min -max_paths 1]
foreach paths [list $setup_paths $hold_paths] {
    if {[llength $paths]>0 && [get_property SLACK [lindex $paths 0]]<0} {error "Negative timing slack"}
}
puts "BUILD PASS $stamp [version -short]"
