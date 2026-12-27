"""Collect executed evidence only; do not infer a TC pass from compilation."""
from datetime import datetime, timedelta, timezone
from pathlib import Path
import hashlib
import json
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
BENCHES = ("tb_spi_master", "tb_uart_tx", "tb_flash_model", "tb_flash_controller", "tb_top", "tb_jtag_scan")
CASES = [
    ("Reset", "tb_spi_master"), ("SPI transmit / tám clocks / 1 MHz", "tb_spi_master"),
    ("SPI receive", "tb_spi_master"), ("3 handover + 8 idle clocks", "tb_flash_controller"),
    ("JEDEC 20BA18", "tb_flash_controller"), ("Status", "tb_flash_controller"),
    ("Read nhiều byte / CS liên tục", "tb_flash_controller"), ("WREN / WEL", "tb_flash_controller"),
    ("Erase sector 64 KiB / giữ neighbor", "tb_flash_controller"), ("Read FF sau erase", "tb_flash_controller"),
    ("Program 0B", "tb_flash_controller"), ("Read-back 0B", "tb_flash_controller"),
    ("Verify nhiều byte", "tb_flash_controller"), ("Program thiếu WEL bị bỏ qua", "tb_flash_model"),
    ("WIP timeout", "tb_flash_controller"), ("Protected / invalid address", "tb_flash_controller"),
    ("Unknown ID", "tb_flash_controller"), ("MISO stuck HIGH", "tb_flash_controller"),
    ("MISO stuck LOW", "tb_flash_controller"), ("Reset giữa giao dịch", "tb_flash_controller"),
    ("Button debounce", "tb_top"), ("Multiple buttons", "tb_top"), ("UART 115200 8N1", "tb_uart_tx"),
    ("Write cần erase bị từ chối", "tb_flash_controller"), ("Persistence qua reset controller", "tb_flash_controller"),
    ("Default lock / không WREN/PP/SE", "tb_top"), ("Page crossing", "tb_flash_controller"),
    ("Sector boundary / full affected range", "tb_flash_controller"), ("Verify failure", "tb_flash_controller"),
    ("Startup ID failure / retry recovery", "tb_flash_controller"),
]


