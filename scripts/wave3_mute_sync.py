#!/usr/bin/env python3
"""Keep the Elgato Wave:3 hardware mute and PipeWire source mutes in sync.

The Wave:3 exposes its mute pad as the ALSA 'Mic Capture Switch' control on the
USB audio card. PipeWire/PulseAudio keeps its own per-source mute flags, which
is what Omarchy's system mic mute toggles. This bridge mirrors one onto the
other so pressing the pad mutes the desktop and toggling the desktop mute mutes
the device (including Wave3_Denoised when it is a source on the same mic).
"""

from __future__ import annotations

import ctypes
import json
import os
import re
import signal
import subprocess
import sys
import threading
import time
from pathlib import Path

DATA_DIR = Path.home() / ".local" / "share" / "trikoo-control-center"
STATE_FILE = DATA_DIR / "wave3-mute-sync.json"


def run(cmd: list[str], timeout: float = 1.5) -> str:
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, check=False)
        return res.stdout or ""
    except Exception:
        return ""


def find_wave3_card() -> int | None:
    try:
        lines = Path("/proc/asound/cards").read_text(encoding="utf-8", errors="ignore").splitlines()
    except Exception:
        return None
    for line in lines:
        low = line.lower()
        if "[wave3" in low or "wave:3" in low or "wave 3" in low or ("elgato" in low and "wave" in low):
            m = re.match(r"^\s*(\d+)\s+\[", line)
            if m:
                return int(m.group(1))
    return None


def find_mute_numid(card: int) -> int | None:
    out = run(["amixer", "-c", str(card), "contents"], timeout=1.5)
    cur_numid = None
    cur_name = ""
    candidates = []
    for line in out.splitlines():
        m = re.match(r"numid=(\d+),iface=([^,]+),name='([^']+)'", line.strip())
        if m:
            cur_numid = int(m.group(1)) if m.group(2) == "MIXER" else None
            cur_name = m.group(3)
            continue
        if cur_numid is not None and "type=BOOLEAN" in line and "access=" in line:
            m2 = re.search(r"access=([^,]+)", line)
            if m2 and "w" in m2.group(1):
                low = cur_name.lower()
                if low == "mic capture switch":
                    return cur_numid
                if "capture switch" in low or "mic" in low and "switch" in low:
                    candidates.append(cur_numid)
    return candidates[0] if candidates else None


def read_device_mute(card: int, numid: int) -> bool | None:
    out = run(["amixer", "-c", str(card), "cget", f"numid={numid}"], timeout=1.2)
    m = re.search(r":\s*values=(on|off)", out)
    if not m:
        return None
    return m.group(1) == "off"


def set_device_mute(card: int, numid: int, muted: bool):
    run(["amixer", "-c", str(card), "cset", f"numid={numid}", "--", "off" if muted else "on"], timeout=1.5)


def list_wave3_sources() -> list[dict]:
    out = run(["pactl", "list", "sources"], timeout=2.0)
    sources = []
    name = ""
    desc = ""
    muted = False
    for line in out.splitlines():
        s = line.strip()
        if s.startswith("Name:"):
            name = s.split(":", 1)[1].strip()
            desc = ""
            muted = False
        elif s.startswith("Description:"):
            desc = s.split(":", 1)[1].strip()
        elif s.startswith("Mute:"):
            muted = s.split(":", 1)[1].strip().lower() == "yes"
            low_name = name.lower()
            low_desc = desc.lower()
            if "monitor" in low_name:
                continue
            if "wave3" in low_name or "elgato_wave_3" in low_name or "wave:3" in low_desc or "wave 3" in low_desc or "wave3" in low_desc:
                sources.append({"name": name, "description": desc, "muted": muted})
    return sources


def default_source() -> str:
    return run(["pactl", "get-default-source"], timeout=1.2).strip()


def set_source_mute(name: str, muted: bool):
    run(["pactl", "set-source-mute", name, "1" if muted else "0"], timeout=1.5)


def write_state(state: dict):
    try:
        DATA_DIR.mkdir(parents=True, exist_ok=True)
        tmp = STATE_FILE.with_suffix(".tmp")
        tmp.write_text(json.dumps(state, ensure_ascii=False), encoding="utf-8")
        os.replace(tmp, STATE_FILE)
    except Exception:
        pass
    print(json.dumps(state, ensure_ascii=False), flush=True)


