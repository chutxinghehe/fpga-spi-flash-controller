# Bộ điều khiển SPI NOR Flash & EEPROM bằng Verilog (Arty A7-35T)

- **SPI NOR Flash (N25Q128A):** Đã thiết kế RTL, mô phỏng và triển khai thực tế trên kit Arty A7-35T (đọc JEDEC ID, status/flags, đọc, xóa sector và ghi byte; mặc định khóa ghi/xóa ở mức tham số tổng hợp `WRITE_ENABLE = 0` để đảm bảo an toàn cho vùng cấu hình FPGA).
- **EEPROM (SPI):** Đã hoàn thiện thiết kế **RTL** (`eeprom_controller.v`) và **kiểm thử trên mô phỏng** (`eeprom_model.v`, `tb_eeprom_controller.v`). Phần này chưa triển khai trên mạch thật do hạn chế về phần cứng.

## Video mô phỏng & báo cáo
- **Video mô phỏng sản phẩm:** [ttcs2 - Google Drive](https://drive.google.com/drive/folders/1ehtcc_1f8MOX5LrOf1MwGkvijsPEy5QL)
- **Báo cáo đồ án (PDF):** [`latex_bao_cao_spi_flash/baocao_SPI_Flash_EEPROM__2_.pdf`](latex_bao_cao_spi_flash/baocao_SPI_Flash_EEPROM__2_.pdf)

## Thông số kỹ thuật chính

| Thành phần | Giá trị |
|---|---|
| Kit FPGA | Digilent Arty A7-35T (`xc7a35ticsg324-1L`) |
| Clock hệ thống | 100 MHz |
| Giao tiếp bộ nhớ | SPI x1, Mode 0 (ban đầu 1 MHz), `CCLK` đi qua `STARTUPE2` |
| Giao tiếp quan sát | UART 115200 8N1 & LED/RGB LED trên board |
| Công cụ phát triển | Vivado 2025.2 |
| Vùng nhớ thử nghiệm (Flash) | Sector `0xFD0000–0xFDFFFF` |

## Cấu trúc project

```text
.
├── latex_bao_cao_spi_flash/        # Báo cáo đồ án (LaTeX, hình ảnh, PDF & ZIP)
│   ├── main.tex
│   ├── bia.tex, modau.tex, chuong1.tex ...
│   ├── figures/
│   ├── baocao_SPI_Flash_EEPROM__2_.pdf
│   └── baocao_SPI_Flash_EEPROM__2_.zip
├── thuTapCoSo2/                    # Project Vivado
│   ├── rtl/                        # Mã nguồn Verilog RTL
│   ├── sim/                        # Mô hình bộ nhớ & testbench mô phỏng
│   ├── constraints/                # File ràng buộc chân (XDC)
│   └── thuTapCoSo2.xpr             # File project Vivado
├── images/                         # Tổng hợp hình ảnh thực nghiệm & mô phỏng
├── .gitignore
└── README.md
```

### Các module RTL chính (`thuTapCoSo2/rtl/`)
- `top.v`: Module đỉnh kết nối nút nhấn, switch, LED, RGB LED, UART và bộ điều khiển Flash.
- `flash_controller.v` & `flash_startup.v`: Máy trạng thái điều khiển đọc ID, status/flags, read, erase và program cho SPI NOR Flash.
- `eeprom_controller.v`: Bộ điều khiển giao tiếp EEPROM qua SPI (đã kiểm chứng trên mô phỏng).
- `spi_master.v` & `spi_transaction.v`: Tầng giao tiếp SPI Mode 0 và thực thi transaction.
- `startup_wrapper.v`: Bọc primitive `STARTUPE2` để điều khiển chân `CCLK` của SPI Flash trên Artix-7.
- `uart_tx.v` & `uart_report.v`: Gửi trạng thái và dữ liệu đọc được qua UART 115200 8N1.
- `jtag_scan.v` & `jtag_console.v`: Hỗ trợ quét và kiểm tra qua JTAG.
- `debounce.v`, `reset_sync.v`, `clock_enable.v`, `led_controller.v`: Các khối đồng bộ nút nhấn/reset, chia tần và điều khiển LED.

## Chức năng điều khiển trên board Arty A7-35T

| Điều khiển | Chức năng |
|---|---|
| `BTN0` | Đọc lại JEDEC ID (`20 BA 18`), status và flags |
| `BTN1` | Xóa sector thử nghiệm (`FD0000–FDFFFF`) *(bản khóa ghi sẽ báo `WRITE PROTECTED`)* |
| `BTN2` | Ghi `{4'b0, SW}` vào địa chỉ `FD0000` *(bản khóa ghi sẽ báo `WRITE PROTECTED`)* |
| `BTN3` | Đọc 1 byte tại địa chỉ `FD0000` |
| `LED[3:0]` | Hiển thị 4 bit thấp của dữ liệu đọc gần nhất |
| `RGB LED` | Blue: Ready · Yellow: Busy · Green: Success · Red: Error |

## Hình ảnh dự án
- Bộ hình ảnh thực nghiệm trên board, tổng hợp Vivado và kết quả mô phỏng được lưu riêng tại: [`images/`](images/)

## Video mô phỏng & báo cáo
- **Video mô phỏng sản phẩm:** [ttcs2 - Google Drive](https://drive.google.com/drive/folders/1ehtcc_1f8MOX5LrOf1MwGkvijsPEy5QL)
- **Báo cáo đồ án (PDF):** [`latex_bao_cao_spi_flash/baocao_SPI_Flash_EEPROM__2_.pdf`](latex_bao_cao_spi_flash/baocao_SPI_Flash_EEPROM__2_.pdf)