def main():
    folders = sorted((ROOT / "logs/simulation").glob("[0-9]*"))
    complete = [p for p in folders if all((p / b / "run.log").exists() for b in BENCHES)]
    if not complete:
        raise SystemExit("No completed regression evidence")
    latest = complete[-1]
    logs = {b: (latest / b / "run.log").read_text(encoding="utf-8", errors="replace") for b in BENCHES}
    now = datetime.now(timezone(timedelta(hours=7))).isoformat()
    benches = {b: f"REGRESSION PASS {b}" in logs[b] and not re.search(r"FAIL|Fatal:|FATAL", logs[b]) for b in BENCHES}
    rows = []
    for i, (expected, bench) in enumerate(CASES, 1):
        tc = f"TC{i:02}"
        match = re.search(rf"^{tc} PASS (.+)$", logs[bench], re.MULTILINE)
        passed = bool(match) and benches[bench]
        rows.append({"case": tc, "expected": expected, "actual": match.group(1).strip() if match else "No executed PASS marker", "status": "PASS" if passed else "NOT PASS", "bench": bench, "log": (latest / bench / "run.log").relative_to(ROOT).as_posix()})
    build_path = ROOT / "logs/hardware/build_debug_locked_fixed.log"
    if not build_path.exists():
        build_path = ROOT / "logs/build_final.log"
    build_log = build_path.read_text(encoding="utf-8", errors="replace")
    build_ok = bool(re.search(r"^(?:DEBUG )?BUILD PASS ", build_log, re.MULTILINE)) and not re.search(r"^(?:ERROR:|CRITICAL WARNING:)", build_log, re.MULTILINE)
    bit = ROOT / "thuTapCoSo2.runs/impl_1/top.bit"
    manifests = {p.relative_to(ROOT).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
                 for folder in ("rtl", "sim", "constraints", "scripts") for p in (ROOT / folder).glob("*") if p.is_file()}
    tool_match = re.search(r"\*{6} Vivado (v[\d.]+).*?SW Build (\d+)", build_log, re.DOTALL)
    tool_version = f"Vivado/XSim {tool_match[1]} SW Build {tool_match[2]}" if tool_match else "UNKNOWN TOOL VERSION"
    supplementary = {}
    for name, log_name, marker in [
        ("Idempotent setup", "logs/setup_verify.log", "IDEMPOTENT SETUP PASS:"),
        ("Project-mode XSim UART", "logs/project_xsim.log", "REGRESSION PASS tb_uart_tx"),
        ("Unlocked controller synthesis", "logs/mutation_synthesis.log", "UNLOCKED CONTROLLER SYNTHESIS PASS "),
        ("Official pin mapping 23/23", "reports/PIN_AUDIT.txt", "PIN AUDIT PASS: 23/23"),
    ]:
        path = ROOT / log_name
        content = path.read_text(encoding="utf-8", errors="replace") if path.exists() else ""
        supplementary[name] = {"pass": marker in content and not re.search(r"^(?:ERROR:|CRITICAL WARNING:)", content, re.MULTILINE), "log": path.relative_to(ROOT).as_posix()}
    timing_text = (ROOT / "reports/timing_summary.rpt").read_text(errors="replace")
    timing = re.search(r"\n\s+(-?\d+\.\d+)\s+(-?\d+\.\d+)\s+\d+\s+\d+\s+(-?\d+\.\d+)\s+(-?\d+\.\d+)\s+\d+\s+\d+", timing_text)
    timing_results = dict(zip(("wns_ns", "tns_ns", "whs_ns", "ths_ns"), map(float, timing.groups()))) if timing else {}
    utilization = {}
    for line in (ROOT / "reports/utilization.rpt").read_text(errors="replace").splitlines():
        fields = [v.strip() for v in line.split("|")[1:-1]]
        if len(fields) == 10 and fields[0] == "top":
            utilization = {"LUT": int(fields[2]), "FF": int(fields[6]), "RAMB36": int(fields[7]), "RAMB18": int(fields[8]), "DSP": int(fields[9])}
    evidence = {"collected_utc_plus_7": now, "tool": tool_version, "regression": latest.name,
                "benches": benches, "cases": rows, "build_pass": build_ok,
                "build_log": build_path.relative_to(ROOT).as_posix(),
                "supplementary": supplementary, "timing": timing_results, "utilization": utilization,
                "bitstream_sha256": hashlib.sha256(bit.read_bytes()).hexdigest() if bit.exists() else None,
                "source_sha256": manifests, "hardware": "See HARDWARE_VALIDATION.md and hardware_results.json for measured hardware scope"}
    (ROOT / "reports/run_results.json").write_text(json.dumps(evidence, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    lines = ["# Báo cáo kiểm thử thực tế", "", f"Thu thập: {now}. Tool: {evidence['tool']}.", "",
             f"Regression: `logs/simulation/{latest.name}/`; tổng {sum(r['status']=='PASS' for r in rows)}/30 TC PASS, {sum(benches.values())}/{len(BENCHES)} bench PASS.", "",
             "Mỗi hàng dùng timestamp của regression trên, expected là điều kiện kiểm tra, actual là marker sau assertion đã thực thi. Raw log chứa phép so sánh/lỗi và thời gian mô phỏng. Không tính compile/elaborate là PASS.", "",
             "| TC | Expected | Actual | Status | Raw log |", "|---|---|---|---|---|"]
    for r in rows:
        actual = r["actual"].replace("|", "/")
        lines.append(f"| {r['case']} | {r['expected']} | {actual} | {r['status']} | [{r['bench']}](../{r['log']}) |")
    lines += ["", "## Kiểm tra bổ sung", ""]
    for b in BENCHES:
        for line in logs[b].splitlines():
            if line.startswith(("EXTRA PASS", "TOP PASS", "MODEL PASS", "JTAG PASS")):
                lines.append(f"- `{b}`: {line.strip()}")
    lines += ["", "| Kiểm tra automation / synthesis bổ sung | Status | Raw log |", "|---|---|---|"]
    for name, result in supplementary.items():
        lines.append(f"| {name} | {'PASS' if result['pass'] else 'NOT PASS'} | [{result['log']}](../{result['log']}) |")
    lines += ["", "## Phạm vi và lịch sử", "",
              "- Bảng TC này là simulation. Kết quả kit đo riêng tại HARDWARE_VALIDATION.md; không thay thế bằng mô phỏng.",
              "- VCD nằm cạnh run.log; UART giải mã của top ở uart_decoded.log. Không có log hardware giả lập.",
              "- Timing SPI được assert trên chân: số bit/byte, CS setup/hold/deselect, MOSI setup/hold; model chèn MISO delay 7 ns. Bench SPI dùng divider hardware 50 để đo 1 MHz, controller/top dùng divider 4 để tăng tốc simulation.",
              "- Model NOR độc lập không include cấu hình DUT, giữ dữ liệu qua reset controller. Không kiểm chứng mọi chế độ, power loss hoặc endurance của chip thật.",
              "- Reset-abort có chủ đích tắt kiểm tra frame hoàn chỉnh tại model chỉ trong đoạn reset; assertion CS high/SCLK low và khôi phục/dữ liệu vẫn bật. Các giao dịch bình thường đều bật timing checks.",
              "- Các lần thất bại trước được giữ trong logs/simulation và DEBUG_LOG.md; không thay đổi chúng thành PASS.",
              f"- Build cuối: {'PASS' if build_ok else 'NOT PASS'}; số liệu và warning chi tiết trong RESOURCE_REPORT.md.",
              "- Manifest source/bitstream và dữ liệu máy đọc: run_results.json."]
    (ROOT / "reports/TEST_REPORT.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Regression {latest.name}: {sum(benches.values())}/{len(BENCHES)} benches, {sum(r['status']=='PASS' for r in rows)}/30 cases; build={build_ok}")
    if not all(benches.values()) or any(r["status"] != "PASS" for r in rows) or not build_ok or not all(s["pass"] for s in supplementary.values()):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
