"""PC UART viewer only; receives and saves bytes, never sends Flash commands."""
from datetime import datetime
from pathlib import Path
import queue
import threading
import tkinter as tk
from tkinter import ttk, messagebox
import serial
from serial.tools import list_ports

ROOT = Path(__file__).resolve().parents[1]
root = tk.Tk()
root.title("Arty A7 - UART thuc te - 115200 8N1")
root.geometry("1080x780+100+60")
bar = ttk.Frame(root, padding=10)
bar.pack(fill="x")
ttk.Label(bar, text="Cong COM:").pack(side="left")
ports = [p.device for p in list_ports.comports()]
port = ttk.Combobox(bar, values=ports, width=12, state="readonly")
port.set("COM9" if "COM9" in ports else (ports[0] if ports else ""))
port.pack(side="left", padx=8)
ttk.Label(bar, text="115200 baud | 8 data | No parity | 1 stop | No flow control").pack(side="left", padx=10)
output = tk.Text(root, bg="#121924", fg="#d9f2dd", font=("Consolas", 13), wrap="none")
output.pack(fill="both", expand=True, padx=10)
status = tk.StringVar(value="Chon COM, bam Ket noi; sau do nap bitstream hoac bam RESET tren kit.")
ttk.Label(root, textvariable=status, padding=10).pack(fill="x")
events = queue.Queue()
uart = None
log = None
stop = threading.Event()

def reader():
    try:
        while not stop.is_set():
            data = uart.read(4096)
            if data:
                events.put(data)
    except Exception as exc:
        events.put(f"\nUART ERROR: {exc}\n".encode())

def connect():
    global uart, log
    if uart is not None:
        return
    try:
        uart = serial.Serial()
        uart.port = port.get()
        uart.baudrate = 115200
        uart.timeout = 0.2
        uart.dtr = False
        uart.rts = False
        uart.open()
        folder = ROOT / "logs/hardware"
        folder.mkdir(parents=True, exist_ok=True)
        path = folder / datetime.now().strftime("uart_manual_%Y%m%d_%H%M%S.log")
        log = path.open("wb")
        header = f"REAL UART CAPTURE {datetime.now().astimezone().isoformat()} {uart.port} 115200 8N1\n"
        log.write(header.encode()); log.flush()
        output.insert("end", header)
        status.set(f"DA KET NOI {uart.port} - Tu dong luu: {path.name}")
        button.configure(state="disabled")
        threading.Thread(target=reader, daemon=True).start()
    except Exception as exc:
        if uart:
            uart.close()
        uart = None
        messagebox.showerror("Khong mo duoc COM", str(exc))

def pump():
    while not events.empty():
        data = events.get()
        if log:
            log.write(data); log.flush()
        output.insert("end", data.decode("ascii", errors="replace"))
        output.see("end")
    root.after(50, pump)

def close():
    stop.set()
    if uart:
        uart.cancel_read()
        uart.close()
    if log:
        log.close()
    root.destroy()

button = ttk.Button(bar, text="Ket noi", command=connect)
button.pack(side="right")
ttk.Button(bar, text="Xoa man hinh", command=lambda: output.delete("1.0", "end")).pack(side="right", padx=8)
root.protocol("WM_DELETE_WINDOW", close)
root.after(50, pump)
root.mainloop()
