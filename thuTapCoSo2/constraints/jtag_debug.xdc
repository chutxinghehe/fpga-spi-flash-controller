# Only the optional JTAG diagnostic transport uses this external scan clock.
    create_clock -name jtag_tck -period 100.0 [get_pins -hier -filter {NAME =~ *command_port/TCK}]
    # Request and response bundles are held stable until a two-FF toggle handshake.
    # Buffer BRAM is read only after an acknowledged completed operation.
    set_clock_groups -asynchronous -group [get_clocks sys_clk] -group [get_clocks jtag_tck]
