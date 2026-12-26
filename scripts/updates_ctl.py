#!/usr/bin/env python3
"""List pending pacman/AUR updates for the control center."""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys


def run(cmd: list[str], timeout: float = 25.0) -> tuple[int, str]:
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, check=False)
        return res.returncode, (res.stdout or "") + (("\n" + res.stderr) if res.stderr else "")
    except FileNotFoundError:
        return 127, ""
    except subprocess.TimeoutExpired:
        return 124, ""
    except Exception as exc:
        return 1, str(exc)


def parse_updates(output: str) -> list[dict]:
    rows = []
    line_re = re.compile(r"^(\S+)\s+(\S+)\s+->\s+(\S+)")
    for line in output.splitlines():
        m = line_re.match(line.strip())
        if not m:
            continue
        name = m.group(1)
        if name.startswith("warning:") or name.startswith("::"):
            continue
        rows.append({"name": name, "old": m.group(2), "new": m.group(3)})
    return rows


def list_updates() -> dict:
    repo: list[dict] = []
    aur: list[dict] = []
    if shutil.which("checkupdates"):
        _, out = run(["checkupdates"], timeout=25.0)
        repo = parse_updates(out)
    else:
        code, out = run(["pacman", "-Qu"], timeout=10.0)
        if code == 0:
            repo = parse_updates(out.replace(" -> ", " -> "))
    if shutil.which("yay"):
        code, out = run(["yay", "-Qua"], timeout=25.0)
        if code == 0:
            aur = parse_updates(out)
    # yay -Qua may include repo packages on some setups; keep it out of repo list
    repo_names = {r["name"] for r in repo}
    aur = [a for a in aur if a["name"] not in repo_names]
    return {"ok": True, "repo": repo, "aur": aur, "total": len(repo) + len(aur)}


def main() -> int:
    print(json.dumps(list_updates(), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
