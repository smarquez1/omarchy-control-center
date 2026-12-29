#!/usr/bin/env python3
"""Todoist widget backend: today/overdue tasks, quick add and close."""

from __future__ import annotations

import json
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import date, datetime
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from private_env import get_secret  # noqa: E402

API = "https://api.todoist.com/api/v1"


def token() -> str:
    return get_secret("TODOIST_API_KEY") or get_secret("TODOIST_TOKEN")


def request(method: str, path: str, payload: dict | None = None, timeout: float = 10.0):
    tok = token()
    if not tok:
        return 0, None, "missing-token"
    url = API + path
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    headers = {"Authorization": f"Bearer {tok}", "Accept": "application/json"}
    if data is not None:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as res:
            raw = res.read().decode("utf-8", errors="replace")
            return res.status, (json.loads(raw) if raw.strip() else None), ""
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", errors="replace")[:200]
        return exc.code, None, f"http {exc.code}: {body}"
    except Exception as exc:
        return 0, None, str(exc)[:200]


def due_string(task: dict) -> str:
    due = task.get("due")
    if not isinstance(due, dict):
        return ""
    return str(due.get("datetime") or due.get("date") or due.get("string") or "")


def list_tasks() -> dict:
    if not token():
        return {"ok": False, "error": "missing-token", "tasks": []}
    code, data, err = request("GET", "/tasks?limit=200")
    if code != 200 or not isinstance(data, dict):
        return {"ok": False, "error": err or f"http {code}", "tasks": []}
    results = data.get("results")
    if not isinstance(results, list):
        results = data if isinstance(data, list) else []
    today = date.today().isoformat()
    rows = []
    for task in results:
        if not isinstance(task, dict) or task.get("checked"):
            continue
        due = task.get("due")
        due_date = ""
        due_time = ""
        overdue = False
        if isinstance(due, dict):
            raw_dt = str(due.get("datetime") or due.get("date") or "")
            if raw_dt:
                due_date = raw_dt[:10]
                if "T" in raw_dt:
                    due_time = raw_dt[11:16]
                overdue = due_date < today
        if not due_date or due_date > today:
            continue
        day_order = task.get("day_order")
        if not isinstance(day_order, int) or day_order < 0:
            day_order = 10**9
        child_order = task.get("child_order")
        if not isinstance(child_order, int):
            child_order = 0
        item = {
            "id": str(task.get("id") or ""),
            "content": str(task.get("content") or ""),
            "due": due_date,
            "time": due_time,
            "overdue": overdue,
            "priority": int(task.get("priority") or 1),
            "projectId": str(task.get("project_id") or ""),
        }
        # Match the Todoist Today view: overdue first, then priority (P1 -> none),
        # and within each priority the manual Today order (day_order).
        sort_key = (
            0 if overdue else 1,
            -item["priority"],
            day_order,
            child_order,
            item["content"].lower(),
        )
        rows.append((sort_key, item))
    rows.sort(key=lambda pair: pair[0])
    out = [item for _, item in rows]
    return {"ok": True, "error": "", "tasks": out[:20]}


def add_task(text: str) -> dict:
    text = text.strip()
    if not text:
        return {"ok": False, "error": "empty"}
    if not token():
        return {"ok": False, "error": "missing-token"}
    code, data, err = request("POST", "/tasks", {"content": text})
    if code in (200, 201, 204):
        return {"ok": True, "error": ""}
    if code == 404:
        code2, _, err2 = request("POST", "/tasks/quick", {"text": text})
        if code2 in (200, 201, 204):
            return {"ok": True, "error": ""}
        return {"ok": False, "error": err2 or err}
    return {"ok": False, "error": err or f"http {code}"}


def close_task(task_id: str) -> dict:
    task_id = task_id.strip()
    if not task_id:
        return {"ok": False, "error": "empty"}
    code, _, err = request("POST", "/tasks/" + urllib.parse.quote(task_id) + "/close")
    if code in (200, 204):
        return {"ok": True, "error": ""}
    return {"ok": False, "error": err or f"http {code}"}


def main() -> int:
    args = sys.argv[1:]
    if not args or args[0] == "list":
        print(json.dumps(list_tasks(), ensure_ascii=False))
    elif args[0] == "add" and len(args) >= 2:
        print(json.dumps(add_task(" ".join(args[1:])), ensure_ascii=False))
    elif args[0] == "close" and len(args) >= 2:
        print(json.dumps(close_task(args[1]), ensure_ascii=False))
    else:
        print(json.dumps({"ok": False, "error": "usage: todoist_ctl.py list|add <text>|close <id>"}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
