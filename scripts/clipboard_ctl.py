#!/usr/bin/env python3
"""Persistent Wayland clipboard history using wl-paste/wl-copy."""

from __future__ import annotations

import ctypes
import json
import os
import signal
import subprocess
import sys
import time
from pathlib import Path

DATA_DIR = Path.home() / ".local" / "share" / "trikoo-control-center"
HISTORY = DATA_DIR / "clipboard.json"
MAX_ITEMS = 40
MAX_CHARS = 4000


def run(cmd: list[str], timeout: float = 2.0, input_text: str | None = None) -> tuple[int, str]:
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, input=input_text, check=False)
        return res.returncode, res.stdout or ""
    except Exception:
        return 1, ""


def load_history() -> list[str]:
    try:
        data = json.loads(HISTORY.read_text(encoding="utf-8"))
        if isinstance(data, list):
            return [str(x) for x in data if isinstance(x, str) and x.strip()]
    except Exception:
        pass
    return []


def save_history(items: list[str]):
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    tmp = HISTORY.with_suffix(".tmp")
    tmp.write_text(json.dumps(items, ensure_ascii=False), encoding="utf-8")
    try:
        os.chmod(tmp, 0o600)
    except Exception:
        pass
    os.replace(tmp, HISTORY)


def current_clip() -> str:
    code, out = run(["wl-paste", "--no-newline", "--type", "text"])
    if code != 0:
        return ""
    return out


def add_item(text: str) -> bool:
    text = text.strip()
    if not text:
        return False
    if len(text) > MAX_CHARS:
        text = text[:MAX_CHARS] + "…"
    items = load_history()
    if items and items[0] == text:
        return False
    if text in items:
        items.remove(text)
    items.insert(0, text)
    save_history(items[:MAX_ITEMS])
    return True


def watch():
    last = "\x00"
    while True:
        text = current_clip()
        if text and text != last:
            last = text
            if add_item(text):
                print(json.dumps(load_history(), ensure_ascii=False), flush=True)
        time.sleep(0.8)


def main() -> int:
    args = sys.argv[1:]
    if not args or args[0] == "list":
        print(json.dumps(load_history(), ensure_ascii=False))
    elif args[0] == "watch":
        print(json.dumps(load_history(), ensure_ascii=False), flush=True)
        watch()
    elif args[0] == "copy" and len(args) >= 2:
        items = load_history()
        try:
            idx = int(args[1])
        except ValueError:
            idx = -1
        if 0 <= idx < len(items):
            code, out = run(["wl-copy", "--type", "text"], timeout=2.0, input_text=items[idx])
            print(json.dumps({"ok": code == 0, "text": items[idx] if code == 0 else ""}, ensure_ascii=False))
        else:
            print(json.dumps({"ok": False, "error": "not found"}))
    elif args[0] == "clear":
        save_history([])
        print(json.dumps([], ensure_ascii=False))
    else:
        print(json.dumps({"ok": False, "error": "usage: clipboard_ctl.py list|watch|copy <index>|clear"}))
    return 0


def _bind_to_parent():
    try:
        libc = ctypes.CDLL("libc.so.6", use_errno=True)
        libc.prctl(1, signal.SIGTERM)
        if os.getppid() == 1:
            sys.exit(0)
    except Exception:
        pass


if __name__ == "__main__":
    _bind_to_parent()
    sys.exit(main())
