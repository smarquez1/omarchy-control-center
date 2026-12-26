# Local widget state and secret handling

Non-secret widget settings live in `control-center.json` alongside layout prefs: `weatherLocation` (wttr.in), `obsidianInbox` (default `~/gdrive/notes/inbox.md`), `haEntities` (optional comma-separated entity IDs) and the three timer durations. Secrets are never stored there: Todoist (`TODOIST_API_KEY`) and Home Assistant (`HASS_SERVER`/`HASS_URL`, `HASS_TOKEN`) are read at runtime from `~/.privaterc` by Python scripts through `private_env.py`. Clipboard history is a 0600 JSON file under `~/.local/share/trikoo-control-center/`; weather stays in memory; timer state/history is in memory.

## Consequences

- Touch `setLayoutPref` normalizes and atomically writes the config; missing keys are filled with defaults.
- Calendar uses the existing `gog` CLI account (shows an auth hint until `gog auth add` is configured).
- Updates use `checkupdates` + `yay -Qua`; the update button hands off to `omarchy-launch-tui omarchy-update`.
