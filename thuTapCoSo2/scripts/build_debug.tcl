# Same existing project. Optional hardware transport; Flash stays locked by default.
source [file join [file dirname [info script]] setup_project.tcl]
set unlock 0
if {[llength $argv]>0 && [lindex $argv 0] eq "verified-unlock"} {
    set evidence [file join $project_root logs hardware mutation_authorization.json]
    if {![file exists $evidence]} {error "Verified identity/geometry/layout/backup evidence is required"}
    if {[catch {exec python [file join $project_root scripts verify_mutation_evidence.py] --check} reason]} {error $reason}
    set unlock 1
}
set stamp [clock format [clock seconds] -format %Y%m%d_%H%M%S]
set archive [file join $project_root artifacts debug_${stamp}]
file mkdir $archive
foreach stage {synth_1 impl_1} {
    set old [file join $project_root thuTapCoSo2.runs $stage runme.log]
    if {[file exists $old]} {file copy $old [file join $archive ${stage}_previous.log]}
}
set_property generic "SIMULATION=0 WRITE_ENABLE=$unlock DEBUG_JTAG=1" [get_filesets sources_1]
set_property IS_ENABLED true [get_files [file join $project_root constraints jtag_debug.xdc]]
check_syntax -fileset sources_1
reset_run synth_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {error "Synthesis failed"}
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "Implementation failed"}
open_run impl_1
source [file join $project_root scripts generate_reports.tcl]
foreach type {max min} {
    set path [get_timing_paths -delay_type $type -max_paths 1]
    if {[llength $path] && [get_property SLACK $path]<0} {error "Negative $type slack"}
}
file copy [file join $project_root thuTapCoSo2.runs impl_1 top.bit] [file join $archive top.bit]
foreach report [glob -nocomplain [file join $project_root reports *.rpt]] {file copy $report [file join $archive [file tail $report]]}
set meta [open [file join $archive configuration.txt] w]
puts $meta "SIMULATION=0 WRITE_ENABLE=$unlock DEBUG_JTAG=1\nBUILD=$stamp\nTOOL=[version -short]"; close $meta
puts "DEBUG BUILD PASS $stamp WRITE_ENABLE=$unlock ARCHIVE=$archive"
