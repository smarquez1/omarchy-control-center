#!/usr/bin/env python3
"""Tailscale status, up/down and Taildrop file sending."""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys


def run(cmd: list[str], timeout: float = 15.0, input_text: str | None = None) -> tuple[int, str, str]:
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, check=False, input=input_text)
        return res.returncode, res.stdout or "", res.stderr or ""
    except FileNotFoundError:
        return 127, "", "not found"
    except subprocess.TimeoutExpired:
        return 124, "", "timeout"
    except Exception as exc:
        return 1, "", str(exc)


def status() -> dict:
    code, out, err = run(["tailscale", "status", "--json"], timeout=6.0)
    if code != 0:
        return {"ok": False, "error": (err or "tailscale unavailable").strip()[:160], "peers": []}
    try:
        data = json.loads(out or "{}")
    except Exception:
        return {"ok": False, "error": "bad-json", "peers": []}
    self_info = data.get("Self") or {}
    peers = []
    for _, p in (data.get("Peer") or {}).items():
        if not isinstance(p, dict):
            continue
        peers.append({
            "hostname": str(p.get("HostName") or ""),
            "dnsName": str(p.get("DNSName") or "").rstrip("."),
            "ips": p.get("TailscaleIPs") or [],
            "online": bool(p.get("Online")),
            "os": str(p.get("OS") or ""),
        })
    peers.sort(key=lambda p: (0 if p["online"] else 1, p["hostname"].lower()))
    return {
        "ok": True,
        "error": "",
        "state": str(data.get("BackendState") or "Unknown"),
        "running": str(data.get("BackendState") or "") == "Running",
        "hostname": str(self_info.get("HostName") or ""),
        "ips": self_info.get("TailscaleIPs") or [],
        "peers": peers,
    }


def set_running(up: bool) -> dict:
    code, out, err = run(["tailscale", "up" if up else "down"], timeout=20.0)
    if code != 0:
        return {"ok": False, "error": (err or out or "tailscale error").strip()[:200]}
    return {"ok": True, "error": ""}


def send(peer: str, files: list[str]) -> dict:
    if not re.fullmatch(r"[A-Za-z0-9_.-]{1,80}", peer or ""):
        return {"ok": False, "error": "invalid peer"}
    picked: list[str] = []
    if files:
        picked = files
    else:
        zenity = shutil.which("zenity")
        if not zenity:
            return {"ok": False, "error": "missing zenity"}
        code, out, err = run(
            [zenity, "--file-selection", "--multiple", "--separator=|", "--title=Elegir archivo para Taildrop"],
            timeout=120.0,
        )
        if code != 0:
            return {"ok": False, "error": "cancelled"}
        picked = [p for p in out.strip().split("|") if p]
    if not picked:
        return {"ok": False, "error": "no-files"}
    code, out, err = run(["tailscale", "file", "cp", *picked, peer + ":"], timeout=120.0)
    if code != 0:
        return {"ok": False, "error": (err or out or "taildrop error").strip()[:200]}
    return {"ok": True, "error": "", "sent": len(picked)}


def main() -> int:
    args = sys.argv[1:]
    if not args or args[0] == "status":
        print(json.dumps(status(), ensure_ascii=False))
    elif args[0] == "up":
        print(json.dumps(set_running(True), ensure_ascii=False))
    elif args[0] == "down":
        print(json.dumps(set_running(False), ensure_ascii=False))
    elif args[0] == "send" and len(args) >= 2:
        print(json.dumps(send(args[1], args[2:]), ensure_ascii=False))
    else:
        print(json.dumps({"ok": False, "error": "usage: tailscale_ctl.py status|up|down|send <peer> [files...]"}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
