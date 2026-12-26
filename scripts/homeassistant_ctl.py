#!/usr/bin/env python3
"""Minimal Home Assistant REST client for quick toggles."""

from __future__ import annotations

import json
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from private_env import get_secret  # noqa: E402

DOMAINS = ("light", "scene", "switch", "fan", "input_boolean", "cover")
NOISY = ("echo_dot", "do_not_disturb", "shuffle", "repeat", "alarm", "aspiradora", "ring", "notification", "ambilight_segment", "material_you")


def config() -> tuple[str, str]:
    base = (get_secret("HASS_SERVER") or get_secret("HASS_URL")).rstrip("/")
    tok = get_secret("HASS_TOKEN")
    return base, tok


def request(method: str, path: str, payload: dict | None = None, timeout: float = 6.0):
    base, tok = config()
    if not base or not tok:
        return 0, None, "missing-token"
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    headers = {"Authorization": f"Bearer {tok}", "Accept": "application/json"}
    if data is not None:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(base + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as res:
            raw = res.read().decode("utf-8", errors="replace")
            return res.status, (json.loads(raw) if raw.strip() else None), ""
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", errors="replace")[:160]
        return exc.code, None, f"http {exc.code}: {body}"
    except Exception as exc:
        return 0, None, str(exc)[:160]


def normalize_state(state: dict) -> dict:
    entity_id = str(state.get("entity_id") or "")
    domain = entity_id.split(".", 1)[0]
    attrs = state.get("attributes") or {}
    return {
        "entity_id": entity_id,
        "domain": domain,
        "name": str(attrs.get("friendly_name") or entity_id),
        "state": str(state.get("state") or ""),
    }


def list_entities(preferred: str = "") -> dict:
    if not config()[0] or not config()[1]:
        return {"ok": False, "error": "missing-token", "entities": []}
    wanted = [x.strip() for x in preferred.split(",") if x.strip()]
    if wanted:
        out = []
        for eid in wanted[:12]:
            code, data, err = request("GET", "/api/states/" + urllib.parse.quote(eid, safe="."))
            if code == 200 and isinstance(data, dict):
                out.append(normalize_state(data))
        return {"ok": True, "error": "", "entities": out}
    code, data, err = request("GET", "/api/states")
    if code != 200 or not isinstance(data, list):
        return {"ok": False, "error": err or f"http {code}", "entities": []}
    lights, scenes, others = [], [], []
    for item in data:
        if not isinstance(item, dict):
            continue
        eid = str(item.get("entity_id") or "")
        if "." not in eid:
            continue
        if eid.split(".", 1)[0] not in DOMAINS:
            continue
        if any(noise in eid for noise in NOISY):
            continue
        row = normalize_state(item)
        if row["domain"] == "light":
            lights.append(row)
        elif row["domain"] == "scene":
            scenes.append(row)
        elif row["domain"] in ("switch", "fan", "input_boolean", "cover"):
            others.append(row)
    entities = lights[:6] + scenes[:4] + others[:4]
    return {"ok": True, "error": "", "entities": entities[:10]}


def toggle(entity_id: str) -> dict:
    if not re.fullmatch(r"[a-z_]+\.[a-z0-9_]+", entity_id or ""):
        return {"ok": False, "error": "invalid entity"}
    domain = entity_id.split(".", 1)[0]
    service = "turn_on" if domain == "scene" else "toggle"
    path = f"/api/services/{domain}/{service}"
    code, _, err = request("POST", path, {"entity_id": entity_id})
    if code in (200, 201, 204):
        return {"ok": True, "error": ""}
    return {"ok": False, "error": err or f"http {code}"}


def main() -> int:
    args = sys.argv[1:]
    if not args or args[0] == "list":
        preferred = args[1] if len(args) > 1 else ""
        print(json.dumps(list_entities(preferred), ensure_ascii=False))
    elif args[0] == "toggle" and len(args) >= 2:
        print(json.dumps(toggle(args[1]), ensure_ascii=False))
    else:
        print(json.dumps({"ok": False, "error": "usage: homeassistant_ctl.py list [entities] | toggle <entity_id>"}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
