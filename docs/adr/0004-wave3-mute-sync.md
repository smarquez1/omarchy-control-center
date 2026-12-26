# Bidirectional mute sync for Elgato Wave 3 (no OBS)

The user's workflow is calls only, so the existing PipeWire RNNoise filter chain (`Wave3_Denoised`) stays as the default input and OBS is intentionally not part of the design. `scripts/wave3_mute_sync.py` runs as a long-lived child of the plugin and keeps the Wave:3 hardware mute (`Mic Capture Switch` ALSA control) in sync with the PipeWire source mute of the Wave 3 family of sources (raw input and `Wave3_Denoised`), listening to `pactl subscribe` for system changes and polling ALSA for the pad state.

## Consequences

- Initial mismatch is resolved toward the system default-source mute state.
- The script emits JSON state lines to the plugin and writes `~/.local/share/trikoo-control-center/wave3-mute-sync.json`; it handles card unplug/replug by re-probing.
- If the physical pad does not update `Mic Capture Switch` on some firmware, full vendor USB control would require udev permissions and is out of scope for this decision.
