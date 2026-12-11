# Omarchy backlog

Future system improvements to try later. Keep each entry to the symptom, the setup steps, and how to undo it.

## Case fan control with CoolerControl

**Why:** One case fan makes minor noise at times despite being healthy. Goal is Windows FanControl-style speed control to exercise fans on demand, then return cleanly to BIOS defaults.

**Hardware note on omtower:** ASUS PRIME B760M-A AX6. `lm_sensors` is already installed, but no motherboard fan or PWM hwmon driver is loaded yet.

**Active channels from Windows Fan Control V259:**

- Channel 2, likely `pwm2`: CPU fan. BIOS idle sits at 22% and about 707 RPM.
- Channel 5, likely `pwm5`: Chassis fan header. BIOS idle sits at 22% and about 1008 RPM.
- Channels 1, 3, 4, 6, and 7: unused, no speed sensors paired. Hide them in CoolerControl.
- RTX 5080 Controls 1 and 2: 0% idle. `coolercontrold` runs as root and controls them through NVML on Wayland without Coolbits on driver 620.85.02. Switching back to Default restores zero-RPM idle.

**Setup:**

1. Install CoolerControl and its daemon: `omarchy pkg add coolercontrol`
2. Detect and save the motherboard fan driver, usually `nct6775`: `sudo sensors-detect`
3. Enable and start the daemon: `sudo systemctl enable --now coolercontrold`
4. Open CoolerControl from the app launcher or `http://localhost:11987`
5. Create two fixed-speed profiles: `Fixed 50%` and `Fixed 75%`.
6. Create full-system Modes: `Default` with Chassis, CPU, and both RTX 5080 controls on Default, plus `Exercise All 50%` and `Exercise All 75%` applying the fixed profile to all four controls.
7. For pinpointing noise, add isolation Modes `Isolate Chassis`, `Isolate CPU`, and `Isolate GPU` that spin up only one target while leaving the rest on Default, or flip any single fan card manually, including RTX 5080 Control 1 vs Control 2, then click `Default` to reset all four.

**Rollback to BIOS curves:**

- Single fan: set that fan's profile back to Default in CoolerControl.
- All fans: `sudo systemctl disable --now coolercontrold`
