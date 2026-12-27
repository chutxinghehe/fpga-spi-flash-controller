`ifndef FLASH_CONFIG_VH
`define FLASH_CONFIG_VH
// Micron N25Q128A 3 V profile, Rev. T. Identity alone does not authorize writes.
`define EXPECTED_JEDEC_ID 24'h20BA18
`define FLASH_SIZE 25'h1000000
`define ADDRESS_WIDTH 24
`define PAGE_SIZE 256
`define SECTOR_SIZE 65536
`define ERASE_OPCODE 8'hD8
`define SYSTEM_FREQUENCY 100000000
`define SPI_FREQUENCY 1000000
`define SPI_HALF_DIV 50
`define POWER_UP_CYCLES 1000000
`define PROGRAM_TIMEOUT_CYCLES 2000000
`define ERASE_TIMEOUT_CYCLES 500000000
`define TEST_ADDRESS 25'h0FD0000
`define TEST_END 25'h0FE0000
`define OP_ID 3'd0
`define OP_STATUS 3'd1
`define OP_READ 3'd2
`define OP_PROGRAM 3'd3
`define OP_ERASE 3'd4
`define ERR_NONE 4'd0
`define ERR_LOCKED 4'd1
`define ERR_ID 4'd2
`define ERR_ADDRESS 4'd3
`define ERR_BOUNDARY 4'd4
`define ERR_TIMEOUT 4'd5
`define ERR_WEL 4'd6
`define ERR_NEEDS_ERASE 4'd7
`define ERR_VERIFY 4'd8
`define ERR_FLAGS 4'd9
`define ERR_BUTTONS 4'd10
`define ERR_NOT_READY 4'd11
`endif
