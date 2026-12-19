-- Change the default Omarchy look'n'feel.

-- Slightly rounded window corners (recommended by the Solarized themes).
hl.config({
  decoration = {
    rounding = 8,
  },
})

-- Thin border (recommended by the Solarized themes; colors come from the theme).
hl.config({
  general = {
    border_size = 1,
  },
})

-- Keep fullscreen games uninterrupted when another window opens or updates on
-- the same workspace. Omarchy's default is 1 (takeover), which strips
-- fullscreen from the active game and can leave XWayland games unmapped.
hl.config({
  misc = {
    on_focus_under_fullscreen = 0,
  },
})

-- Apps that must open on top of (and alongside) full-screen floating windows:
-- Hyprland always renders tiled windows below the floating layer, so a tiled
-- app launched while a floater covers the screen is invisible even when it
-- correctly holds keyboard focus. Floating these puts them in the floating
-- layer, newest on top. Get the class from `hyprctl activewindow`.
-- (Previously lived in a vendored hyprland.lua; that file is stock again.)
o.window("^(chatgpt)$", { float = true })
o.window("^(chatgpt)$", { center = true })
o.window("^(chatgpt)$", { size = { "(monitor_w*0.75)", "(monitor_h*0.85)" } })

-- Apply after Omarchy adds floating titlebars and workspace opacity rules.
-- Espanso's Wayland helper must receive focus to read the modifier keys.
hl.on("config.reloaded", function()
  o.window("^Espanso\\.SyncTool$", {
    float = true,
    size = { 256, 256 },
    -- At zero opacity Hyprland marks it invisible, which can prevent refocus.
    opacity = "0.001 override 0.001 override",
    tag = "-omarchy-titlebar",
    border_size = 0,
    no_shadow = true,
    no_blur = true,
    no_anim = true,
  })
end)

-- Multi-tab apps: SUPER+W closes a tab, not the whole window (mac Cmd+W);
-- see the SUPER+W bind in bindings.lua. The chromium family arrives free via
-- omarchy's upstream tag (default/hypr/apps/browser.lua), which upstream
-- keeps current for new variants; everything else is explicit and
-- greppable. Chromium PWAs deliberately get no tag — a single-purpose
-- window closes whole, like macOS. JetBrains excluded: CTRL+W is "extend
-- selection" there. Windowrule regexes full-match the class (verified: the
-- upstream browser tag does not match PWA classes), so each alternative
-- carries its real-world casing and desktop-app_id prefix — e.g. nautilus
-- is org.gnome.Nautilus on this machine. Thunderbird also uses CTRL+W for
-- message tabs; its last-tab behavior remains Thunderbird's own.
o.window({ tag = "chromium-based-browser" }, { tag = "+multi-tab" })
o.window("((dev\\.zed\\.)?[Zz]ed|code-oss|codium|t3code|(org\\.gnome\\.)?[Nn]autilus|(org\\.kde\\.)?[Dd]olphin|[Tt]hunar|[Nn]emo|[Pp]cmanfm|[Oo]pera|[Aa]rc|(org\\.mozilla\\.)?[Tt]hunderbird)",
  { tag = "+multi-tab" })

-- Confirm-before-quit apps: require a double-tap of SUPER+Q (see bindings.lua)
-- so a stray keypress doesn't wipe out every Chromium profile, T3 Code, or Emacs.
-- Chromium arrives via Omarchy's upstream browser tag (PWAs don't carry it).
-- T3 Code's built-in confirmQuit="hold" only intercepts native Ctrl+Q, not
-- Hyprland's window.close dispatcher used by omarchy-quit-app.
o.window({ tag = "chromium-based-browser" }, { tag = "+confirm-quit" })
o.window("^(com\\.t3tools\\.T3Code|t3code)$", { tag = "+confirm-quit" })
o.window("^[Ee]macs$", { tag = "+confirm-quit" })

-- Self-framed launchers (Battle.net, CurseForge, Epic Games Launcher, Steam)
-- draw their own window controls; append them to Omarchy's o.self_framed_apps
-- before default.hypr.toggles loads hyprbars so Omarchy's floating titlebar
-- skips them (no doubled buttons or top-bar overlap).
local self_framed_launchers = "steam_app_battlenet|[Cc]urse[Ff]orge|EpicGamesLauncher|steam|steamwebhelper"
o.self_framed_apps = o.self_framed_apps
  and ("(" .. o.self_framed_apps .. "|" .. self_framed_launchers .. ")")
  or ("(" .. self_framed_launchers .. ")")

-- https://wiki.hypr.land/Configuring/Basics/Variables/#general
-- hl.config({
--   general = {
--     -- No gaps between windows or borders.
--     gaps_in = 0,
--     gaps_out = 0,
--     border_size = 0,
--
--     -- Change to niri-like side-scrolling layout.
--     layout = "scrolling",
--   },
-- })

-- https://wiki.hypr.land/Configuring/Basics/Variables/#decoration
-- hl.config({
--   decoration = {
--     -- Use round window corners.
--     rounding = 8,
--
--     -- Dim unfocused windows (0.0 = no dim, 1.0 = fully dimmed).
--     dim_inactive = true,
--     dim_strength = 0.15,
--   },
-- })

-- https://wiki.hypr.land/Configuring/Basics/Variables/#animations
-- hl.config({
--   animations = {
--     -- Disable all animations.
--     enabled = false,
--   },
-- })

-- https://wiki.hypr.land/Configuring/Basics/Variables/#layout
-- hl.config({
--   layout = {
--     -- Avoid overly wide single-window layouts on wide screens.
--     single_window_aspect_ratio = { 1, 1 },
--   },
-- })

-- https://wiki.hypr.land/Configuring/Layouts/Scrolling-Layout/
-- hl.config({
--   scrolling = {
--     -- See only one column per screen instead of two.
--     column_width = 0.97,
--   },
-- })

-- Opt another application in to Omarchy's standard transparency.
-- Find its class with: hyprctl clients
-- o.transparent_window("my-app")
-- o.transparent_window("my-app", "0.9 0.85") -- Custom active/inactive opacity.
