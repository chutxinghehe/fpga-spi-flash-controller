# Hướng dẫn thực hành — Vivado 2025.2

## 1. Chuẩn bị và mở đúng project

Thư mục làm việc là `thuTapCoSo2`, chứa `thuTapCoSo2.xpr`, `rtl`, `sim`, `constraints`, `scripts`. Không chọn Create Project, không tạo thêm thư mục project bên trong.

Trong Vivado chọn **File → Project → Open**, mở `.xpr` có sẵn. Tại **Window → Tcl Console**, chạy:

```tcl
cd D:/ChutXinh/vvd/thuc_tap_co_so_2_cuoi_ky/thuTapCoSo2
source scripts/setup_project.tcl
get_property PART [current_project]
```

Part phải là `xc7a35ticsg324-1L`. Script báo lỗi nếu part khác để tránh build nhầm board. Có thể chạy setup nhiều lần; script chỉ thêm file chưa có trong fileset.

Trong **Sources → Hierarchy**, chọn **Design Sources**: `top` phải ở gốc. Mở `flash`, `transaction`, `spi`; đồng thời kiểm tra `startup_io` chứa STARTUPE2 khi tổng hợp. **Constraints** phải có `arty_a7_35t.xdc`. **Simulation Sources** có `tb_top` và các testbench khác. Có đúng một `create_clock` 10 ns trong XDC.

## 2. Regression tự động

Mở PowerShell ở thư mục chứa `.xpr`. Không đặt `-log`, `-journal` sau `-tclargs`, vì mọi từ sau `-tclargs` trở thành tham số script.

```powershell
$vivadoExe = 'D:\ChutXinh\vvd\2025.2\Vivado\bin\vivado.bat'
& $vivadoExe -mode batch -source scripts/run_regression.tcl -log logs/regression.log -journal logs/regression.jou
```

Năm bench lần lượt chạy: SPI, UART, model, controller và top. Mỗi lần tạo `logs/simulation/YYYYMMDD_HHMMSS/`; đọc `summary.tsv`. `PASS` đòi hỏi exit code phù hợp, không có dấu hiệu FAIL/FATAL và có `REGRESSION PASS <tên bench>`. Các dòng `TCxx PASS` là kết quả assertion đã chạy. Nếu thiếu marker hoặc chỉ compile được thì chưa được coi PASS.

Chạy riêng một hoặc nhiều bench với cùng cơ chế lưu log:

```powershell
& $vivadoExe -mode batch -source scripts/run_regression.tcl -log logs/single.log -journal logs/single.jou -tclargs tb_flash_controller tb_top
```

Test controller đọc lại đủ 65536 byte sau erase; chạy lâu hơn các bench còn lại. Không ngắt chỉ vì log tạm dừng ở TC07. Mỗi bench có watchdog timeout mô phỏng và `$fatal` khi sai.

## 3. Chạy bằng GUI và xem waveform

Trong Tcl Console của project:

```tcl
set argv {tb_spi_master}
source scripts/run_simulation.tcl
```

Thay bằng `tb_uart_tx`, `tb_flash_model`, `tb_flash_controller` hoặc `tb_top`. Script launch behavioral simulation và chạy `all`, rồi đóng sim. Để thao tác waveform trực tiếp bằng GUI, thay vì script chọn **Sources → Simulation Sources → chuột phải testbench → Set as Top**, rồi **Flow Navigator → Simulation → Run Simulation → Run Behavioral Simulation**.

Trong **Scopes**, chọn DUT; tại **Objects**, chọn tín hiệu, chuột phải **Add to Wave Window**. Bấm **Run All** hoặc dùng:

```tcl
add_wave /tb_flash_controller/dut/*
run all
```

Chọn **Zoom Fit** sau khi sim kết thúc. Kiểm tra `cs_n`, `sclk`, `mosi`, `miso`, `busy`, `done`, `ready`, `error`, `read_valid`, `read_index`. CS phải low liên tục giữa các byte của cùng lệnh. SCLK idle low, lấy mẫu cạnh lên, thay dữ liệu cạnh xuống. Ở reset cấu hình đầu: CS high, ba chu kỳ handover bị wrapper giữ lại, sau đó tám idle clocks bên ngoài, rồi ID.

