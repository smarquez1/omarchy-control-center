#!/usr/bin/env python3
"""List and start/stop Docker containers."""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys


def run(cmd: list[str], timeout: float = 10.0) -> tuple[int, str, str]:
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, check=False)
        return res.returncode, res.stdout or "", res.stderr or ""
    except FileNotFoundError:
        return 127, "", "not found"
    except subprocess.TimeoutExpired:
        return 124, "", "timeout"
    except Exception as exc:
        return 1, "", str(exc)


def list_containers() -> dict:
    code, out, err = run(["docker", "ps", "-a", "--format", "{{.Names}}|{{.State}}|{{.Status}}|{{.Image}}"], timeout=8.0)
    if code != 0:
        return {"ok": False, "error": (err or "docker unavailable").strip()[:160], "containers": []}
    rows = []
    for line in out.splitlines():
        parts = line.strip().split("|", 3)
        if len(parts) < 3:
            continue
        name, state, status = parts[0], parts[1], parts[2]
        image = parts[3] if len(parts) > 3 else ""
        rows.append({"name": name, "state": state, "status": status, "image": image})
    rows.sort(key=lambda c: (0 if c["state"] == "running" else 1, c["name"].lower()))
    return {"ok": True, "error": "", "containers": rows}


def action(kind: str, name: str) -> dict:
    if kind not in ("start", "stop", "restart"):
        return {"ok": False, "error": "unsupported action"}
    if not re.fullmatch(r"[A-Za-z0-9_.-]{1,80}", name or ""):
        return {"ok": False, "error": "invalid container name"}
    code, out, err = run(["docker", kind, name], timeout=20.0)
    if code != 0:
        return {"ok": False, "error": (err or out or "docker error").strip()[:160]}
    return {"ok": True, "error": ""}


def main() -> int:
    args = sys.argv[1:]
    if not args or args[0] == "list":
        print(json.dumps(list_containers(), ensure_ascii=False))
    elif args[0] in ("start", "stop", "restart") and len(args) >= 2:
        print(json.dumps(action(args[0], args[1]), ensure_ascii=False))
    else:
        print(json.dumps({"ok": False, "error": "usage: docker_ctl.py list | <start|stop|restart> <name>"}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
