source [file join [file dirname [info script]] jtag_host.tcl]
console_open
set phase before
if {[llength $argv] && [lindex $argv 0] eq "after"} {set phase after}
set path [file join $root logs hardware flash_${phase}_16MiB.bin]
if {[file exists $path]} {error "Backup already exists; never overwrite $path"}
set f [open ${path}.partial wb]; fconfigure $f -translation binary
set started [clock milliseconds]
if {$phase eq "after"} {
    set reference [open [file join $root logs hardware flash_before_16MiB.bin] rb]
    fconfigure $reference -translation binary
}
for {set address 0} {$address<16777216} {incr address 65536} {
    set data [raw_read 3 $address 65536]
    if {$phase eq "after" && $data ne [read $reference 65536]} {error "Post-test full Flash differs from original at [format %06X $address]"}
    puts -nonewline $f $data
    flush $f
    puts "BACKUP READ [format %06X $address] 65536 bytes elapsed=[expr {([clock milliseconds]-$started)/1000}]s"
}
close $f
if {$phase eq "after"} {close $reference}
file rename ${path}.partial $path
foreach address {0 65536 16515072 16580608 16646144 16711680} {
    set original [open $path rb]; fconfigure $original -translation binary
    seek $original $address; set expected [read $original 65536]; close $original
    set actual [raw_read 3 $address 65536]
    if {$actual ne $expected} {error "Backup repeat-read mismatch at [format %06X $address]"}
    puts "BACKUP REPEAT-READ PASS [format %06X $address]"
}
puts "FULL FLASH BACKUP PASS $path [file size $path] bytes"
console_close
