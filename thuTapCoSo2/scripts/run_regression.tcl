# Isolated, timestamped XSim runs with machine-readable PASS/FAIL results.
set root [file normalize [file join [file dirname [info script]] ..]]
set stamp [clock format [clock seconds] -format %Y%m%d_%H%M%S]
set out [file join $root logs simulation $stamp]
file mkdir $out
set bin [file dirname [info nameofexecutable]]
if {![file exists [file join $bin xvlog.bat]]} {
    set bin [file join $::env(XILINX_VIVADO) bin]
}
set f [open [file join $out summary.tsv] w]
puts $f "timestamp\ttool\ttest\texpected\tactual\tstatus\tlog"
set failures 0
set benches {tb_spi_master tb_uart_tx tb_flash_model tb_flash_controller tb_top tb_jtag_scan tb_eeprom_controller}
if {[llength $argv]>0} {set benches $argv}
foreach bench $benches {
    if {$bench ni {tb_spi_master tb_uart_tx tb_flash_model tb_flash_controller tb_top tb_jtag_scan tb_eeprom_controller}} {error "Unknown bench $bench"}
    set dir [file join $out $bench]
    file mkdir $dir
    cd $dir
    set log [open run.log w]
    puts $log "START $stamp [version -short] $bench"
    set ok 1
    foreach command [list \
        [concat [list [file join $bin xvlog.bat] --include [file join $root rtl]] [glob [file join $root rtl *.v]] [glob [file join $root sim *.v]]] \
        [list [file join $bin xelab.bat] $bench -L unisims_ver -debug typical -s snapshot] \
        [list [file join $bin xsim.bat] snapshot -runall -wdb waveform.wdb]] {
        if {[catch {exec {*}$command 2>@1} output]} {puts $log $output; set ok 0; break}
        puts $log $output
        if {[string match *xsim.bat [lindex $command 0]]} {
            if {![string match "*REGRESSION PASS $bench*" $output] || [regexp {FAIL|Fatal:|FATAL} $output]} {set ok 0}
        }
    }
    close $log
    set result [expr {$ok?"PASS":"FAIL"}]
    puts $f "$stamp\t[version -short]\t$bench\tself-checking PASS marker\t$result\t$result\t$dir/run.log"
    flush $f
    puts "REGRESSION $result $bench : $dir/run.log"
    if {!$ok} {incr failures}
}
close $f
cd $root
if {$failures>0} {error "$failures regression benches failed; see $out"}
puts "ALL REGRESSION PASS $out"
