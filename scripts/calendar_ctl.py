#!/usr/bin/env python3
"""Read upcoming Google Calendar events through the gog CLI."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from datetime import datetime, timedelta, timezone

HOME_BIN = os.path.join(os.path.expanduser("~"), ".local", "bin")
PATH = os.environ.get("PATH", "")
if HOME_BIN not in PATH.split(":"):
    os.environ["PATH"] = HOME_BIN + ":" + PATH


def run(cmd: list[str], timeout: float = 15.0) -> tuple[int, str, str]:
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, check=False)
        return res.returncode, res.stdout or "", res.stderr or ""
    except FileNotFoundError:
        return 127, "", "not found"
    except subprocess.TimeoutExpired:
        return 124, "", "timeout"
    except Exception as exc:
        return 1, "", str(exc)


def collect_events(node, out: list[dict]):
    if isinstance(node, list):
        for item in node:
            collect_events(item, out)
    elif isinstance(node, dict):
        if ("start" in node) and (("summary" in node) or ("title" in node) or ("id" in node)):
            out.append(node)
            return
        for key, value in node.items():
            if key in ("nextPageToken", "etag", "kind", "updated", "timeZone"):
                continue
            collect_events(value, out)


def field_time(value):
    if isinstance(value, dict):
        return value.get("dateTime") or value.get("date") or ""
    if isinstance(value, str):
        return value
    return ""


def parse_time(value: str, all_day: bool):
    s = str(value or "").strip()
    if not s:
        return None
    try:
        if all_day or len(s) == 10:
            dt = datetime.fromisoformat(s[:10])
            return dt.replace(tzinfo=datetime.now().astimezone().tzinfo)
        if s.endswith("Z"):
            s = s[:-1] + "+00:00"
        dt = datetime.fromisoformat(s)
        if dt.tzinfo is None:
            dt = dt.astimezone()
        return dt
    except Exception:
        return None


def normalize_event(ev: dict) -> dict | None:
    start_raw = field_time(ev.get("start"))
    end_raw = field_time(ev.get("end"))
    if not start_raw:
        return None
    all_day = len(start_raw) == 10 and "T" not in start_raw
    start_dt = parse_time(start_raw, all_day)
    if start_dt is None:
        return None
    end_dt = parse_time(end_raw, all_day) if end_raw else None
    title = ev.get("summary") or ev.get("title") or "(sin título)"
    location = ev.get("location") or ""
    if isinstance(location, dict):
        location = location.get("displayName") or location.get("name") or ""
    return {
        "id": str(ev.get("id") or ""),
        "title": str(title),
        "start": start_dt.isoformat(),
        "end": end_dt.isoformat() if end_dt else "",
        "startMs": int(start_dt.timestamp() * 1000),
        "endMs": int(end_dt.timestamp() * 1000) if end_dt else 0,
        "allDay": bool(all_day),
        "location": str(location)[:120],
        "link": str(ev.get("htmlLink") or ev.get("link") or ""),
    }


def list_events(days: int = 3) -> dict:
    gog = shutil.which("gog") or (os.path.join(HOME_BIN, "gog") if os.path.exists(os.path.join(HOME_BIN, "gog")) else None)
    if not gog:
        return {"ok": False, "error": "missing-tool", "events": []}
    now = datetime.now().astimezone()
    start = now.isoformat(timespec="seconds")
    end = (now + timedelta(days=days)).isoformat(timespec="seconds")
    code, out, err = run([gog, "calendar", "events", "--from", start, "--to", end, "--json"], timeout=18.0)
    if code != 0:
        text = (err or out or "gog-error").strip().splitlines()[0] if (err or out) else "gog-error"
        if "missing --account" in text or "No tokens" in text:
            return {"ok": False, "error": "not-authenticated", "detail": text[:160], "events": []}
        return {"ok": False, "error": text[:160], "events": []}
    try:
        data = json.loads(out or "{}")
    except Exception:
        return {"ok": False, "error": "bad-json", "events": []}
    collected: list[dict] = []
    collect_events(data, collected)
    events = []
    seen = set()
    now_ms = int(now.timestamp() * 1000) - 60_000
    for raw in collected:
        ev = normalize_event(raw)
        if not ev:
            continue
        if ev["id"] and ev["id"] in seen:
            continue
        seen.add(ev["id"])
        if ev["endMs"] and ev["endMs"] < now_ms:
            continue
        if not ev["endMs"] and ev["startMs"] < now_ms:
            continue
        events.append(ev)
    events.sort(key=lambda e: e["startMs"])
    return {"ok": True, "error": "", "events": events[:12]}


def main() -> int:
    print(json.dumps(list_events(), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