Regression cũng tạo `.vcd` ngay trong thư mục bench. Có thể xem bằng trình đọc VCD. Trong GUI XSim có thể lưu WDB bằng **File → Simulation Waveform → Save Configuration As** cho bố trí và lệnh `log_wave -r /tb_top/*` trước khi chạy để ghi giá trị. Không đưa toàn bộ mảng Flash model vào wave vì file lớn. Waveform có sẵn trong regression là VCD; WDB chỉ có các tín hiệu đã được yêu cầu log.

## 4. Đọc lỗi và sửa đúng chỗ

Nếu FAIL, mở `run.log` và `xsim.log`, tìm dòng FAIL đầu tiên. Nếu là compile/elaborate, đọc `xvlog.log`/`xelab.log`. Không sửa expected value để khớp lỗi RTL. Sửa nguyên nhân, chạy lại bench lỗi rồi toàn bộ regression. Thêm mục vào `reports/DEBUG_LOG.md`, không xóa log cũ.

## 5. Synthesis, implementation và bitstream

Batch:

```powershell
& $vivadoExe -mode batch -source scripts/build.tcl -log logs/build.log -journal logs/build.jou
```

Script kiểm tra syntax, buộc `SIMULATION=0 WRITE_ENABLE=0`, chạy synth và impl đến write_bitstream, xuất reports, chặn kết quả có slack âm. Log trước khi reset run được sao lưu vào `logs/synthesis` và `logs/implementation`.

GUI: **Flow Navigator → Synthesis → Run Synthesis**, sau đó **Open Synthesized Design** và **Reports → Report Utilization**. Tiếp theo **Implementation → Run Implementation → Open Implemented Design**. Trong **Reports → Timing → Report Timing Summary**, kiểm tra WNS/TNS và WHS/THS; mở đường xấu nhất nếu âm. Chạy **Reports → Report DRC**. Cuối cùng chọn **Program and Debug → Generate Bitstream**. Không hạ NSTD/UCIO hoặc thêm false path để vượt lỗi.

Bitstream dự kiến nằm tại `thuTapCoSo2.runs/impl_1/top.bit`. Báo cáo tại `reports/timing_summary.rpt`, `utilization.rpt`, `drc.rpt`, `clock_interaction.rpt`, `methodology.rpt`, `cdc.rpt`, `check_timing.rpt`. Cần phân biệt timing nội bộ 100 MHz với đường bất đồng bộ và timing ngoài chip; xem RESOURCE_REPORT trước khi gọi đó là signoff phần cứng.

## 6. Khi có kit: nạp SRAM qua JTAG

Phần này **PENDING HARDWARE**, chưa được thực hiện trong Phase 1. Nối USB JTAG/UART và cấp nguồn theo hướng dẫn board. Chọn **Open Hardware Manager → Open Target → Auto Connect**. Kiểm tra đúng xc7a35t, chuột phải thiết bị **Program Device**, chọn `top.bit`, bấm **Program**.

Có thể chạy thủ công `source scripts/program_fpga.tcl` khi đã sẵn sàng. Script chỉ program SRAM FPGA, không tạo/configure Flash memory device. Không chọn **Add Configuration Memory Device** hoặc **Program Configuration Memory Device** trong demo này.

## 7. UART và cách demo

Trong Windows **Device Manager → Ports (COM & LPT)** xác định COM tương ứng USB UART. Mở PuTTY/Tera Term, chọn Serial, COM đúng, 115200, 8 data, no parity, 1 stop, no flow control. Mở terminal trước rồi nhấn reset C2 để thấy banner.

Ghi log bằng Python (cần `pyserial`; timestamp được ghi cố định theo UTC+7):

```powershell
python -m pip install pyserial
python scripts/capture_uart.py COM5
```

