# Restore only the approved test sector FD0000-FDFFFF from flash_before_16MiB.bin.
source [file join [file dirname [info script]] jtag_host.tcl]
set TEST_ADDR 16580608
set TEST_SIZE 65536
set FLASH_SIZE 16777216
set marker {FLASH RETENTION TEST}
proc check {name actual expected} {
    if {$actual ne $expected} {error "RESTORE FAIL $name EXPECTED=$expected ACTUAL=$actual"}
    puts "RESTORE PASS $name VALUE=$actual"
}
proc mutate {name op address length payload} {
    set r [command 2 $op $address $length $payload]
    check $name [dict get $r error] 0
}
set backup_path [file join $root logs hardware flash_before_16MiB.bin]
if {![file exists $backup_path]} {error "Missing backup file: $backup_path"}
if {[file size $backup_path] != $FLASH_SIZE} {error "Backup size mismatch: [file size $backup_path]"}
set f [open $backup_path rb]
fconfigure $f -translation binary
seek $f $TEST_ADDR
set original [read $f $TEST_SIZE]
close $f
if {[string length $original] != $TEST_SIZE} {error "Failed to load full test sector from backup"}
set marker_len [string length $marker]
if {[string range $original 0 [expr {$marker_len-1}]] ne $marker} {
    error "Backup test-sector marker mismatch; refusing restore"
}
console_open
set snap [command 6]
check EXPECTED_JEDEC [dict get $snap id] 20BA18
check CONTROLLER_READY [dict get $snap ready] 1
check WRITABLE_BITSTREAM [dict get $snap writable] 1
set prev_before [raw_read 3 [expr {$TEST_ADDR-65536}] 65536]
set next_before [raw_read 3 [expr {$TEST_ADDR+65536}] 65536]
set current [raw_read 3 $TEST_ADDR $TEST_SIZE]
if {$current ne $original} {
    mutate ERASE_TEST_SECTOR 4 $TEST_ADDR 1 0
    for {set offset 0} {$offset<$TEST_SIZE} {incr offset 16} {
        set part [string range $original $offset [expr {$offset+15}]]
        if {$part eq [string repeat [binary format H2 FF] 16]} {continue}
        set value 0
        for {set i 0} {$i<16} {incr i} {
            binary scan [string index $part $i] cu b
            set value [expr {$value | ($b << (8*$i))}]
        }
        mutate RESTORE_CHUNK_$offset 3 [expr {$TEST_ADDR+$offset}] 16 $value
    }
}
set restored [raw_read 3 $TEST_ADDR $TEST_SIZE]
check TESTSECTOR_RESTORED [expr {$restored eq $original}] 1
check PREV_SECTOR_UNCHANGED [expr {[raw_read 3 [expr {$TEST_ADDR-65536}] 65536] eq $prev_before}] 1
check NEXT_SECTOR_UNCHANGED [expr {[raw_read 3 [expr {$TEST_ADDR+65536}] 65536] eq $next_before}] 1
puts "RESTORE TESTSECTOR PASS ADDRESS=[format %06X $TEST_ADDR] SIZE=$TEST_SIZE"
console_close