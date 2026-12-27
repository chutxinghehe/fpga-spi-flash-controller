# FPGA SPI NOR Flash Controller (Arty A7-35T)

Thiết kế **bộ điều khiển SPI NOR Flash** viết hoàn toàn bằng **Verilog thuần RTL** (không sử dụng CPU, firmware hay IP giao tiếp) trên kit **Digilent Arty A7-35T** (`xc7a35ticsg324-1L`), kèm toàn bộ testbench mô phỏng, script tự động hóa Vivado và báo cáo LaTeX của đồ án Thực tập cơ sở 2.

## Thông số kỹ thuật chính

| Thành phần | Giá trị |
|---|---|
| FPGA | Xilinx Artix-7 `xc7a35ticsg324-1L` (Arty A7-35T) |
| Clock hệ thống | 100 MHz |
| Giao tiếp Flash | SPI x1, Mode 0 (ban đầu 1 MHz), `CCLK` đi qua `STARTUPE2` |
| Giao tiếp debug | UART 115200 8N1 & JTAG (`jtag_console` / `jtag_scan`) |
| Công cụ phát triển | Vivado (script cấu hình mặc định theo Vivado 2025.2) |
| Chế độ mặc định | Khóa ghi/xóa ở mức tham số tổng hợp (`WRITE_ENABLE = 0`) |

> **Lưu ý an toàn:** Bitstream mặc định **khóa ghi/xóa** để tránh ghi đè lên vùng cấu hình FPGA trên Flash. Vùng `0xFD0000–0xFDFFFF` được chọn làm sector thử nghiệm.

## Cấu trúc repository

```text
.
├── latex_bao_cao_spi_flash/        # Mã nguồn LaTeX, hình ảnh, file PDF & ZIP báo cáo đồ án
│   ├── main.tex
│   ├── bia.tex, chuong1.tex ...
│   ├── figures/
│   ├── baocao_SPI_Flash_EEPROM__2_.pdf
│   └── baocao_SPI_Flash_EEPROM__2_.zip
├── thuTapCoSo2/                    # Project Vivado chính
│   ├── rtl/                        # Mã nguồn Verilog RTL
│   ├── sim/                        # Mô hình Flash & các testbench
│   ├── constraints/                # File ràng buộc chân (XDC)
│   ├── scripts/                    # Script Tcl/Python build, regression, UART, backup/restore
│   ├── docs/                       # Tài liệu tham khảo, datasheet & ghi chú dự án
│   └── thuTapCoSo2.xpr             # File project Vivado
├── .gitignore
└── README.md
```

### Các module RTL chính (`thuTapCoSo2/rtl/`)
- `top.v`: Module đỉnh kết nối nút nhấn, switch, LED, RGB LED, UART và bộ điều khiển Flash.
- `flash_controller.v` & `flash_startup.v`: Máy trạng thái điều khiển đọc ID, status/flags, read, erase và program.
- `spi_master.v` & `spi_transaction.v`: Tầng giao tiếp SPI Mode 0 và thực thi transaction.
- `startup_wrapper.v`: Bọc primitive `STARTUPE2` để điều khiển chân `CCLK` của SPI Flash trên Artix-7.
- `uart_tx.v` & `uart_report.v`: Gửi kết quả thao tác và dữ liệu qua UART 115200 8N1.
- `jtag_scan.v` & `jtag_console.v`: Hỗ trợ giao tiếp/kiểm thử qua JTAG.
- `debounce.v`, `reset_sync.v`, `clock_enable.v`, `led_controller.v`: Các khối phụ trợ đồng bộ và hiển thị.

## Hướng dẫn sử dụng nhanh

### 1. Mở project trên Vivado GUI
1. Mở file `thuTapCoSo2/thuTapCoSo2.xpr` bằng Vivado.
2. Trong **Tcl Console**, chạy:
   ```tcl
   source scripts/setup_project.tcl
   ```

### 2. Chạy regression mô phỏng & build bằng dòng lệnh (PowerShell)
Di chuyển vào thư mục `thuTapCoSo2/` và chỉnh lại `$vivadoExe` theo đường dẫn Vivado trên máy bạn:

```powershell
cd thuTapCoSo2
$vivadoExe = 'D:\ChutXinh\vvd\2025.2\Vivado\bin\vivado.bat'

# Chạy toàn bộ testbench mô phỏng
& $vivadoExe -mode batch -source scripts/run_regression.tcl -log logs/regression.log -journal logs/regression.jou

# Tổng hợp & tạo bitstream (mặc định khóa ghi/xóa)
& $vivadoExe -mode batch -source scripts/build.tcl -log logs/build.log -journal logs/build.jou
```

### 3. Điều khiển trên board Arty A7-35T

| Điều khiển | Chức năng |
|---|---|
| `BTN0` | Đọc lại JEDEC ID (mong đợi `20 BA 18`), status và flags |
| `BTN1` | Yêu cầu erase sector thử nghiệm (`FD0000–FDFFFF`) *(bản mặc định sẽ báo `WRITE PROTECTED`)* |
| `BTN2` | Yêu cầu ghi `{4'b0, SW}` vào `FD0000` *(bản mặc định sẽ báo `WRITE PROTECTED`)* |
| `BTN3` | Đọc 1 byte tại địa chỉ `FD0000` |
| `LED[3:0]` | Hiển thị 4 bit thấp của dữ liệu đọc gần nhất |
| `RGB LED` | Blue: Ready · Yellow: Busy · Green: Success · Red: Error |

## Video mô phỏng & tài liệu
- **Video mô phỏng sản phẩm:** [ttcs2 - Google Drive](https://drive.google.com/drive/folders/1ehtcc_1f8MOX5LrOf1MwGkvijsPEy5QL)
- Báo cáo PDF đầy đủ: [`latex_bao_cao_spi_flash/baocao_SPI_Flash_EEPROM__2_.pdf`](latex_bao_cao_spi_flash/baocao_SPI_Flash_EEPROM__2_.pdf)
- Datasheet SPI Flash N25Q128A & file XDC mẫu: [`thuTapCoSo2/docs/references/`](thuTapCoSo2/docs/references/)
