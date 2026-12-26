#!/usr/bin/env python3
"""Read key=value entries from ~/.privaterc without exposing values."""

from __future__ import annotations

import os
import re
from pathlib import Path


def load_private_env() -> dict[str, str]:
    env: dict[str, str] = {}
    path = Path.home() / ".privaterc"
    try:
        lines = path.read_text(encoding="utf-8", errors="ignore").splitlines()
    except Exception:
        return env
    for raw in lines:
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("export "):
            line = line[len("export "):].strip()
        if "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", key):
            continue
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in ("'", '"'):
            value = value[1:-1]
        env[key] = value
    return env


def get_secret(name: str) -> str:
    return (os.environ.get(name) or load_private_env().get(name) or "").strip()
