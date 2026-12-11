# Omarchy backlog

Future system improvements to try later. Keep each entry to the symptom, the setup steps, and how to undo it.

## Case fan control with CoolerControl

**Why:** One case fan makes minor noise at times despite being healthy. Goal is Windows FanControl-style speed and curve control, with an easy switch back to BIOS defaults.

**Hardware note on omtower:** ASUS PRIME B760M-A AX6. `lm_sensors` is already installed, but no motherboard fan or PWM hwmon driver is loaded yet.

**Setup:**

1. Install CoolerControl and its daemon: `omarchy pkg add coolercontrol`
2. Detect and save the motherboard fan driver, usually `nct6775`: `sudo sensors-detect`
3. Enable and start the daemon: `sudo systemctl enable --now coolercontrold`
4. Open CoolerControl from the app launcher or `http://localhost:11987`

**Rollback to BIOS curves:**

- Single fan: set that fan's profile back to Default in CoolerControl.
- All fans: `sudo systemctl disable --now coolercontrold`

## RGB profile and boot restore with OpenRGB

**Why:** After a long power-off, the case fans, RTX 5080, and RAM reset to default lighting, which forces a boot into Windows so ASUS Aura can restore the blue color and brightness. Goal is to keep a saved profile in OpenRGB and restore it automatically on boot without Windows.

**Hardware note on omtower:** `openrgb` is already installed and `chadhs` is already in the `i2c` group. OpenRGB detects all four devices: two `ENE DRAM` sticks on `i2c-5`, `ZOTAC GAMING GeForce RTX 5080 AMP Extreme INFINITY`, and `ASUS PRIME B760M-A AX6` via the USB Aura LED controller `0b05:19af`. In Windows Aura, `DRAM` and `ADD STRIP` are synced together, confirming the fan and GPU hub runs off a motherboard Addressable RGB header. OpenRGB cannot read the live color back from the Aura controller, so colors must be entered once.

**Target settings from Windows Aura:** Mode `Static`, Single Color, Hex `#0000FF`, `R 0`, `G 0`, `B 255`, Hue `240°`, Saturation `100%`, Brightness `100%`.

**Setup:**

1. Launch `openrgb` and enter the LED counts for your connected motherboard Addressable RGB header in the Zone Initialization dialog.
2. Set Mode to `Static` and color to `#0000FF` with `R 0`, `G 0`, `B 255` and `100%` brightness across the Aura controller, both `ENE DRAM` sticks, and the RTX 5080 if not already driven by the hub.
3. Click "Save Profile" as `default`.
4. Verify restore from a terminal: `openrgb --profile default`
5. Run `openrgb --profile default` on login via Hyprland autostart or a systemd user service so colors restore automatically after power-off.

**Rollback:**

- Stop auto-restore: remove the autostart line or disable the user service.
- Remove OpenRGB: `omarchy pkg drop openrgb` and remove `~/.config/OpenRGB/`.
