# BÁO CÁO ĐỒ ÁN

**Thiết kế bộ điều khiển SPI đọc/ghi bộ nhớ Flash ngoài trên FPGA Arty A7-35T**

Môi trường: Vivado/XSim 2025.2, Verilog RTL. Giai đoạn: phát triển và kiểm chứng không kết nối FPGA. Ngày cập nhật: 26/12/2026.

## Chương 1. Tổng quan đề tài

### 1.1. Mục tiêu

Xây dựng bộ điều khiển phần cứng có khả năng nhận diện, đọc trạng thái, đọc dữ liệu, page program và sector erase bộ nhớ NOR ngoài. Thiết kế phải có cơ chế bảo vệ vùng nhớ, timeout, phát hiện lỗi và xác minh dữ liệu sau thao tác thay đổi nội dung. Giao diện demo dùng button, switch, LED và UART để có thể quan sát hoạt động độc lập với phần mềm nhúng.

### 1.2. Phạm vi

Sử dụng project `thuTapCoSo2.xpr` hiện có, FPGA Artix-7 `xc7a35ticsg324-1L`, clock 100 MHz. Mọi điều khiển Flash được viết từ đầu bằng Verilog; không sử dụng processor, firmware, AXI SPI/UART/GPIO hoặc Block Design. STARTUPE2 là primitive vật lý được dùng để truy cập CCLK.

Phase 1 gồm nghiên cứu, phát triển RTL/model/testbench, regression, synthesis, implementation, phân tích timing và bitstream. Kết quả hardware của RTL mới chưa tồn tại. Quan sát JEDEC/SR/read do người dùng cung cấp từ thiết kế trước chỉ phục vụ chọn profile nghiên cứu.

## Chương 2. Cơ sở lý thuyết

SPI x1 dùng MOSI, MISO, SCLK và CS. Mode 0 có clock idle low, lấy mẫu cạnh lên, truyền MSB trước. Byte giao dịch được tổ chức thành opcode, địa chỉ và dữ liệu, với CS giữ low trong toàn bộ khung.

NOR Flash program đưa bit 1→0; erase khôi phục bit 1 theo đơn vị sector. Khả năng ghi lại không đồng nghĩa cho phép thay đổi tùy tiện boot image. Trình tự an toàn phải xác nhận WEL, theo dõi WIP, kiểm tra cờ lỗi và đọc lại dữ liệu. FSM thực hiện trình tự trên bằng logic đồng bộ, có đường lỗi rõ ràng.

Profile N25Q128A 3 V được đối chiếu datasheet Micron Rev. T, gồm opcode/geometry/timing tại `HARDWARE_RESEARCH.md`. Profile tương thích với ID tham chiếu không thay thế việc xác định ordering code và layout trên board thực.

## Chương 3. Thiết kế hệ thống

### 3.1. Kiến trúc

```mermaid
flowchart TD
    Clock[100 MHz / reset] --> Inputs[Đồng bộ / debounce / arbitration]
    Inputs --> FC[Flash FSM]
    FC --> Bus[Transaction FSM]
    Bus --> SPI[SPI byte master]
    SPI --> DQ[Flash DQ0 / DQ1 / CS]
    SPI --> Startup[STARTUPE2 → CCLK]
    FC --> Report[UART report snapshot → UART TX]
    FC --> LEDs[LEDs / RGB]
```

`spi_master` truyền tám bit full duplex bằng clock-enable. `spi_transaction` kiểm soát setup/hold của CS, opcode, địa chỉ, số byte và khoảng deselect. `flash_controller` xử lý yêu cầu ở mức thao tác, giữ request fields ổn định cho bus và phát dữ liệu đọc theo `read_valid/read_index`.

API controller gồm operation 3 bit, address 25 bit, length 17 bit, payload 128 bit. Byte đầu payload ở [7:0]. Program hỗ trợ tối đa 16 byte/request ở cấu hình hiện tại và không vượt page 256 byte; length zero và địa chỉ vượt dung lượng bị chặn. UI chỉ yêu cầu một byte. Các thao tác bị từ chối có `done` một chu kỳ cùng mã lỗi và không chuyển xuống bus.

### 3.2. Startup

Reset nhả qua synchronizer. Controller chờ EOS đồng bộ, đợi nguồn, phát ba chu kỳ handover và tám idle clocks với CS high. Sau đó đọc ID, status; nếu WIP còn set thì polling có timeout; đọc FSR và chỉ đưa READY lên khi profile và trạng thái phù hợp. Nhận diện lỗi giữ READY low; BTN0 có thể thử lại bằng thao tác read-only. Không phát WREN hoặc mutation trong startup.

