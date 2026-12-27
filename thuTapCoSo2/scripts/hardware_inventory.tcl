source [file join [file dirname [info script]] jtag_host.tcl]
console_open
puts "CONSOLE SNAPSHOT [command 6]"
foreach {name opcode address length} {jedec 159 0 32 sfdp 90 0 256 nvcr 181 0 2 vcr 133 0 1 evcr 101 0 1 lock_testsector 232 16580608 1 boot 3 0 256 testsector 3 16580608 256} {
    set data [raw_read $opcode $address $length]
    write_binary [file join $root logs hardware ${name}.bin] $data
    puts "HARDWARE READ $name ADDRESS=[format %06X $address] LENGTH=$length HEX=[binary encode hex $data]"
}
puts "HARDWARE INVENTORY PASS"
console_close
