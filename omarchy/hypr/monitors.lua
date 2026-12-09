-- Scale, resolution and arrangement are set from the monitor panel in the top
-- bar, as are refresh rate and rotation, and saved for each monitor in
-- ~/.local/state/omarchy/monitors/settings. This file is for what the panel
-- doesn't cover, and it loads after Omarchy's defaults. A choice made in the
-- panel still wins for that monitor, unless the panel's choices are switched
-- off below.
--
-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
-- List current monitors and supported resolutions with: hyprctl monitors all

-- Ignore the monitor panel's saved choices, so this file alone sets every
-- monitor, such as to keep the same setup in your dotfiles across machines.
-- The panel's changes then last only until Hyprland reloads. With the panel
-- off, match a monitor by its description rather than the port it's in:
-- hl.monitor({ output = "desc:Dell Inc. DELL U2723QE", mode = "preferred", position = "auto", scale = 1.5 })
omarchy_monitor_panel_settings = false

-- Scale every monitor without a choice of its own (Omarchy picks "auto").
-- hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1.6 })

-- GTK and XWayland scale, a whole number (Omarchy sets 2 until a scale is
-- chosen in the panel, then follows the lowest monitor scale).
-- hl.env("GDK_SCALE", "1")

-- Keep a monitor off, such as the phantom output an Apple 6K XDR can show.
-- hl.monitor({ output = "DP-3", disabled = true })

-- Run a mode the panel doesn't offer: a resolution below 1080p or of another
-- shape, a fast rate at a resolution other than the current one, or a scale
-- outside its presets.
-- hl.monitor({ output = "DP-2", mode = "2560x1440@144", position = "auto", scale = 1.5 })

-- 10-bit color.
-- hl.monitor({ output = "DP-2", mode = "preferred", position = "auto", scale = 1, bitdepth = 10 })

-- Variable refresh rate (0 = off, 1 = always, 2 = fullscreen only, 3 = fullscreen games/video).
-- hl.config({ misc = { vrr = 2 } })

-- Desktop profile (tower). Versioned on purpose: this machine wants 1.6, not
-- omarchy's per-machine "auto" guess. The laptop uses hypr/laptop/monitors.lua
-- (see omarchy/README.md "Machine profiles").
local omarchy_monitor_scale = 1.6

-- hl.monitor({ output = "", mode = "preferred", position = "auto", scale = omarchy_monitor_scale })

-- Per-output ICC. How to make and swap profiles:
-- omarchy/docs/display-profiles.md
-- Monitor 1: physical left, RTX 5080 DP-3.
hl.monitor({
  output = "DP-3",
  mode = "3840x2160@60",
  position = "0x0",
  scale = omarchy_monitor_scale,
  -- 180
  icc =
  "/home/chadhs/.local/share/DisplayCAL/storage/Monitor_1_#1_2026-09-04_10-44_180cdm²_D6500_2.2_F-S_XYZLUT+MTX/Monitor_1_#1_2026-09-04_10-44_180cdm²_D6500_2.2_F-S_XYZLUT+MTX.icc",
  -- 150
  -- icc = "/home/chadhs/.local/share/DisplayCAL/storage/Monitor_1_#1_2026-09-04_14-40_150cdm²_D6500_2.2_F-S_XYZLUT+MTX/Monitor_1_#1_2026-09-04_14-40_150cdm²_D6500_2.2_F-S_XYZLUT+MTX.icc",
})

-- Monitor 2: physical right, RTX 5080 DP-2.
hl.monitor({
  output = "DP-2",
  mode = "3840x2160@60",
  position = "2400x0",
  scale = omarchy_monitor_scale,
  -- 180
  icc =
  "/home/chadhs/.local/share/DisplayCAL/storage/Monitor_2_#2_2026-09-04_11-25_180cdm²_D6500_2.2_F-S_XYZLUT+MTX/Monitor_2_#2_2026-09-04_11-25_180cdm²_D6500_2.2_F-S_XYZLUT+MTX.icc",
  -- 150
  -- icc = "/home/chadhs/.local/share/DisplayCAL/storage/Monitor_2_#2_2026-09-04_15-18_150cdm²_D6500_2.2_F-S_XYZLUT+MTX/Monitor_2_#2_2026-09-04_15-18_150cdm²_D6500_2.2_F-S_XYZLUT+MTX.icc",
})
