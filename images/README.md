# Hình ảnh dự án

## 1. Thực nghiệm trên board Arty A7-35T (SPI NOR Flash)

| Khởi tạo & đọc JEDEC ID | Ghi dữ liệu (`WRITE`) | Đọc lại & xóa sector (`READ` / `ERASE`) |
|---|---|---|
| ![Khởi tạo trên phần cứng](../latex_bao_cao_spi_flash/figures/hw_unlocked_init.jpg) | ![Ghi dữ liệu trên phần cứng](../latex_bao_cao_spi_flash/figures/hw_unlocked_write.jpg) | ![Đọc và xóa trên phần cứng](../latex_bao_cao_spi_flash/figures/hw_unlocked_read_erase.jpg) |

## 2. Tổng hợp & triển khai trên Vivado

![Sơ đồ RTL](../latex_bao_cao_spi_flash/figures/vivado_rtl_schematic.png)

| Tài nguyên sử dụng (Utilization) | Phân tích định thời (Timing) |
|---|---|
| ![Utilization](../latex_bao_cao_spi_flash/figures/vivado_utilization.png) | ![Timing](../latex_bao_cao_spi_flash/figures/vivado_timing.png) |

## 3. Kết quả mô phỏng SPI NOR Flash & EEPROM (Vivado XSim)

| Mô phỏng đọc/ghi SPI Flash | Log khởi động qua UART |
|---|---|
| ![Mô phỏng Flash Controller](../latex_bao_cao_spi_flash/figures/xsim_tb_flash_controller_rw.png) | ![Log UART khởi động](../latex_bao_cao_spi_flash/figures/uart_locked_startup.png) |

| Waveform EEPROM Controller | Kiểm tra các testcase EEPROM |
|---|---|
| ![Waveform EEPROM](../latex_bao_cao_spi_flash/figures/xsim_tb_eeprom_controller.png) | ![Kiểm tra EEPROM](../latex_bao_cao_spi_flash/figures/xsim_tb_eeprom_controller_checks.png) |
