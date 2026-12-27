set report_root [file normalize [file join [file dirname [info script]] .. reports]]
file mkdir $report_root
report_timing_summary -delay_type min_max -report_unconstrained -check_timing_verbose -file [file join $report_root timing_summary.rpt]
report_utilization -hierarchical -file [file join $report_root utilization.rpt]
report_drc -file [file join $report_root drc.rpt]
report_clock_interaction -file [file join $report_root clock_interaction.rpt]
report_methodology -file [file join $report_root methodology.rpt]
report_cdc -file [file join $report_root cdc.rpt]
check_timing -verbose -file [file join $report_root check_timing.rpt]
