# Đối chiếu phần cứng và cấu hình Flash

Ngày đối chiếu: 26/12/2026. Đây là nghiên cứu tài liệu; chưa phải xác nhận linh kiện trên kit của project mới.

## Nguồn gốc và phạm vi

| Nguồn | Nội dung dùng |
|---|---|
| [Digilent Master XDC](https://raw.githubusercontent.com/Digilent/digilent-xdc/master/Arty-A7-35-Master.xdc) | Các pin clock, switch, button, LED, RGB, UART, reset ChipKit và QSPI |
| [AMD UG470 v1.17](https://docs.amd.com/api/khub/documents/FOs3lXmlcWxBhTIFxVKyGA/content) | STARTUPE2, EOS, USRCCLKTS, ba chu kỳ chuyển CCLK, trang 87–89 |
| [Micron N25Q128A, Rev. T 02/18](https://media.digikey.com/pdf/Data%20Sheets/Micron%20Technology%20Inc%20PDFs/N25Q128A.pdf) | Tài liệu do Micron phát hành, bản lưu ở nhà phân phối DigiKey; bản sao tại `references/N25Q128A_RevT.pdf` |
| [Bản datasheet Micron tại Mouser](https://www.mouser.com/catalog/specsheets/Micron_03-06-2025_n25q_128mb_3v_65nm-1283709.pdf) | Đối chiếu cùng tên tài liệu và revision |

URL CDN cũ của Micron không truy cập được bằng công cụ web trong phiên này; không coi lỗi tải đó là xác nhận part. Bản PDF lưu cục bộ mang tên Micron, mã tài liệu 09005aef845665fe và revision T. Các trang 17, 27–30, 60–61, 70–72 đã được trích để kiểm tra. Trang 13–14 và 37 cần tham khảo khi xác nhận tổ chức nhớ/extended ID trên kit.

## Profile sử dụng

| Hạng mục | Datasheet | Lựa chọn RTL |
|---|---|---|
| SPI | Mode 0 hoặc 3, p17 | Mode 0, MSB first, x1 |
| Địa chỉ | 3 byte | 24 bit; giới hạn dung lượng dùng 25 bit |
| Page / sector | 256 B / 64 KiB | Chặn page crossing; D8h chỉ cho profile này |
| Opcodes | p29–30 | 9F ID; 05 status; 70 flags; 06 WREN; 03 read; 02 program; D8 erase |
| Power-up | tVTR/tVTW tối đa 150 µs, p61 | Chờ 10 ms sau EOS |
| Program | tPP tối đa 5 ms, p71 | Timeout 20 ms, gồm overhead truyền lệnh |
| Sector erase | tSE tối đa 3 s, p71 | Timeout 5 s |
| Deselect | Read ≥20 ns; non-read ≥50 ns, p70 | Mặc định khoảng CS high vượt 500 ns |
| Input/output | setup 2 ns, hold 3 ns, output valid ≤7 ns ở 30 pF, p70 | Bán kỳ 500 ns; MISO đồng bộ hai FF |

Các timing hardware giữ nguyên trong `flash_config.vh`. Testbench giảm delay/timeout bằng parameter; không sửa các hằng hardware để chạy nhanh.

## STARTUPE2 và pin

`USRCCLKTS=0` cho phép phát CCLK sau cấu hình. Chờ EOS qua hai FF, chờ nguồn, giữ CS high và phát 11 chu kỳ nội bộ: ba chu kỳ handover và tám chu kỳ idle đi ra chân CCLK ở lần cấu hình đầu. Reset controller không reset primitive cấu hình; sau reset mềm, toàn bộ 11 chu kỳ có thể xuất hiện bên ngoài, vẫn có CS high và không tạo opcode. Model wrapper giữ trạng thái handover qua reset để phản ánh điều này.

DQ0 do FPGA lái; DQ1 chỉ nhận; DQ2/DQ3 giữ high. Các package pin được ghi tường minh trong XDC, khớp mapping người dùng và Master XDC. Không có port SCLK GPIO hoặc PACKAGE_PIN L16. D10 là chiều truyền từ FPGA tới cầu USB UART; A9 không khai báo do không sử dụng RX.

Đã so sánh tự động đủ 23/23 pin đang dùng với snapshot Master XDC chính thức tại `references/Arty-A7-35-Master.xdc`: tất cả khớp, không trùng package pin và chỉ một create_clock. Kết quả tại `reports/PIN_AUDIT.txt`; có thể chạy lại bằng `python scripts/verify_pin_mapping.py`.

## Điều chưa thể xác nhận

JEDEC `20BA18` chỉ chọn một profile tương thích; không xác định đủ ordering code, package, HOLD#/RESET#, cấu hình XIP, lock bits và layout thực. Quan sát cũ ID/SR/read 64 byte chỉ là tham chiếu do người dùng cung cấp. Cần kiểm tra marking, board revision, extended ID/SFDP bằng quy trình read-only và đối chiếu đúng datasheet trước khi sửa khóa tổng hợp. RTL hiện tại không triển khai SFDP hay ghi thanh ghi cấu hình; nếu bus đang QPI/XIP bất thường, nhận diện lỗi và giữ khóa, không thử reset/rescue hoặc sửa NVCR tự động.

Không dùng thao tác đọc thấy FF làm bằng chứng sector trống hoặc an toàn. Không có opcode chip/bulk erase. FSR sticky errors/suspend làm thao tác bị từ chối; thiết kế không tự xóa cờ lỗi, không che dấu lỗi bảo vệ của chip.