Model STARTUPE2 mô phỏng sự kiện handover một lần cho mỗi lần cấu hình. Reset controller không reset handover hoặc nội dung Flash. Đây là phân biệt cần thiết để tránh coi reset logic là power-cycle của chip.

### 3.3. Program và erase

```mermaid
flowchart LR
    A[Kiểm tra khóa và toàn dải] --> B[Đọc trước nếu program]
    B --> C[Kiểm tra flags]
    C --> D[WREN]
    D --> E[Xác nhận WEL]
    E --> F[Program hoặc erase]
    F --> G[Poll WIP có timeout]
    G --> H[Kiểm tra WEL clear / FSR]
    H --> I[Read-back verify]
    I --> J[Done / kết quả]
```

Program bị chặn nếu `(old & requested) != requested`. Không tự erase khi yêu cầu write. Erase phải aligned và toàn bộ 64 KiB nằm trong cửa sổ được phép. Verify erase đọc lại toàn sector, không chỉ byte đầu. Mọi mismatch làm kết quả thất bại dù WIP đã clear. Timeout làm READY low để yêu cầu nhận diện lại sau khi trạng thái chip được ổn định.

### 3.4. Bảo vệ và hiển thị

`WRITE_ENABLE=0` là mặc định ở controller/top và generic build. Hardware khóa không phát 06/02/D8; mutation bị tối ưu khỏi bản tổng hợp khóa. Mở khóa cần tổng hợp lại sau xác minh phần cứng, không có nút hoặc lệnh UART unlock. Không có opcode chip/bulk erase trong DUT.

Cửa sổ [FD0000, FE0000) là đề xuất test, chưa xác nhận an toàn. Boot [000000, 400000) và vùng reserved [FE0000, 1000000) không được mutation. Tất cả exclusive bounds dùng ít nhất 25 bit.

Buttons có synchronizer/debounce; switch đồng bộ hai FF. Cửa sổ gom nút giúp từ chối nhiều nút gần đồng thời. Không nhận yêu cầu khi controller hoặc báo cáo UART bận. Báo cáo snapshot chứa ID, status, flags, dữ liệu và mã lỗi thực; VERIFY chỉ PASS sau xác minh. Bản UART được testbench giải mã từng frame.

## Chương 4. Mô phỏng và kiểm thử

### 4.1. Môi trường

XSim chạy năm self-checking testbench. Flash model độc lập với header/FSM của DUT, mô phỏng trên chân SPI, có WEL/WIP, busy delay, program AND, sector erase, FSR và trễ MISO 7 ns. Model giữ hai sector FC0000–FDFFFF cộng sentinel boot/reserved; các địa chỉ khác đọc FF. Đây là model chức năng rút gọn, không phải model đầy đủ về endurance, power loss hoặc mọi mode của chip.

Testbench dùng delay/timeout rút gọn qua parameter, giữ nguyên geometry thực 64 KiB. Kiểm tra cả số clock, CS boundaries, MOSI setup/hold, khoảng deselect và nội dung dữ liệu. Mỗi bench có watchdog và marker PASS; log/wave được lưu theo timestamp.

### 4.2. Kết quả thực tế

Regression `logs/simulation/20261226_005012/` đã chạy thành công cả năm bench. Đủ 30 mã TC01–TC30 có marker PASS. Ngoài bộ bắt buộc, có kiểm tra program 16 byte kết thúc đúng page, cờ lỗi program/erase, WREN bị từ chối, timeout erase, MISO high-Z, UI busy, nút lệch trong cửa sổ và nội dung UART khi nhận diện sai/phục hồi. File UART cuối có 1682 byte, 98 chuỗi CRLF và không có CR bị lặp do xử lý newline của Windows.

| Nhóm | Kết quả quan sát |
|---|---|
| SPI / startup | Tám clock/byte, 1 MHz ở bench SPI; 3 handover + 8 idle bên ngoài |
| ID / status | Model trả 20BA18, SR/FSR được nhận và kiểm tra |
| Program / erase | Erase đủ sector; program 0B và nhiều byte; read-back trùng khớp |
| Bảo vệ | Khóa mặc định, vùng cấm, địa chỉ cuối/vượt flash, page/sector crossing đều bị chặn |
| Chèn lỗi | Unknown ID, MISO stuck, WEL/flags, WIP timeout và mismatch được phát hiện |
| Reset | Giao dịch read bị abort, khôi phục nhận diện, nội dung model tồn tại qua reset |
| UI / UART | Debounce, nhiều nút, busy, zero-extension, LED và UART được kiểm tra |

Chi tiết từng ca, thời điểm, expected/actual và raw log nằm trong `reports/TEST_REPORT.md`. Các lần thất bại ban đầu và cách sửa được giữ trong DEBUG_LOG; không được tính là PASS của lần chạy đầu.

