#!/usr/bin/env python3
"""Probe and control supported Bluetooth headsets through optional community CLIs.

Supported backends (all optional, discovered on PATH):
  Sony     -> sony-headphonesctl (sony-headphones-linux) or sony-cli
  AirPods  -> librepods-ctl (LibrePods)
  CMF/Nothing -> nada, nothingctl or eara

Output is a single normalized JSON document so the QML UI never parses CLI text.
"""

from __future__ import annotations

import fcntl
import json
import os
import re
import shutil
import subprocess
import sys
from contextlib import contextmanager
from pathlib import Path

HOME = Path.home()
EXTRA_PATHS = [
    str(HOME / ".local" / "bin"),
    "/usr/local/bin",
]
CURRENT_PATH = os.environ.get("PATH", "")
os.environ["PATH"] = ":".join(EXTRA_PATHS + [CURRENT_PATH])

MAC_RE = re.compile(r"^[0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5}$")

TARGETS = {
    "sony": {
        "label": "Sony WH-1000XM5",
        "match": ("wh-1000xm", "wf-1000xm", "wh-", "wf-", "sony"),
        "noiseModes": ["anc", "ambient", "off"],
        "eqPresets": ["off", "bright", "excited", "mellow", "relaxed", "vocal", "bass", "speech", "custom", "user_1", "user_2"],
    },
    "airpods": {
        "label": "AirPods Pro 3",
        "match": ("airpods",),
        "noiseModes": ["anc", "adaptive", "transparency", "off"],
        "eqPresets": [],
    },
    "cmf": {
        "label": "CMF Buds 2 Pro",
        "match": ("cmf", "nothing"),
        "noiseModes": ["high", "mid", "low", "adaptive", "transparency", "off"],
        "eqPresets": ["dirac", "pop", "rock", "classical", "electronic", "vocals", "custom", "balanced", "more_bass", "more_treble", "voice"],
    },
}


def run(cmd: list[str], timeout: float = 3.0) -> tuple[int, str, str]:
    try:
        res = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return res.returncode, res.stdout or "", res.stderr or ""
    except FileNotFoundError:
        return 127, "", "not found"
    except subprocess.TimeoutExpired:
        return 124, "", "timeout"
    except Exception as exc:  # pragma: no cover - defensive
        return 1, "", str(exc)


def which(name: str) -> str | None:
    return shutil.which(name)


@contextmanager
def nothingctl_lock():
    runtime = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
    path = os.path.join(runtime, f"nothingctl-{os.getuid()}.lock")
    with open(path, "w") as handle:
        fcntl.flock(handle, fcntl.LOCK_EX)
        try:
            yield
        finally:
            fcntl.flock(handle, fcntl.LOCK_UN)


def parse_bt_devices() -> list[dict]:
    code, out, _ = run(["bluetoothctl", "devices"], timeout=2.0)
    if code != 0:
        return []
    devices = []
    for line in out.splitlines():
        parts = line.strip().split(" ", 2)
        if len(parts) >= 3 and parts[0] == "Device" and MAC_RE.match(parts[1]):
            devices.append({"address": parts[1].upper(), "name": parts[2].strip()})
    return devices


def parse_upower_batteries() -> dict[str, dict]:
    code, out, _ = run(["upower", "-d"], timeout=2.5)
    batteries: dict[str, dict] = {}
    if code != 0:
        return batteries
    for block in re.split(r"\n(?=Device: )", out):
        mac_match = re.search(
            r"([0-9A-Fa-f]{2}[:_][0-9A-Fa-f]{2}[:_][0-9A-Fa-f]{2}[:_][0-9A-Fa-f]{2}[:_][0-9A-Fa-f]{2}[:_][0-9A-Fa-f]{2})",
            block,
        )
        pct_match = re.search(r"percentage:\s*([0-9]+(?:\.[0-9]+)?)%", block)
        model_match = re.search(r"^\s*model:\s*(.+)$", block, re.MULTILINE)
        if not pct_match:
            continue
        mac = mac_match.group(1).replace("_", ":").upper() if mac_match else ""
        model = model_match.group(1).strip() if model_match else "headset"
        entry = {"percent": int(round(float(pct_match.group(1)))), "model": model}
        if mac:
            batteries[mac] = entry
        if model:
            batteries.setdefault("model:" + model.lower(), entry)
    return batteries


