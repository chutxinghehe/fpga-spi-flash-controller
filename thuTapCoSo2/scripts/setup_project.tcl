# Idempotent: open the user's existing project, never create or edit XPR XML.
set project_root [file normalize [file join [file dirname [info script]] ..]]
set project_file [file join $project_root thuTapCoSo2.xpr]
if {![file exists $project_file]} {error "Existing thuTapCoSo2.xpr is missing"}
if {[current_project -quiet] eq ""} {open_project $project_file}
if {[file normalize [get_property DIRECTORY [current_project]]] ne $project_root} {
    error "Another project is open; open $project_file first"
}
if {[get_property PART [current_project]] ne "xc7a35ticsg324-1L"} {
    error "FPGA part mismatch: expected xc7a35ticsg324-1L"
}
foreach dir {rtl sim constraints scripts docs reports logs/simulation logs/synthesis logs/implementation logs/hardware} {
    file mkdir [file join $project_root $dir]
}
foreach {fileset pattern} {sources_1 rtl/*.v sources_1 rtl/*.vh sim_1 sim/*.v constrs_1 constraints/*.xdc} {
    foreach src [glob -nocomplain -directory $project_root $pattern] {
        if {[llength [get_files -quiet $src]]==0} {add_files -norecurse -fileset $fileset $src}
    }
}
set_property include_dirs [list [file join $project_root rtl]] [get_filesets sources_1]
set_property include_dirs [list [file join $project_root rtl]] [get_filesets sim_1]
set_property top top [get_filesets sources_1]
set_property top tb_top [get_filesets sim_1]
set_property source_set sources_1 [get_filesets sim_1]
set_property target_simulator XSim [current_project]
set_property IS_ENABLED false [get_files [file join $project_root constraints jtag_debug.xdc]]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "SETUP PASS: existing project, part [get_property PART [current_project]]"