_LIBC = ctypes.CDLL("libc.so.6", use_errno=True)


def _die_with_parent():
    # PR_SET_PDEATHSIG: make the helper exit if this plugin process dies, so
    # restarts/reloads never leave orphaned `pactl subscribe` clients behind.
    _LIBC.prctl(1, signal.SIGTERM)


class PactlEvents(threading.Thread):
    def __init__(self):
        super().__init__(daemon=True)
        self.event = threading.Event()
        self.proc = None

    def run(self):
        while True:
            try:
                self.proc = subprocess.Popen(
                    ["pactl", "subscribe"],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                    text=True,
                    bufsize=1,
                    preexec_fn=_die_with_parent,
                )
                assert self.proc.stdout is not None
                for line in self.proc.stdout:
                    low = line.lower()
                    if " on source " in low or " on server " in low or " on sink " in low:
                        self.event.set()
            except Exception:
                pass
            time.sleep(2.0)


def main() -> int:
    events = PactlEvents()
    events.start()
    last_emit = ""
    card = None
    numid = None
    last_dev = None
    last_sys_primary = None
    last_system_refresh = 0.0
    sources: list[dict] = []
    default = ""
    primary_name = ""

    while True:
        if card is None or numid is None or not Path(f"/proc/asound/card{card}").exists():
            card = find_wave3_card()
            numid = find_mute_numid(card) if card is not None else None
            if card is None or numid is None:
                state = {"available": False, "card": card or -1, "numid": numid or -1, "sources": [], "primary": "", "muted": False}
                raw = json.dumps(state, ensure_ascii=False)
                if raw != last_emit:
                    write_state(state)
                    last_emit = raw
                time.sleep(2.0)
                continue
            last_dev = None
            last_sys_primary = None
            last_emit = ""

        now = time.time()
        if sources == [] or events.event.is_set() or (now - last_system_refresh) > 2.0:
            events.event.clear()
            sources = list_wave3_sources()
            default = default_source()
            last_system_refresh = now
            names = [s["name"] for s in sources]
            if default in names:
                primary_name = default
            elif any("denoised" in n.lower() for n in names):
                primary_name = next(n for n in names if "denoised" in n.lower())
            elif names:
                primary_name = names[0]
            else:
                primary_name = ""

        dev = read_device_mute(card, numid)
        primary = next((s for s in sources if s["name"] == primary_name), None)
        if dev is None or primary is None:
            time.sleep(0.4)
            continue
        sys_primary = bool(primary["muted"])

        # First pass: align both sides with the system's default-source mute.
        if last_dev is None or last_sys_primary is None:
            if dev != sys_primary:
                set_device_mute(card, numid, sys_primary)
                dev = sys_primary
            last_dev = dev
            last_sys_primary = sys_primary

        # Device pad changed -> mirror it to all Wave:3 system sources.
        if dev != last_dev:
            for source in sources:
                if bool(source["muted"]) != dev:
                    set_source_mute(source["name"], dev)
                    source["muted"] = dev
            last_dev = dev
            last_sys_primary = dev
        # System mute changed -> mirror it to the device and sibling sources.
        elif sys_primary != last_sys_primary:
            if dev != sys_primary:
                set_device_mute(card, numid, sys_primary)
                dev = sys_primary
            for source in sources:
                if bool(source["muted"]) != sys_primary:
                    set_source_mute(source["name"], sys_primary)
                    source["muted"] = sys_primary
            last_dev = dev
            last_sys_primary = sys_primary
        else:
            # Keep sibling sources (raw + denoised) coherent with primary.
            for source in sources:
                if source["name"] == primary_name:
                    continue
                if bool(source["muted"]) != sys_primary:
                    set_source_mute(source["name"], sys_primary)
                    source["muted"] = sys_primary

        state = {
            "available": True,
            "card": card,
            "numid": numid,
            "sources": [s["name"] for s in sources],
            "primary": primary_name,
            "muted": bool(dev),
        }
        raw = json.dumps(state, ensure_ascii=False)
        if raw != last_emit:
            write_state(state)
            last_emit = raw
        time.sleep(0.25)


def _bind_to_parent():
    try:
        _LIBC.prctl(1, signal.SIGTERM)
        if os.getppid() == 1:
            sys.exit(0)
    except Exception:
        pass


if __name__ == "__main__":
    _bind_to_parent()
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(0)