def inspect_bt_device(dev: dict, upower: dict[str, dict]) -> dict:
    address = dev["address"]
    name = dev["name"]
    code, out, _ = run(["bluetoothctl", "info", address], timeout=2.0)
    connected = False
    paired = False
    battery = -1
    icon = ""
    if code == 0:
        for line in out.splitlines():
            s = line.strip()
            if s.startswith("Name:") and s.split(":", 1)[1].strip():
                name = s.split(":", 1)[1].strip()
            elif s.startswith("Connected:"):
                connected = s.split(":", 1)[1].strip().lower() == "yes"
            elif s.startswith("Paired:"):
                paired = s.split(":", 1)[1].strip().lower() == "yes"
            elif s.startswith("Battery Percentage:"):
                m = re.search(r"\((\d+)\)", s)
                if m:
                    battery = int(m.group(1))
            elif s.startswith("Icon:"):
                icon = s.split(":", 1)[1].strip()
    if battery < 0:
        up = upower.get(address) or upower.get("model:" + name.lower())
        if up:
            battery = int(up["percent"])
    paired = paired or bool(upower.get(address))
    return {
        "address": address,
        "name": name,
        "connected": connected,
        "paired": paired,
        "battery": battery,
        "icon": icon,
    }


def find_target_device(target: str, bt_devices: list[dict], upower: dict[str, dict]) -> dict | None:
    keys = TARGETS[target]["match"]
    for dev in bt_devices:
        name = dev["name"].lower()
        if any(k in name for k in keys):
            return inspect_bt_device(dev, upower)
    return None


def empty_device(target: str) -> dict:
    meta = TARGETS[target]
    return {
        "label": meta["label"],
        "tool": None,
        "available": False,
        "paired": False,
        "connected": False,
        "address": "",
        "name": meta["label"],
        "battery": -1,
        "batteryParts": [],
        "noiseMode": "",
        "noiseModes": meta["noiseModes"],
        "ambientLevel": None,
        "speakToChat": None,
        "dsee": None,
        "eqPreset": "",
        "eqPresets": meta["eqPresets"],
        "capabilities": {},
        "error": "",
    }


def battery_parts_from_pairs(pairs: list[tuple[str, int, bool]]) -> list[dict]:
    out = []
    for label, level, charging in pairs:
        if level is not None and int(level) >= 0:
            out.append({"label": label, "level": int(level), "charging": bool(charging)})
    return out


def overall_battery(parts: list[dict], fallback: int) -> int:
    levels = [p["level"] for p in parts if p["level"] >= 0]
    if levels:
        return min(levels)
    return fallback