Logger chỉ đọc byte, không gửi lệnh ra board. Nhấn Ctrl+C để đóng log. File thực mới được ghi vào `logs/hardware/` và có timestamp/cổng/baud. Không copy log simulation sang đây để coi là hardware evidence.

Demo an toàn mặc định: reset → quan sát ID/status/READY → BTN0 đọc lại ID → BTN3 đọc byte FD0000 → LED hiển thị nibble → SW=1011, BTN2 báo WRITE PROTECTED → BTN1 cũng bị khóa. Giữ nút ít nhất 20 ms rồi nhả. Hai nút gần nhau trong cửa sổ xử lý tạo MULTIPLE BUTTONS. Đợi UART báo xong rồi thao tác tiếp.

## 8. Xác minh trước khi mở khóa ghi/xóa

Hoàn thành từng mục trong `reports/HARDWARE_VALIDATION.md`: revision board, marking/ordering code, extended ID và geometry đúng datasheet, memory map thực, boot image, dữ liệu đang dùng và bản backup khi cần. FD0000 không tự động an toàn chỉ vì đọc thấy FF. Ghi bằng chứng, địa chỉ và toàn bộ sector bị ảnh hưởng.

Sau khi tất cả điều kiện được xác nhận, người phụ trách mới sửa cấu hình build có kiểm soát để tổng hợp `WRITE_ENABLE=1`, chạy lại regression, synthesis, implementation và timing, rồi nạp bitstream được duyệt. `build.tcl` hiện buộc khóa và không cung cấp lệnh unlock runtime. Việc sửa riêng parameter default của top mà không sửa generic trong build sẽ không mở khóa. Phải kiểm tra cả hai vị trí; không mở khóa trong Phase 1.

Trong simulation, chỉ bench controller đặt `.WRITE_ENABLE(1)`. Chạy bench để demo chuỗi erase → read FF → program 0B → poll → flags → readback, chưa cần sửa bitstream an toàn.

## 9. Troubleshooting

| Hiện tượng | Kiểm tra |
|---|---|
| Không thấy source/top | Chạy setup, xem fileset, update compile order, không tạo project mới |
| ID FF/00 | CCLK STARTUPE2, EOS, CS, hướng DQ1, nguồn, chế độ chip; vẫn khóa mutation |
| ID lần đầu sai | Xem 3+8 idle clocks, power-up delay, thử BTN0 sau khi UART xong |
| UART rác | 115200 8N1, đúng COM, clock board 100 MHz, không flow control |
| Nút không phản hồi | Nhả nút, đợi báo cáo UART; yêu cầu khi busy bị bỏ qua |
| WRITE PROTECTED | Đúng hành vi mặc định; không bỏ khóa khi chưa xác minh Flash/layout |
| ERASE REQUIRED | Dữ liệu cần bit 0→1; controller không tự erase |
| FLAGS ERROR | Kiểm tra FSR và bảo vệ chip; không tự clear để che lỗi |
| Bitstream bị DRC chặn | Sửa XDC/IOSTANDARD/package pin, không hạ mức kiểm tra |
| Timing âm | Đọc critical path và sửa RTL/constraints đúng ý nghĩa; không tạo false path để giấu lỗi |

Khi demo đạt trên kit, lưu log UART thật, version bitstream/hash và ảnh trạng thái; cập nhật báo cáo, không thay các quan sát cũ thành kết quả của thiết kế mới.

## 10. Chạy demo một click và restore

Đã thêm launcher ở thư mục gốc project:

- `RUN_DEMO.bat`: kiểm tra Vivado, probe phần cứng, nạp bitstream demo writable đã build sẵn, tìm COM và mở logger UART.
- `RESTORE_FLASH.bat`: kiểm tra backup 16 MiB, nạp bitstream debug writable và khôi phục sector FD0000-FDFFFF từ backup gốc.

Điểm an toàn quan trọng:

- RUN_DEMO không tự erase/program lúc khởi động.
- Nếu thiếu bitstream/evidence hợp lệ, launcher báo `BLOCKED` và dừng.
- Restore chỉ thao tác trong sector test, có verify byte-for-byte sau khi ghi lại.
