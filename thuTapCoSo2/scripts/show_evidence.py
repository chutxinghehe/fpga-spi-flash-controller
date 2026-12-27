"""Show a saved authentic log in a window and capture that window, unedited."""
import argparse
import ctypes
from pathlib import Path
import tkinter as tk
from PIL import ImageGrab

p = argparse.ArgumentParser()
p.add_argument("path", type=Path)
p.add_argument("output", type=Path)
p.add_argument("--title", default="SPI Flash - captured hardware evidence")
p.add_argument("--tail", type=int, default=0)
a = p.parse_args()
root = tk.Tk()
root.title(a.title)
root.geometry("1120x800+80+60")
root.attributes("-topmost", True)
text = tk.Text(root, font=("Consolas", 13), bg="#121924", fg="#d3ebdb", wrap="none", padx=16, pady=12)
text.pack(fill="both", expand=True)
text.insert("end", "RAW EVIDENCE VIEWER - source file preserved\n")
text.insert("end", f"Source: {a.path.as_posix()}\n\n")
content = a.path.read_text(encoding="utf-8", errors="replace")
if a.tail:
    content = "\n".join(content.splitlines()[-a.tail:])
text.insert("end", content)
text.configure(state="disabled")
def capture():
    root.update_idletasks()
    from ctypes import wintypes
    user = ctypes.windll.user32
    user.GetAncestor.restype = wintypes.HWND
    hwnd = user.GetAncestor(root.winfo_id(), 2)
    rect = wintypes.RECT()
    user.GetWindowRect(hwnd, ctypes.byref(rect))
    a.output.parent.mkdir(parents=True, exist_ok=True)
    ImageGrab.grab(bbox=(rect.left, rect.top, rect.right, rect.bottom), all_screens=True).save(a.output)
    print(f"SCREENSHOT SAVED {a.output}")
    root.destroy()
root.after(1800, capture)
root.mainloop()