def probe_sony(device: dict | None) -> dict:
    info = empty_device("sony")
    tool = which("sony-headphonesctl") or which("sony-cli")
    if device:
        info.update({
            "paired": device["paired"],
            "connected": device["connected"],
            "address": device["address"],
            "name": device["name"],
            "battery": device["battery"],
        })
    if not tool:
        info["error"] = "missing-tool"
        return info
    info["tool"] = Path(tool).name
    info["available"] = True

    if info["tool"] == "sony-headphonesctl":
        # The daemon only opens the RFCOMM control channel while a panel wants it.
        run(["sony-headphonesctl", "panel-open"], timeout=1.0)
        code, out, err = run(["sony-headphonesctl", "status"], timeout=2.5)
        data = None
        if code == 0 and out.strip():
            try:
                data = json.loads(out)
            except Exception:
                data = None
        if data is None:
            state_home = os.environ.get("XDG_STATE_HOME") or str(HOME / ".local" / "state")
            status_file = Path(state_home) / "sony-headphones" / "status.json"
            try:
                data = json.loads(status_file.read_text(encoding="utf-8"))
            except Exception:
                data = None
        if data is None:
            info["error"] = (err or "status-unavailable").strip()[:160]
            return info
        caps = data.get("capabilities") or {}
        info["capabilities"] = caps
        if data.get("connected"):
            info["connected"] = True
        dev = data.get("device") or {}
        if dev.get("name"):
            info["name"] = str(dev["name"])
        if dev.get("codec"):
            info["codec"] = str(dev["codec"])
        battery = data.get("battery") or {}
        main = battery.get("main") or {}
        if main.get("present") and main.get("level") is not None:
            info["battery"] = int(main.get("level"))
        parts = []
        for key in ("main", "left", "right", "case"):
            b = battery.get(key) or {}
            if b.get("present") and b.get("level") is not None and int(b["level"]) >= 0:
                parts.append({"label": key, "level": int(b["level"]), "charging": str(b.get("charging", "")) == "yes"})
        if parts:
            info["batteryParts"] = parts
            info["battery"] = overall_battery(parts, info["battery"])
        noise = data.get("noise") or {}
        info["noiseMode"] = str(noise.get("mode") or "").lower()
        if noise.get("ambient_level") is not None:
            info["ambientLevel"] = int(noise["ambient_level"])
        stc = data.get("speak_to_chat") or {}
        if stc.get("enabled") is not None:
            info["speakToChat"] = bool(stc["enabled"])
        eq = data.get("equalizer") or {}
        if eq.get("dsee_enabled") is not None:
            info["dsee"] = bool(eq["dsee_enabled"])
        if eq.get("preset"):
            info["eqPreset"] = str(eq["preset"]).lower()
        if eq.get("available_presets"):
            info["eqPresets"] = [str(x).lower() for x in eq["available_presets"]]
        if isinstance(eq.get("bands"), list):
            info["eqBands"] = [int(b) for b in eq["bands"] if isinstance(b, (int, float))]
        if eq.get("clear_bass") is not None:
            info["clearBass"] = int(eq["clear_bass"])
        if not info["noiseModes"] and caps.get("ambient_sound"):
            info["noiseModes"] = ["anc", "ambient", "off"]
        return info

    # sony-cli fallback: simple read/control only
    code, out, err = run(["sony-cli", "status"], timeout=3.0)
    if code != 0:
        info["error"] = (err or "status-unavailable").strip()[:160]
    else:
        text = out.lower()
        if "ambient" in text:
            info["noiseMode"] = "ambient"
        elif "noise cancel" in text or re.search(r"\bnc\b", text):
            info["noiseMode"] = "anc"
        elif "off" in text:
            info["noiseMode"] = "off"
        bm = re.search(r"(\d{1,3})\s*%", text)
        if bm and info["battery"] < 0:
            info["battery"] = int(bm.group(1))
        mm = re.search(r"wh-1000x\w+|wf-1000x\w+|linkbuds\s+\w+", text)
        if mm:
            info["name"] = mm.group(0).upper()
    return info


def probe_airpods(device: dict | None) -> dict:
    info = empty_device("airpods")
    if device:
        info.update({
            "paired": device["paired"],
            "connected": device["connected"],
            "address": device["address"],
            "name": device["name"],
            "battery": device["battery"],
        })
    tool = which("librepods-ctl")
    if not tool:
        info["error"] = "missing-tool"
        return info
    info["tool"] = "librepods-ctl"
    info["available"] = True
    runtime = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
    running = any(os.path.exists(p) for p in ("/tmp/app_server", f"{runtime}/app_server"))
    if not running:
        code, _, _ = run(["pgrep", "-x", "librepods"], timeout=1.0)
        running = code == 0
    info["running"] = running
    if not running:
        info["error"] = "daemon-not-running"
    return info


def parse_percent_parts_from_text(text: str) -> list[dict]:
    parts = []
    for line in text.splitlines():
        m = re.search(r"^\s*([A-Za-z]+)\s+(\d{1,3})%\s*(\(charging\)|charging)?", line, re.IGNORECASE)
        if m:
            label = m.group(1)
            if label.lower() in ("battery", "could", "not", "unknown"):
                continue
            parts.append({"label": label.lower(), "level": int(m.group(2)), "charging": bool(m.group(3))})
            continue
        m2 = re.search(r"Battery\s+([A-Za-z]+):\s*(\d{1,3})%\s*(charging)?", line, re.IGNORECASE)
        if m2:
            parts.append({"label": m2.group(1).lower(), "level": int(m2.group(2)), "charging": bool(m2.group(3))})
    if not parts:
        found = re.findall(r"(\d{1,3})%", text)
        for i, pct in enumerate(found[:3]):
            parts.append({"label": ["left", "right", "case"][i], "level": int(pct), "charging": False})
    return parts


