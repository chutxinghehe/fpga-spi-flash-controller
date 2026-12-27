source [file join [file dirname [info script]] jtag_host.tcl]
set passed 0
proc check {name actual expected} {
    global passed
    if {$actual ne $expected} {error "HW FAIL $name EXPECTED=$expected ACTUAL=$actual"}
    incr passed
    puts "HW PASS $name EXPECTED=$expected ACTUAL=$actual TIME=[clock format [clock seconds] -format {%Y-%m-%dT%H:%M:%S%z}]"
}
proc controls {{buttons 0} {switches 11} {reset 0}} {
    command 1 0 0 0 0 [expr {($buttons<<18)|($switches<<14)|(1<<13)|($reset<<12)}]
}
proc press {buttons {switches 11} {wait 200}} {
    controls $buttons $switches; after 80; controls 0 $switches; after $wait
    set r [command 6]
    puts "VIRTUAL BUTTON $buttons SWITCHES=$switches SNAPSHOT=$r"
    return $r
}
proc mutation {name op address length payload} {
    set start [clock milliseconds]
    set r [command 2 $op $address $length $payload]
    check $name [dict get $r error] 0
    puts "MUTATION VERIFIED $name ADDRESS=[format %06X $address] LENGTH=$length ELAPSED_MS=[expr {[clock milliseconds]-$start}] FSR=[dict get $r flags] SR=[dict get $r status]"
}
if {[catch {exec python [file join $root scripts verify_mutation_evidence.py] --check} reason]} {error "Mutation evidence rejected: $reason"}
console_open
check UNLOCKED_PARAM [dict get [command 6] writable] 1
check STARTUP_READY [dict get [command 6] ready] 1
set backup [open [file join $root logs hardware flash_before_16MiB.bin] rb]
fconfigure $backup -translation binary
seek $backup 16515072; set neighbor_before [read $backup 65536]
seek $backup 16580608; set test_before [read $backup 65536]
seek $backup 16646144; set reserved_before [read $backup 131072]
close $backup
set marker {FLASH RETENTION TEST}
check APPROVED_ORIGINAL_MARKER [string range $test_before 0 [expr {[string length $marker]-1}]] $marker
foreach {name op address length expected} {
    BOOT_PROGRAM_REJECT 3 0 1 3
    BOOT_ERASE_REJECT 4 0 1 3
    BEFORE_WINDOW_REJECT 3 16580607 1 3
    AFTER_WINDOW_REJECT 3 16646144 1 3
    RANGE_CROSS_WINDOW_REJECT 3 16646143 2 3
    ADDRESS_25BIT_REJECT 3 16777216 1 3
    PAGE_CROSSING_REJECT 3 16580863 2 4
    OVERLONG_PROGRAM_REJECT 3 16580608 17 4
    UNALIGNED_ERASE_REJECT 4 16580609 1 4
    ERASE_LENGTH_REJECT 4 16580608 2 4
    ZERO_LENGTH_REJECT 3 16580608 0 3
} {
    check $name [dict get [command 2 $op $address $length 0] error] $expected
}
mutation ERASE_INITIAL 4 16580608 1 0
set erased [raw_read 3 16580608 65536]
check ENTIRE_64K_FF [expr {$erased eq [string repeat [binary format H2 FF] 65536]}] 1
mutation PROGRAM_0B 3 16580608 1 11
check READ_BACK_0B [binary encode hex [raw_read 3 16580608 1]] 0b
set r [press 8]
check BUTTON_READ_LED_1011 [dict get $r led] 11
check BUTTON_READ_GREEN [dict get $r rgb] 2
check NEEDS_ERASE_0_TO_1 [dict get [command 2 3 16580608 1 255] error] 7
check NEEDS_ERASE_DATA_PRESERVED [binary encode hex [raw_read 3 16580608 1]] 0b
set bytes [binary format H* 00112233445566778899aabbccddeeff]
set value 0
for {set i 0} {$i<16} {incr i} {binary scan [string index $bytes $i] cu b; set value [expr {$value|($b<<(8*$i))}]}
mutation PROGRAM_16B_PAGE_END 3 16580848 16 $value
check READ_BACK_16B [binary encode hex [raw_read 3 16580848 16]] 00112233445566778899aabbccddeeff
mutation PROGRAM_BIT_CLEAR 3 16580608 1 3
check READ_BACK_03 [binary encode hex [raw_read 3 16580608 1]] 03
controls 0 11 1; after 30; controls 0 11 0; after 250
check RESET_REDETECT [dict get [command 6] ready] 1
check RETENTION_CONTROLLER_RESET [binary encode hex [raw_read 3 16580608 1]] 03
after 1000
check RETENTION_DELAY [binary encode hex [raw_read 3 16580848 16]] 00112233445566778899aabbccddeeff
# Exercise the normal button route, including debounce, UART and indicators.
set r [press 2 11 2000]
check BUTTON_ERASE_GREEN [dict get $r rgb] 2
set r [press 4 11 200]
check BUTTON_PROGRAM_GREEN [dict get $r rgb] 2
set r [press 8]
check BUTTON_READ_0B_LED [dict get $r led] 11
check BUTTON_PROGRAM_ZERO_EXTEND [binary encode hex [raw_read 3 16580608 1]] 0b
set r [press 4 15 200]
check BUTTON_NEEDS_ERASE_RED [dict get $r rgb] 4
check BUTTON_NO_AUTO_ERASE [binary encode hex [raw_read 3 16580608 1]] 0b
mutation ERASE_BEFORE_RESTORE 4 16580608 1 0
for {set offset 0} {$offset<65536} {incr offset 16} {
    set part [string range $test_before $offset [expr {$offset+15}]]
    if {$part eq [string repeat [binary format H2 FF] 16]} {continue}
    set value 0
    for {set i 0} {$i<16} {incr i} {binary scan [string index $part $i] cu b; set value [expr {$value|($b<<(8*$i))}]}
    mutation RESTORE_ORIGINAL_CHUNK_$offset 3 [expr {16580608+$offset}] 16 $value
}
set restored [raw_read 3 16580608 65536]
check TESTSECTOR_RESTORED_EXACTLY [expr {$restored eq $test_before}] 1
check PREVIOUS_SECTOR_UNCHANGED [expr {[raw_read 3 16515072 65536] eq $neighbor_before}] 1
check RESERVED_FE_UNCHANGED [expr {[raw_read 3 16646144 65536] eq [string range $reserved_before 0 65535]}] 1
check RESERVED_FF_UNCHANGED [expr {[raw_read 3 16711680 65536] eq [string range $reserved_before 65536 end]}] 1
controls 0 0 1; after 30; controls 0 0 0; after 200
puts "HARDWARE MUTATION TESTS PASS $passed checks; original test sector restored. Controller-reset retention tested; physical power-cycle NOT RUN."
console_close
