source [file join [file dirname [info script]] jtag_host.tcl]
set passed 0
proc check {name actual expected} {
    global passed
    if {$actual ne $expected} {error "HW FAIL $name EXPECTED=$expected ACTUAL=$actual"}
    incr passed
    puts "HW PASS $name EXPECTED=$expected ACTUAL=$actual TIME=[clock format [clock seconds] -format {%Y-%m-%dT%H:%M:%S%z}]"
}
proc controls {{buttons 0} {switches 11} {reset 0} {fault 0}} {
    command 1 0 0 0 0 [expr {($buttons<<18)|($switches<<14)|(1<<13)|($reset<<12)|($fault<<10)}]
}
proc press {buttons {switches 11}} {
    controls $buttons $switches
    after 80
    controls 0 $switches
    after 100
    set r [command 6]
    puts "VIRTUAL BUTTON $buttons SWITCHES=$switches SNAPSHOT=$r"
    return $r
}
console_open
after 100
set r [command 6]
check LOCKED_PARAM [dict get $r writable] 0
check BOOT_ID [dict get $r id] 20BA18
check BOOT_READY [dict get $r ready] 1
check BOOT_FSR [dict get $r flags] 128
set before [raw_read 3 16580608 65536]
set r [command 2 1]
check STATUS_COMMAND [dict get $r error] 0
check STATUS_WIP_WEL_CLEAR [dict get $r status] 0
foreach {name operation} {LOCKED_PROGRAM 3 LOCKED_ERASE 4} {
    set r [command 2 $operation 16580608 1 11]
    check $name [dict get $r error] 1
}
set r [press 1]; check BUTTON_ID_GREEN [dict get $r rgb] 2
set r [press 8]; check BUTTON_READ_GREEN [dict get $r rgb] 2
binary scan [string index $before 0] cu first
check BUTTON_READ_LED [dict get $r led] [expr {$first&15}]
set r [press 2]; check BUTTON_ERASE_LOCK_RED [dict get $r rgb] 4
set r [press 4]; check BUTTON_WRITE_LOCK_RED [dict get $r rgb] 4
set r [press 3]; check BUTTON_MULTIPLE_RED [dict get $r rgb] 4
set after_data [raw_read 3 16580608 65536]
check LOCKED_SECTOR_UNCHANGED [expr {$after_data eq $before}] 1
set r [command 3 6 0 1]; check RAW_WREN_REJECTED [dict get $r error] 13
foreach {name address length} {READ_OUTSIDE_FLASH 16777216 1 READ_CROSS_FLASH 16777215 2 READ_ZERO_LENGTH 16580608 0} {
    set r [command 2 2 $address $length]
    check $name [dict get $r error] 3
}
foreach {name fault expected_id} {MISO_STUCK_HIGH 1 FFFFFF MISO_STUCK_LOW 2 000000} {
    controls 0 11 1 $fault; after 30
    controls 0 11 0 $fault; after 200
    set r [command 6]
    check ${name}_ID [dict get $r id] $expected_id
    check ${name}_NOT_READY [dict get $r ready] 0
    check ${name}_RED [dict get $r rgb] 4
    controls 0 11 1 0; after 30
    controls 0 11 0 0; after 200
    set r [command 6]
    check ${name}_RECOVERY_ID [dict get $r id] 20BA18
    check ${name}_RECOVERY_READY [dict get $r ready] 1
}
set final [raw_read 3 16580608 65536]
check SAFE_TESTS_SECTOR_UNCHANGED [expr {$final eq $before}] 1
controls 0 0
puts "HARDWARE LOCKED TESTS PASS $passed checks (virtual button stimulus enters before real debounce; internal MISO fault injection)"
console_close