def probe_cmf(device: dict | None) -> dict:
    info = empty_device("cmf")
    if device:
        info.update({
            "paired": device["paired"],
            "connected": device["connected"],
            "address": device["address"],
            "name": device["name"],
            "battery": device["battery"],
        })
    tool = which("nada") or which("nothingctl") or which("eara")
    if not tool:
        info["error"] = "missing-tool"
        return info
    info["tool"] = Path(tool).name
    info["available"] = True
    if not (device and device["connected"]):
        return info

    tool_name = info["tool"]
    if tool_name == "nada":
        code, out, err = run(["nada", "battery"], timeout=4.0)
        if code == 0:
            info["batteryParts"] = parse_percent_parts_from_text(out)
        else:
            info["error"] = (err or "battery-unavailable").strip()[:160]
        code, out, _ = run(["nada", "anc"], timeout=4.0)
        if code == 0 and out.strip():
            info["noiseMode"] = out.strip().splitlines()[-1].strip().lower()
        code, out, _ = run(["nada", "eq"], timeout=4.0)
        if code == 0 and out.strip():
            info["eqPreset"] = out.strip().splitlines()[-1].strip().lower()
    elif tool_name == "nothingctl":
        with nothingctl_lock():
            code, out, err = run(["nothingctl", "status", "--json"], timeout=10.0)
        data = None
        if code == 0 and out.strip():
            try:
                data = json.loads(out)
            except Exception:
                data = None
        if isinstance(data, dict):
            parts = []
            for b in data.get("battery") or []:
                if isinstance(b, dict) and b.get("level") is not None:
                    parts.append({
                        "label": str(b.get("id", "bud")),
                        "level": int(b.get("level", -1)),
                        "charging": bool(b.get("charging")),
                    })
            if parts:
                info["batteryParts"] = parts
            anc = data.get("anc")
            if isinstance(anc, dict):
                if anc.get("mode"):
                    info["noiseMode"] = str(anc["mode"]).lower()
                if anc.get("available"):
                    info["noiseModes"] = [str(x).lower() for x in anc["available"]]
            eq = data.get("eq")
            if isinstance(eq, dict):
                if eq.get("preset"):
                    info["eqPreset"] = str(eq["preset"]).lower()
                if eq.get("available"):
                    info["eqPresets"] = [str(x).lower() for x in eq["available"]]
        else:
            info["error"] = (err or "status-unavailable").strip()[:160]
    elif tool_name == "eara":
        code, out, err = run(["eara", "status", "--json"], timeout=4.0)
        data = None
        if code == 0 and out.strip():
            try:
                data = json.loads(out)
            except Exception:
                data = None
        if isinstance(data, dict):
            if data.get("anc"):
                info["noiseMode"] = str(data.get("anc")).lower()
            if data.get("eq"):
                info["eqPreset"] = str(data.get("eq")).lower()
            batt = data.get("battery") or {}
            parts = []
            for key in ("left", "right", "case"):
                b = batt.get(key)
                if isinstance(b, dict) and b.get("available") and b.get("level") is not None:
                    parts.append({"label": key, "level": int(b["level"]), "charging": bool(b.get("charging"))})
            if parts:
                info["batteryParts"] = parts
        else:
            info["error"] = (err or "status-unavailable").strip()[:160]

    if info["batteryParts"]:
        info["battery"] = overall_battery(info["batteryParts"], info["battery"])
    return info


def probe() -> dict:
    bt_devices = parse_bt_devices()
    upower = parse_upower_batteries()
    result = {}
    for target, probe_fn in (("sony", probe_sony), ("airpods", probe_airpods), ("cmf", probe_cmf)):
        device = find_target_device(target, bt_devices, upower)
        try:
            result[target] = probe_fn(device)
        except Exception as exc:  # pragma: no cover - defensive
            info = empty_device(target)
            info["error"] = str(exc)[:160]
            result[target] = info
    return result


def allowed(token: str, limit: int = 64) -> bool:
    return bool(re.fullmatch(r"[A-Za-z0-9_. +\-]{1,%d}" % limit, token or ""))


