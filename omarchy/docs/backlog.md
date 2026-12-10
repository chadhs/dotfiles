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
