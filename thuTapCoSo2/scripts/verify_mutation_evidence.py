"""Validate read-only hardware evidence before compiling or using mutation RTL."""
import argparse
import hashlib
import json
from pathlib import Path
from datetime import datetime

ROOT = Path(__file__).resolve().parents[1]
HW = ROOT / "logs/hardware"
AUTH = HW / "mutation_authorization.json"

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def require(condition, reason):
    if not condition:
        raise SystemExit("MUTATION BLOCKED: " + reason)

def create():
    jedec = (HW / "jedec.bin").read_bytes()
    sfdp = (HW / "sfdp.bin").read_bytes()
    backup_path = HW / "flash_before_16MiB.bin"
    backup = backup_path.read_bytes()
    require(jedec[:4] == bytes.fromhex("20ba1810"), "JEDEC / extended-ID length differs from Micron profile")
    require((jedec[4] & 7) == 0, "extended ID must confirm uniform byte-addressed architecture")
    require(sfdp[:4] == b"SFDP", "invalid SFDP signature")
    require(sfdp[5] == 1 and sfdp[10] == 1, "unsupported SFDP major version")
    pointer = int.from_bytes(sfdp[12:15], "little")
    require(pointer + 36 <= len(sfdp), "basic parameter table not fully captured")
    table = sfdp[pointer:pointer + 36]
    density = int.from_bytes(table[4:8], "little")
    require(density == 0x07FFFFFF, "density must be 128 Mbit")
    require(((table[2] >> 1) & 3) == 0, "SFDP must specify 3-byte addresses")
    erase_types = [(table[i], table[i + 1]) for i in range(28, 36, 2)]
    require((16, 0xD8) in erase_types, "SFDP does not confirm 64KiB D8 erase")
    require(sfdp[11] >= 11 and (1 << ((sfdp[pointer + 40] >> 4) & 15)) == 256, "SFDP page size must be 256 bytes")
    require(len(backup) == 16777216, "backup is not exactly 16MiB")
    original_sector = backup[0xFD0000:0xFE0000]
    original_marker = b"FLASH RETENTION TEST"
    require(original_sector == original_marker + b"\xff" * (65536 - len(original_marker)), "test sector must match the fully inventoried retention marker; other data requires review")
    inventory = (HW / "inventory.log").read_text(errors="replace")
    locked = (HW / "locked_tests.log").read_text(errors="replace")
    backup_log = (HW / "backup_before.log").read_text(errors="replace")
    require("HARDWARE INVENTORY PASS" in inventory, "inventory did not finish")
    require("HARDWARE LOCKED TESTS PASS" in locked, "locked tests did not finish")
    require("FULL FLASH BACKUP PASS" in backup_log, "backup did not finish its repeat reads")
    sectors = []
    for start in range(0, len(backup), 65536):
        count = 65536 - backup[start:start + 65536].count(255)
        if count:
            sectors.append({"start": f"0x{start:06X}", "non_ff_bytes": count})
    # Only the existing boot image plus the identified retention-test marker
    # are accepted. The complete original sector will be restored byte for byte.
    require(all(int(s["start"], 16) < 0x400000 or s["start"] == "0xFD0000" for s in sectors), "unresolved data outside boot and retention-test sector")
    syncs = []
    for pattern in (bytes.fromhex("aa995566"), bytes.fromhex("5599aa66")):
        offset = 0
        while True:
            found = backup.find(pattern, offset)
            if found < 0:
                break
            syncs.append({"offset": f"0x{found:06X}", "pattern": pattern.hex()})
            offset = found + 4
    require(not sectors or syncs, "nonempty image has no recognized Xilinx sync; layout not resolved")
    paths = [backup_path, HW / "jedec.bin", HW / "sfdp.bin", HW / "nvcr.bin", HW / "vcr.bin", HW / "evcr.bin", HW / "lock_testsector.bin", HW / "inventory.log", HW / "locked_tests.log", HW / "backup_before.log", ROOT / "rtl/flash_config.vh", ROOT / "rtl/flash_controller.v"]
    evidence = {
        "created": datetime.now().astimezone().isoformat(),
        "authorized": True, "safe_begin": "0xFD0000", "safe_end_exclusive": "0xFE0000",
        "target_jtag": "210319A277E0A", "jedec": jedec.hex(),
        "profile": "Micron N25Q128A-compatible 3V uniform byte-addressed; SFDP confirms 16MiB / 24-bit / D8 64KiB",
        "page_size": 256, "page_size_source": "SFDP 1.5 BFPT DWORD11 bits 7:4 = 8, corroborated by Micron N25Q128A Rev.T",
        "ordering_code": "Package / temperature ordering suffix not readable remotely; not claimed identified",
        "nonempty_sectors": sectors, "xilinx_sync_candidates": syncs,
        "layout_basis": "Entire 16MiB captured. Existing boot image below protected 4MiB and precisely identified 20-byte FLASH RETENTION TEST marker at FD0000; no other high-region data. Test sector is backed up, tested temporarily, erased and programmed back to exact original bytes. Not based on FF reads alone.",
        "original_test_marker": original_marker.decode(),
        "restoration": "Final bounded D8 erase, original sector reprogramming, whole-sector compare and full 16MiB comparison required",
        "hashes": {str(p.relative_to(ROOT)).replace('\\', '/'): sha(p) for p in paths},
    }
    AUTH.write_text(json.dumps(evidence, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print("MUTATION EVIDENCE CREATED " + str(AUTH))

def check():
    require(AUTH.exists(), "authorization evidence absent")
    data = json.loads(AUTH.read_text(encoding="utf-8"))
    require(data.get("authorized") is True, "authorization false")
    require((data.get("safe_begin"), data.get("safe_end_exclusive")) == ("0xFD0000", "0xFE0000"), "unsafe mutation range")
    for path, expected in data["hashes"].items():
        source = ROOT / path
        require(source.is_file() and sha(source) == expected, "changed or missing evidence " + path)
    print("MUTATION EVIDENCE PASS: identity, SFDP geometry, complete layout, full backup and repeat reads verified; only FD0000-FDFFFF")

if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--create", action="store_true")
    p.add_argument("--check", action="store_true")
    args = p.parse_args()
    if args.create:
        create()
    check()