def set_command(target: str, key: str, value: str) -> dict:
    target = target.strip().lower()
    key = key.strip().lower()
    value = (value or "").strip().lower()

    def ok(out: str = "", err: str = "") -> dict:
        return {"ok": True, "output": out.strip()[:240], "error": err.strip()[:240]}

    def fail(err: str) -> dict:
        return {"ok": False, "output": "", "error": err.strip()[:240]}

    if target == "sony":
        tool = which("sony-headphonesctl") or which("sony-cli")
        if not tool:
            return fail("missing-tool: instala sony-headphonesctl (sony-headphones-linux) o sony-cli")
        if not allowed(value):
            return fail("invalid value")
        args: list[str]
        if Path(tool).name == "sony-headphonesctl":
            if key == "noise" and value in ("off", "anc", "ambient"):
                args = [tool, "noise", value]
            elif key == "ambient-level" and value.isdigit() and 1 <= int(value) <= 20:
                args = [tool, "ambient-level", value]
            elif key == "speak-to-chat" and value in ("on", "off"):
                args = [tool, "speak-to-chat", value]
            elif key == "dsee" and value in ("on", "off"):
                args = [tool, "dsee", value]
            elif key in ("eq", "eq-preset") and allowed(value):
                args = [tool, "eq-preset", value]
            elif key == "connection" and value in ("quality", "stable"):
                args = [tool, "connection", value]
            elif key == "volume" and value.isdigit() and 0 <= int(value) <= 100:
                args = [tool, "volume", value]
            else:
                return fail("unsupported command")
        else:
            if key == "noise" and value in ("off", "ambient"):
                args = [tool, value]
            elif key == "noise" and value == "anc":
                args = [tool, "nc"]
            elif key == "noise" and value == "toggle":
                args = [tool, "toggle"]
            else:
                return fail("sony-cli solo permite cambiar noise (nc/ambient/off)")
        code, out, err = run(args, timeout=5.0)
        if code != 0:
            return fail(err or out or "command failed")
        return ok(out, err)

    if target == "airpods":
        tool = which("librepods-ctl")
        if not tool:
            return fail("missing-tool: instala LibrePods (librepods-ctl)")
        if key == "noise" and value in ("off", "anc", "transparency", "adaptive"):
            code, out, err = run([tool, f"noise:{value}"], timeout=3.0)
            if code != 0:
                return fail(err or "LibrePods no está corriendo")
            return ok(out, err)
        return fail("unsupported command")

    if target == "cmf":
        tool = which("nada") or which("nothingctl") or which("eara")
        if not tool:
            return fail("missing-tool: instala nada, nothingctl o eara")
        if not allowed(value):
            return fail("invalid value")
        tool_name = Path(tool).name
        if tool_name == "nada":
            if key == "noise" and value in TARGETS["cmf"]["noiseModes"]:
                args = [tool, "anc", value]
            elif key == "eq" and value in TARGETS["cmf"]["eqPresets"]:
                args = [tool, "eq", value]
            else:
                return fail("unsupported command")
        elif tool_name == "nothingctl":
            if key == "noise" and value in TARGETS["cmf"]["noiseModes"]:
                args = [tool, "set", "anc", value]
            elif key == "eq" and value in TARGETS["cmf"]["eqPresets"]:
                args = [tool, "set", "eq", value]
            else:
                return fail("unsupported command")
        else:  # eara
            if key == "noise" and value in TARGETS["cmf"]["noiseModes"]:
                args = [tool, "anc", value]
            elif key == "eq" and value in TARGETS["cmf"]["eqPresets"]:
                args = [tool, "eq", value]
            else:
                return fail("unsupported command")
        if tool_name == "nothingctl":
            with nothingctl_lock():
                code, out, err = run(args, timeout=15.0)
        else:
            code, out, err = run(args, timeout=6.0)
        if code != 0:
            return fail(err or out or "command failed")
        return ok(out, err)

    return fail("unknown target")


def main() -> int:
    args = sys.argv[1:]
    if not args or args[0] == "probe":
        print(json.dumps(probe(), ensure_ascii=False))
        return 0
    if args[0] == "set" and len(args) >= 4:
        print(json.dumps(set_command(args[1], args[2], args[3]), ensure_ascii=False))
        return 0
    print(json.dumps({"ok": False, "output": "", "error": "usage: headset_ctl.py probe | set <target> <key> <value>"}))
    return 2


if __name__ == "__main__":
    sys.exit(main())
