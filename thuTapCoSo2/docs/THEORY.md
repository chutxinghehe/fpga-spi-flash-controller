# Lý thuyết ngắn — SPI Flash trên FPGA

Tài liệu đọc nhanh, khoảng 2–3 trang A4 khi in cỡ chữ thông thường. Chi tiết thông số và nguồn nằm trong HARDWARE_RESEARCH.md.

## 1. SPI là gì?

SPI truyền bit nối tiếp giữa master và slave. Trong thiết kế này FPGA là master, Flash là slave. Không có CPU: FSM và thanh ghi tạo toàn bộ tín hiệu.

| Tín hiệu | Chiều | Ý nghĩa |
|---|---|---|
| MOSI / DQ0 | FPGA → Flash | Lệnh, địa chỉ, dữ liệu ghi |
| MISO / DQ1 | Flash → FPGA | ID, status, dữ liệu đọc |
| SCLK / CCLK | FPGA → Flash | Nhịp dịch bit |
| CS# | FPGA → Flash | Low chọn chip; high kết thúc giao dịch |

Mode 0: CPOL=0, CPHA=0; SCLK nghỉ low. MOSI có sẵn trước cạnh lên; cả hai phía lấy mẫu ở cạnh lên và thay bit ở cạnh xuống. Byte truyền MSB trước. Một byte dùng tám chu kỳ. Full duplex nghĩa là master đồng thời gửi và nhận; các byte nhận trong pha opcode/address thường bị bỏ qua.

Clock FPGA luôn 100 MHz; bộ chia tạo clock-enable để đổi SCLK mỗi 50 chu kỳ, do đó SCLK = 100 MHz/(2×50) = 1 MHz. Không dùng SCLK làm clock nội bộ.

## 2. Flash, EEPROM và lý do phải erase

Flash NOR và EEPROM giữ dữ liệu khi mất nguồn. EEPROM thường cho cập nhật đơn vị nhỏ; NOR dùng program theo page và erase theo sector. Bit Flash đã erase có giá trị 1. Program đưa 1→0; muốn 0→1 cần erase cả vùng theo geometry.

| Đơn vị | Trong profile đang dùng |
|---|---|
| Byte | 8 bit, địa chỉ nhỏ nhất |
| Page | 256 byte; không program vượt page |
| Sector | 64 KiB; erase ảnh hưởng toàn sector |
| Block | Thuật ngữ tùy hãng, phải đọc datasheet |

Program mong muốn `new` chỉ hợp lệ khi `(old & new) == new`. Controller kiểm tra trước, không tự erase. Ví dụ FF → 0B hợp lệ; 0B → FF cần erase. Dữ liệu khác trong sector cũng bị xóa nếu erase.

## 3. Các lệnh được dùng

| Opcode | Chức năng | Khung SPI x1 |
|---|---|---|
| 9F | Read ID | opcode + nhận 3 byte |
| 05 | Read status | opcode + nhận status |
| 70 | Read flag status | opcode + nhận flags |
| 06 | Write enable | opcode, sau đó CS high |
| 03 | Read | opcode + 3 byte address + nhận N byte |
| 02 | Page program | opcode + 3 byte address + gửi N byte |
| D8 | Sector erase | opcode + 3 byte address |

Status bit WIP=1 nghĩa là chip bận, WEL=1 nghĩa là latch cho phép ghi đã được đặt. Controller phát WREN, đọc xác nhận WEL, phát mutation, polling WIP có timeout, đọc cờ lỗi, rồi verify. Đọc FF không chứng minh vùng đó được phép xóa. Hardware mặc định khóa; không phát cả WREN khi bị khóa.

## 4. FSM và sơ đồ khối

FSM là máy trạng thái hữu hạn: ở mỗi cạnh clock, trạng thái và dữ liệu đầu vào quyết định hành động tiếp theo. Các module nhỏ làm nhiệm vụ rõ ràng:

```mermaid
flowchart LR
    Buttons[Buttons và switches] --> Input[Đồng bộ / debounce / chọn lệnh]
    Input --> Controller[Flash controller FSM]
    Controller --> Transaction[Transaction: CS / opcode / address / bytes]
    Transaction --> SPI[SPI master + clock enable]
    SPI --> Flash[Flash NOR]
    SPI --> Startup[STARTUPE2: CCLK]
    Controller --> UART[Snapshot báo cáo → UART TX]
    Controller --> LED[LED / RGB]
```

| Module | Nhiệm vụ |
|---|---|
| reset_sync / debounce | Reset nhả đồng bộ; lọc nút và tạo một xung nhấn |
| clock_enable / spi_master | Chia nhịp enable, dịch tám bit Mode 0 |
| spi_transaction | Giữ CS giữa các byte, bảo đảm setup/hold/deselect |
| flash_startup / startup_wrapper | Chờ EOS/nguồn, handover CCLK, idle clocks |
| flash_controller | Bảo vệ, tuần tự lệnh, kiểm tra, timeout, verify |
| uart_tx / uart_report | Tạo khung 8N1, chuyển snapshot thật sang ASCII |
| led_controller / top | Hiển thị, nối hệ thống và phân xử nút |

STARTUPE2 nối SCLK từ logic tới chân cấu hình CCLK sau startup. Ba chu kỳ đầu dùng chuyển nguồn clock; startup bổ sung tám idle clocks khi CS high trước ID. CCLK không được gán như GPIO L16.

## 5. Ví dụ ghi/đọc 0B

Chỉ trong simulation đã mở khóa hoặc sau xác minh phần cứng đầy đủ:

1. Erase sector FD0000; poll, kiểm tra flags, verify toàn sector FF.
2. Yêu cầu program byte 0B tại FD0000; đọc trước để xác nhận có thể program.
3. WREN → WEL → program → WIP polling → flags.
4. Read-back bằng 03, so sánh 0B; chỉ lúc đó báo VERIFY PASS.
5. BTN3 đọc lại; LED hiển thị B. Trên bitstream mặc định, BTN1/BTN2 trả WRITE PROTECTED.

## 6. Câu hỏi phản biện

| Câu hỏi | Trả lời ngắn |
|---|---|
| Vì sao không ghi đè FF lên 0B? | Có bit cần đổi 0→1, phải erase trước |
| Vì sao cần WREN riêng? | Đặt WEL để chip chấp nhận mutation |
| WIP hết là đủ kết luận thành công? | Chưa; phải xem flags và đọc lại |
| Vì sao giữ CS low giữa các byte? | Chip cần nhận chúng trong cùng giao dịch |
| Vì sao không phát SCLK qua L16 XDC? | Đây là chân cấu hình dedicated, dùng STARTUPE2 |
| Vì sao ID đúng vẫn khóa? | ID không xác nhận đủ variant và layout an toàn |
| Simulation chứng minh retention thật? | Chỉ chứng minh model giữ dữ liệu qua reset controller; retention vật lý cần kit và phép đo |

## 7. Gắn với quy trình demo an toàn

- Luồng demo vật lý cần hai cấu hình bitstream tách biệt:
    - Demo thao tác nút thật: `WRITE_ENABLE=1 DEBUG_JTAG=0` để loại đường override JTAG.
    - Restore tự động: `WRITE_ENABLE=1 DEBUG_JTAG=1` để host điều khiển phục hồi sector backup.
- Cả hai chỉ hợp lệ sau khi kiểm tra identity/geometry/layout/backup PASS.
- Vì vậy launcher được thiết kế để trả `BLOCKED` khi thiếu evidence thay vì cố mutation cưỡng bức.
