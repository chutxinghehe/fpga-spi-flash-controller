# Build a physical-button demo bitstream.
# Safety: keeps RTL address guard and disables JTAG override path.
source [file join [file dirname [info script]] setup_project.tcl]
set evidence [file join $project_root logs hardware mutation_authorization.json]
if {[file exists $evidence]} {
    if {[catch {exec python [file join $project_root scripts verify_mutation_evidence.py] --check} reason]} {
        error "Mutation evidence rejected: $reason"
    }
    puts "EVIDENCE CHECK PASS $evidence"
} else {
    puts "WARNING: mutation_authorization.json not found; continuing demo build with RTL-safe sector limits only"
}
set stamp [clock format [clock seconds] -format %Y%m%d_%H%M%S]
set archive [file join $project_root artifacts demo_${stamp}]
file mkdir $archive
puts "DEMO BUILD START $stamp [version -short]"
foreach stage {synth_1 impl_1} {
    set old [file join $project_root thuTapCoSo2.runs $stage runme.log]
    if {[file exists $old]} {
        file copy $old [file join $archive ${stage}_previous.log]
    }
}
set_property generic {SIMULATION=0 WRITE_ENABLE=1 DEBUG_JTAG=0} [get_filesets sources_1]
set jtag_xdc [get_files [file join $project_root constraints jtag_debug.xdc]]
if {[llength $jtag_xdc]} {
    set_property IS_ENABLED false $jtag_xdc
}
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
    if {[llength $path] && [get_property SLACK $path] < 0} {
        error "Negative $type slack"
    }
}
set drc [get_drc_violations -quiet -filter {SEVERITY == "Error" || SEVERITY == "Critical Warning"}]
if {[llength $drc]} {error "DRC errors or critical warnings remain"}
file copy [file join $project_root thuTapCoSo2.runs impl_1 top.bit] [file join $archive top.bit]
foreach report [glob -nocomplain [file join $project_root reports *.rpt]] {
    file copy $report [file join $archive [file tail $report]]
}
set meta [open [file join $archive configuration.txt] w]
puts $meta "SIMULATION=0 WRITE_ENABLE=1 DEBUG_JTAG=0\nBUILD=$stamp\nTOOL=[version -short]"
close $meta
puts "DEMO BUILD PASS $stamp ARCHIVE=$archive"