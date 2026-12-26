# Glossary

- **Section**: A reorderable, hideable block in the main Control Center grid (existing: bento, system, display, sound, media, actions; custom: weather, calendar, focus, miniwidgets, devices, battery, timer, obsidian, todoist, updates, docker, homeassistant, tailscale, clipboard).
- **Card**: The QML component rendering one section (`components/*Card.qml`).
- **Tile**: A sub-item inside a section that can be toggled separately (e.g. Wi-Fi inside bento, Bitwarden inside actions).
- **Layout config**: `~/.config/omarchy/control-center.json`, normalized by `normalizeLayoutConfig`; missing sections are migrated before `actions`.
- **Headset adapter**: Optional external CLI discovered at runtime for a brand: Sony (`sony-headphonesctl` or `sony-cli`), AirPods (`librepods-ctl`), CMF/Nothing (`nada`, `nothingctl`, `eara`).
- **Headset state**: Normalized JSON from `scripts/headset_ctl.py probe` (battery parts, noise mode, ambient level, EQ, capabilities, tool availability).
- **Device battery row**: A row in the all-device battery list built from Quickshell Bluetooth, UPower and target headset slots.
- **Wave 3 mute sync**: Bidirectional bridge keeping the Elgato Wave:3 hardware mute (`Mic Capture Switch`) and PipeWire source mutes in sync.
- **Quick Note**: Text appended to the Obsidian inbox markdown file (`obsidianInbox` pref, default `~/gdrive/notes/inbox.md`).
- **Focus profile**: Named combination of DND, Night Light and Stay Awake states.
- **Widget prefs**: Non-secret preferences (`weatherLocation`, `obsidianInbox`, `haEntities`, timer minutes) stored inside the layout config.
- **Exclusive playback**: Optional behavior (`pauseOtherPlayers` pref) that pauses other playing MPRIS players when a new one starts playing. Watched inside the plugin root so it works with the panel closed; proxy players such as `playerctld` are ignored.
