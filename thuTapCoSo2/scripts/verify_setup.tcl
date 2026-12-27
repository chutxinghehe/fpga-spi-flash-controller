# Read-only verification of idempotent registration in the existing project.
source [file join [file dirname [info script]] setup_project.tcl]
set before [lsort [get_files -all]]
source [file join [file dirname [info script]] setup_project.tcl]
set after [lsort [get_files -all]]
if {$before ne $after} {error "Repeated setup changed the registered file list"}
if {[llength $after] != [llength [lsort -unique $after]]} {error "Duplicate file registration"}
if {[get_property top [get_filesets sources_1]] ne "top"} {error "Design top mismatch"}
if {[get_property top [get_filesets sim_1]] ne "tb_top"} {error "Simulation top mismatch"}
puts "IDEMPOTENT SETUP PASS: [llength $after] registered files, existing project and correct part"
