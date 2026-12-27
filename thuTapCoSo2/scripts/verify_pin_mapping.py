"""Compare every top-level constrained pin against the saved official XDC."""
from pathlib import Path
from datetime import datetime, timedelta, timezone
import re

root = Path(__file__).resolve().parents[1]
pattern = r"PACKAGE_PIN\s+(\w+)\s+IOSTANDARD\s+LVCMOS33\s*\}\s*\[get_ports\s+(?:\{\s*([^}]+?)\s*\}|([A-Za-z_]\w*))\s*\]"


def pins(path):
    return {(braced or scalar).strip(): pin for pin, braced, scalar in re.findall(pattern, path.read_text())}


reference = pins(root / "docs/references/Arty-A7-35-Master.xdc")
actual_path = root / "constraints/arty_a7_35t.xdc"
actual = pins(actual_path)
aliases = {"RESET_N": "ck_rst", "QSPI_CS_N": "qspi_cs", "UART_TX": "uart_rxd_out", "RGB_R": "led0_r", "RGB_G": "led0_g", "RGB_B": "led0_b"}
rows = []
for port, pin in actual.items():
    name = aliases.get(port, port.replace("SW[", "sw[").replace("BTN[", "btn[").replace("LED[", "led[").replace("QSPI_DQ[", "qspi_dq["))
    expected = reference.get(name)
    rows.append(f"{port}: actual={pin}, reference {name}={expected}, {'PASS' if pin == expected else 'FAIL'}")
    if pin != expected:
        raise SystemExit(f"PIN AUDIT FAIL: {rows[-1]}")
assert len(rows) == 23 and len(set(actual.values())) == 23
assert not re.search(r"PACKAGE_PIN\s+L16\b", actual_path.read_text())
assert len(re.findall(r"^create_clock\b", actual_path.read_text(), re.MULTILINE)) == 1
timestamp = datetime.now(timezone(timedelta(hours=7))).isoformat()
text = f"{timestamp}\nSource: Digilent official Arty-A7-35-Master.xdc (saved snapshot)\n" + "\n".join(rows) + "\nPIN AUDIT PASS: 23/23; no L16 GPIO; one create_clock\n"
(root / "reports/PIN_AUDIT.txt").write_text(text, encoding="utf-8")
print("PIN AUDIT PASS: 23/23; no L16 GPIO; one create_clock")
