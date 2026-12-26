# omarchy-control-center (custom fork)

Personal fork of `trikoo.control-center`, the Omarchy Control Center bar widget. It adds weather, calendar, focus modes, at-a-glance mini widgets, all-device battery list, headset control, Pomodoro timer, Obsidian quick note, Todoist, system updates, Docker, Home Assistant, Tailscale/Taildrop, clipboard history and Wave 3 mute sync.

## Workflow

- Branch `custom` holds the fork. `upstream` is the original Trikooo repo. Never commit to `main`.
- Update from upstream: `git fetch upstream && git merge upstream/main` (resolve conflicts on `custom`).
- The installed plugin at `~/.config/omarchy/plugins/trikoo.control-center` is a symlink to this repo. Keep the plugin id `trikoo.control-center` so bar and config paths stay valid.
- Secrets live in `~/.privaterc` (`TODOIST_API_KEY`, `HASS_SERVER`/`HASS_URL`, `HASS_TOKEN`). Read them only through `scripts/private_env.py`; never copy them into QML, config, or git.

## Architecture

- `ControlCenter.qml` owns shared state, layout config (`~/.config/omarchy/control-center.json`), timers, `Process` bridges and IPC. New sections must be added in `defaultLayoutConfig`, `normalizeLayoutConfig`, `mainColumn.sectionItem`/`sectionShown`, and the Customize page metadata.
- `components/*Card.qml` are root sections rendered in the scrollable bento grid. Cards only talk to `root` (the ControlCenter instance) and `theme`.
- `pages/DevicesPage.qml` holds all-device batteries, headset controls and Wave 3 status; `pages/CustomizePage.qml` reorders/hides sections and edits widget prefs.
- `scripts/*.py` are backend adapters invoked with `python3` by `Process`; they print normalized JSON and never print secrets.
- Headset control uses optional external CLIs (`sony-headphonesctl`/`sony-cli`, `librepods-ctl`, `nada`/`nothingctl`/`eara`) and always reports availability/errors; no hard dependency.
- Wave 3 mute sync is a long-running Python bridge between ALSA `Mic Capture Switch` and PipeWire source mute (including `Wave3_Denoised`).

## Conventions

- Load the `omarchy-make-plugin` skill before editing QML; prefer existing components (`BentoCard`, `CardHeader`, `IconBadge`, `PillButton`, `SegmentedPills`, `ControlSlider`) and theme tokens.
- Keep user-visible strings in `i18n.js` (`en` and `es`; other languages fall back to `en`). Use `Qt.locale(Commons.I18n.formatLocale)` for dates.
- Record architectural choices in `docs/adr/` and domain terms in `GLOSSARY.md`.
- Do not add background processes or timers that run while the panel is closed unless the feature requires it (clipboard history and Wave 3 sync do; weather/calendar/Docker/etc. check `root.opened`).

## Verification

- Python: `python3 -m py_compile scripts/*.py` and run each script's subcommand by hand.
- QML lint: `qmllint -I /usr/share/omarchy/shell -I /usr/lib/qt6/qml ControlCenter.qml components/*.qml pages/*.qml`.
- Live preview (needs an active display): `omarchy agent look plugin .`. Off-display, a `qs -p` harness can load the cards with a mock root; `omarchy-shell shell reloadPlugins` reloads the installed symlink.
- Final check: open the panel and verify scroll, new cards, Customize reorder/hide, DevicesPage, and Wave 3 mute sync in both directions.
