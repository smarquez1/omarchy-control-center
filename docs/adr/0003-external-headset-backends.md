# Control headsets through optional external CLIs

Linux ANC/EQ control for Sony, AirPods and Nothing/CMF devices depends on community projects implementing proprietary protocols. Rather than vendoring those protocols, `scripts/headset_ctl.py` discovers optional CLIs on `PATH` (`sony-headphonesctl`/`sony-cli`, `librepods-ctl`, `nada`/`nothingctl`/`eara`), calls them with short timeouts, and returns one normalized JSON shape for the QML `DevicesPage`. For Sony, the probe sends `panel-open` before polling so the daemon opens its RFCOMM control channel, and the Control Center sends `panel-close` when leaving the devices page or closing the panel.

## Considered options

- **Vendor the protocols in plugin scripts**: rejected for now; large surface area and unverifiable without connected AirPods/CMF hardware.
- **Hard dependency on one tool per brand**: rejected; the UI shows a hint when the tool is missing and still shows connection/battery from BlueZ and UPower.

## Consequences

- Controls are capability/connection gated; when a tool or device is missing the page explains what to install or connect.
- Battery for all devices combines Quickshell Bluetooth, UPower and unavailable target slots; low battery follows the same data.
