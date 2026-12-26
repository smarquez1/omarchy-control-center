#!/usr/bin/env python3
"""Append quick notes to an Obsidian inbox markdown file."""

from __future__ import annotations

import json
import os
import sys
from datetime import datetime
from pathlib import Path


def expand(path: str) -> Path:
    p = os.path.expanduser(path.strip())
    return Path(p)


def append_line(path: str, text: str) -> dict:
    text = " ".join(text.split()).strip()
    if not text:
        return {"ok": False, "error": "empty"}
    target = expand(path)
    try:
        target.parent.mkdir(parents=True, exist_ok=True)
        existing = target.read_text(encoding="utf-8") if target.exists() else ""
        prefix = ""
        if existing and not existing.endswith("\n"):
            prefix = "\n"
        line = f"- {datetime.now().strftime('%H:%M')} {text}\n"
        with open(target, "a", encoding="utf-8") as f:
            f.write(prefix + line)
        return {"ok": True, "error": "", "line": line.strip()}
    except Exception as exc:
        return {"ok": False, "error": str(exc)[:200]}


def main() -> int:
    args = sys.argv[1:]
    if len(args) >= 3 and args[0] == "append":
        print(json.dumps(append_line(args[1], " ".join(args[2:])), ensure_ascii=False))
    else:
        print(json.dumps({"ok": False, "error": "usage: obsidian_ctl.py append <inbox-path> <text>"}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
