# Bộ điều khiển SPI NOR Flash & EEPROM bằng Verilog (Arty A7-35T)

Đồ án cá nhân Thực tập cơ sở 2: thiết kế **bộ điều khiển SPI NOR Flash** viết hoàn toàn bằng **Verilog thuần RTL** (không sử dụng CPU, firmware hay IP giao tiếp) và đã triển khai, kiểm thử thực tế trên kit **Digilent Arty A7-35T** (`xc7a35ticsg324-1L`).

> **Trạng thái triển khai:**
> - **SPI NOR Flash (N25Q128A):** Đã thiết kế RTL, mô phỏng và triển khai thực tế trên kit Arty A7-35T (đọc JEDEC ID, status/flags, đọc, xóa sector và ghi byte; mặc định khóa ghi/xóa ở mức tham số tổng hợp `WRITE_ENABLE = 0` để đảm bảo an toàn cho vùng cấu hình FPGA).
> - **EEPROM (SPI):** Đã hoàn thiện thiết kế **RTL** (`eeprom_controller.v`) và **kiểm thử trên mô phỏng** (`eeprom_model.v`, `tb_eeprom_controller.v`). Phần này chưa triển khai trên mạch thật do hạn chế về phần cứng.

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

### 1. Thực nghiệm trên board Arty A7-35T (SPI NOR Flash)

| Khởi tạo & đọc JEDEC ID | Ghi dữ liệu (`WRITE`) | Đọc lại & xóa sector (`READ` / `ERASE`) |
|---|---|---|
| ![Khởi tạo trên phần cứng](latex_bao_cao_spi_flash/figures/hw_unlocked_init.jpg) | ![Ghi dữ liệu trên phần cứng](latex_bao_cao_spi_flash/figures/hw_unlocked_write.jpg) | ![Đọc và xóa trên phần cứng](latex_bao_cao_spi_flash/figures/hw_unlocked_read_erase.jpg) |

### 2. Tổng hợp & triển khai trên Vivado

![Sơ đồ RTL](latex_bao_cao_spi_flash/figures/vivado_rtl_schematic.png)

| Tài nguyên sử dụng (Utilization) | Phân tích định thời (Timing) |
|---|---|
| ![Utilization](latex_bao_cao_spi_flash/figures/vivado_utilization.png) | ![Timing](latex_bao_cao_spi_flash/figures/vivado_timing.png) |

### 3. Kết quả mô phỏng SPI NOR Flash & EEPROM (Vivado XSim)

| Mô phỏng đọc/ghi SPI Flash | Log khởi động qua UART |
|---|---|
| ![Mô phỏng Flash Controller](latex_bao_cao_spi_flash/figures/xsim_tb_flash_controller_rw.png) | ![Log UART khởi động](latex_bao_cao_spi_flash/figures/uart_locked_startup.png) |

| Waveform EEPROM Controller | Kiểm tra các testcase EEPROM |
|---|---|
| ![Waveform EEPROM](latex_bao_cao_spi_flash/figures/xsim_tb_eeprom_controller.png) | ![Kiểm tra EEPROM](latex_bao_cao_spi_flash/figures/xsim_tb_eeprom_controller_checks.png) |

## Video mô phỏng & báo cáo
- **Video mô phỏng sản phẩm:** [ttcs2 - Google Drive](https://drive.google.com/drive/folders/1ehtcc_1f8MOX5LrOf1MwGkvijsPEy5QL)
- **Báo cáo đồ án (PDF):** [`latex_bao_cao_spi_flash/baocao_SPI_Flash_EEPROM__2_.pdf`](latex_bao_cao_spi_flash/baocao_SPI_Flash_EEPROM__2_.pdf)
