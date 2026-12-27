# Usage: vivado -mode batch -source scripts/run_simulation.tcl -tclargs tb_top
source [file join [file dirname [info script]] setup_project.tcl]
set bench tb_top
if {[llength $argv]>0} {set bench [lindex $argv 0]}
if {$bench ni {tb_spi_master tb_uart_tx tb_flash_model tb_flash_controller tb_top}} {error "Unknown testbench $bench"}
set_property top $bench [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
set_property xsim.elaborate.debug_level all [get_filesets sim_1]
launch_simulation -simset sim_1 -mode behavioral
close_sim
set_property top tb_top [get_filesets sim_1]
