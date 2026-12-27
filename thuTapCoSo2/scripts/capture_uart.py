"""PC-side UART logging only. Install pyserial; no Flash commands are transmitted."""
import argparse
from datetime import datetime, timedelta, timezone
from pathlib import Path
import time


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("port", help="e.g. COM5")
    parser.add_argument("--baud", type=int, default=115200)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--seconds", type=float, default=0, help="0: capture until Ctrl+C")
    args = parser.parse_args()
    import serial
    now = datetime.now(timezone(timedelta(hours=7), "Asia/Ho_Chi_Minh"))
    path = args.output or Path(__file__).resolve().parents[1] / "logs" / "hardware" / (now.strftime("uart_%Y%m%d_%H%M%S") + ".log")
    path.parent.mkdir(parents=True, exist_ok=True)
    with serial.Serial(args.port, args.baud, timeout=1) as uart, path.open("a", encoding="utf-8", newline="") as log:
        log.write(f"CAPTURE {now.isoformat()} port={args.port} baud={args.baud} 8N1 pyserial={serial.VERSION}\n")
        log.flush()
        print(f"UART OPEN {args.port} -> {path}", flush=True)
        deadline = time.monotonic() + args.seconds if args.seconds > 0 else None
        try:
            while deadline is None or time.monotonic() < deadline:
                data = uart.read(4096)
                if data:
                    text = data.decode("ascii", errors="replace")
                    print(text, end="", flush=True)
                    log.write(text)
                    log.flush()
        except KeyboardInterrupt:
            log.write("\nCAPTURE STOPPED\n")
        else:
            log.write("\nCAPTURE TIME LIMIT REACHED\n")


if __name__ == "__main__":
    main()