### 4.3. Triển khai và giới hạn timing

Số liệu synthesis/implementation/timing cuối cùng được ghi trong `reports/RESOURCE_REPORT.md`, trích từ báo cáo Vivado của đúng bản nguồn. Build script không công nhận slack âm và không hạ DRC. Ràng buộc 100 MHz áp dụng cho toàn bộ logic nội bộ; ngân sách routing data path áp dụng cho I/O bất đồng bộ, EOS/reset và CCLK. Việc đánh giá các đường ngoài chip và metastability cần được đọc cùng phạm vi model, báo cáo CDC và checklist phần cứng; không coi simulation là đo board.

Kiểm tra synthesis OOC bổ sung đã thực hiện với controller WRITE_ENABLE=1, đạt 494 LUT và 485 registers tại log `logs/synthesis/controller_unlocked_20261226_005023/`. Đây là kiểm tra khả năng tổng hợp các nhánh program/erase; chưa place/route bản mở khóa và không tạo bitstream mở khóa. Luồng XSim trực tiếp từ project cũng chạy `tb_uart_tx` PASS; setup lặp lại không thêm source trùng.

## Chương 5. Triển khai phần cứng thực tế — PENDING HARDWARE

Các bằng chứng hardware đã có trong workspace gồm inventory/locked tests/UART ở chế độ khóa. Tuy nhiên, tại lượt cập nhật hiện tại, probe runtime mới dừng sau `open_hw_manager` nên chưa xác nhận được session phần cứng đang mở ổn định để chạy mutation demo mới.

Đã bổ sung luồng vận hành:

- `RUN_DEMO.bat` (nạp bitstream demo writable đã xác minh, không tự mutation khi startup).
- `RESTORE_FLASH.bat` (khôi phục sector test từ backup gốc).
- `scripts/build_demo.tcl` (build bitstream demo vật lý `WRITE_ENABLE=1 DEBUG_JTAG=0` sau khi evidence check PASS).
- `scripts/restore_testsector.tcl` (restore đúng FD0000-FDFFFF, verify byte-for-byte, kiểm tra sector lân cận).

Trạng thái hiện tại của mutation demo vật lý: **BLOCKED** vì workspace chưa có đủ backup/evidence/bitstream writable đã xác minh để launcher tự động chạy hết chuỗi.

Workflow đã chuẩn bị: build bitstream khóa → mở Hardware Manager → xác nhận device → program SRAM qua JTAG → capture UART → kiểm tra startup/ID/status/read → đối chiếu part/geometry/layout/backup → đánh giá cho phép mutation tại vùng test → build được duyệt → test erase/program/readback/reset và thu log. ILA có thể được thêm cho state, CS, SCLK, ID, status và error khi cần chẩn đoán; thiết kế hiện tại chưa tích hợp ILA.

Mọi bằng chứng mới cần gắn timestamp, version bitstream/hash, trạng thái board và raw log. Kết quả phần cứng tham chiếu từ thiết kế cũ không được chuyển thành kết quả của chương này.

## Chương 6. Kết luận và hướng phát triển

Thiết kế thực hiện chức năng điều khiển SPI NOR bằng RTL có phân lớp rõ ràng và cơ chế bảo vệ trước mutation. Regression hiện tại xác nhận các chức năng và lỗi đã liệt kê trên model độc lập. Hồ sơ build và timing được quản lý riêng để có thể truy vết.

Các bước tiếp theo gồm xác minh trên kit, chốt part/layout, đánh giá timing chân CCLK/MISO thực và retention sau power-cycle theo quy trình an toàn. Có thể mở rộng buffer program lên một page, thêm SFDP/extended ID read-only, hỗ trợ profile khác đã được đối chiếu hoặc bổ sung ILA; các thay đổi này cần regression và build lại.

## Tài liệu tham khảo

1. Digilent, [Arty A7-35 Master XDC](https://github.com/Digilent/digilent-xdc/blob/master/Arty-A7-35-Master.xdc).
2. AMD, [7 Series FPGAs Configuration User Guide UG470 v1.17](https://docs.amd.com/api/khub/documents/FOs3lXmlcWxBhTIFxVKyGA/content).
3. Micron, [N25Q128A 3 V datasheet Rev. T](https://media.digikey.com/pdf/Data%20Sheets/Micron%20Technology%20Inc%20PDFs/N25Q128A.pdf), bản lưu qua DigiKey; xem HARDWARE_RESEARCH.md.
4. Raw XSim/Vivado logs và các reports sinh từ project trong workspace hiện tại; danh sách tại TEST_REPORT và RESOURCE_REPORT.
