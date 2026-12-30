-- Keep only your personal keybinding overrides here. Use o.bind for additions
-- and o.rebind for replacements; hl.unbind disables a key without replacing it.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable all preinstalled app/webapp bindings, set:
--   omarchy_preinstalled_bindings = false

-- Add a new binding.
-- o.bind("SUPER + SHIFT + R", "SSH", "alacritty -e ssh your-server")

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Ask for animated mode, then run the normal lock command for its lock hooks and fallback.
o.bind("SUPER + ALT + CTRL + L", "Lock with screensaver", "omarchy-shell -q lock lockWithScreensaver; omarchy-system-lock")

-- The stock volume shortcuts also run on release. Play feedback in separate
-- press-only bindings so a tap plays one pop and held keys still repeat.
local volume_feedback = "pw-play --media-role=Notification --latency=20ms /usr/share/sounds/freedesktop/stereo/audio-volume-change.oga"
o.bind("XF86AudioRaiseVolume", nil, volume_feedback, { locked = true, repeating = true })
o.bind("XF86AudioLowerVolume", nil, volume_feedback, { locked = true, repeating = true })

-- Vicinae: Alfred-style app/file/web search. SUPER+SPACE was the Omarchy
-- root menu; SUPER+ALT+SPACE opens the stock Apps grid. The bar's Omarchy
-- menu button and SUPER+ESCAPE (system menu) are unchanged. Plain
-- `vicinae toggle` talks to the running server — do not wrap with
-- `{ launch = ... }` (that starts a second uwsm instance).
o.rebind("SUPER + SPACE", "Vicinae", "vicinae toggle")

o.rebind("SUPER + ALT + SPACE", "Omarchy menu", "omarchy-menu toggle")
o.bind("CTRL + ALT + SPACE", "Toggle OmaCal dropdown", "omarchy-shell shell toggle omacal.upcoming {}")

hl.layer_rule({ match = { namespace = "vicinae" }, no_anim = true })

-- Logitech MX Keys examples:
-- o.bind("SUPER + SHIFT + S", nil, "omarchy-capture-screenshot")
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, "omarchy-shell shell toggle omarchy.emojis")

-- Mac-style text editing shortcuts.
-- Same injection approach as Omarchy's built-in universal copy/paste
-- (default/hypr/bindings/clipboard.lua): send the real chord to the focused
-- surface via send_key_state. See https://github.com/hyprwm/Hyprland/discussions/14099
local function send_shortcut_once(mods, key)
  return function()
    hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "down" }))

    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "up" }))
    end, { timeout = 50, type = "oneshot" })
  end
end

-- Voxtype click-to-toggle on F9 (mouse button):
-- - In T3 Code: uses Voxtype when f9_use_t3_builtin is false, or forwards F9
--   to T3's built-in voice when true.
-- - In World of Warcraft (Retail, Classic, Era, Forever, etc.): runs the wow
--   profile in --file mode so Voxtype never writes a regular clipboard entry;
--   voxtype-wow-chat formats the spoken channel ("raid chat, ...") and copies
--   it via wl-copy --sensitive so Omarchy's clipboard history ignores it. The
--   clipboard is blanked first so the chat macro cannot send something old. A
--   blank, not wl-copy --clear: Omarchy can restore the last copy when the
--   clipboard goes empty. Marked sensitive to stay out of clipboard history.
-- - Everywhere else: runs `voxtype record toggle` (paste mode with clipboard
--   restore). If the live clipboard carries x-kde-passwordManagerHint (such as
--   the last WoW chat line or a copied password), clear it first so Voxtype's
--   restore_clipboard cannot strip the hint and leak it into clipboard history.
local f9_use_t3_builtin = false -- set true to let T3 Code's built-in voice handle F9

local function active_window_is_t3(window)
  return window ~= nil and (window.class or "") == "com.t3tools.T3Code"
end

local function active_window_is_wow(window)
  if not window then
    return false
  end
  local class = (window.class or ""):lower()
  local title = (window.title or ""):lower()
  return class:match("^wow.*%.exe$") ~= nil
    or title == "world of warcraft"
    or (title:find("world of warcraft", 1, true) ~= nil and class:find("gamescope", 1, true) ~= nil)
end

hl.unbind("F9")
o.bind("F9", "Toggle dictation", function()
  local window = hl.get_active_window()
  if f9_use_t3_builtin and active_window_is_t3(window) then
    send_shortcut_once("", "F9")()
  elseif active_window_is_wow(window) then
    hl.exec_cmd("printf ' ' | wl-copy --sensitive; voxtype record toggle --file=\"${XDG_RUNTIME_DIR:-/tmp}/voxtype-wow-chat.last\" --profile wow")
  else
    hl.exec_cmd("if timeout 0.5s wl-paste --list-types 2>/dev/null | grep -qx 'x-kde-passwordManagerHint'; then wl-copy --clear; fi; voxtype record toggle")
  end
end)

-- Read a window rule tag off the active window (e.g. "terminal" from
-- default/hypr/apps/terminals.lua, "multi-tab" from omarchy/hypr/looknfeel.lua)
-- so there's one definition per app class, not per binding. Windowrule tags
-- arrive with a trailing "*"; strip before comparing.
local function window_has_tag(name)
  local window = hl.get_active_window()
  if not window then
    return false
  end

  for _, tag in ipairs(window.tags or {}) do
    if tag:gsub("%*$", "") == name then
      return true
    end
  end

  return false
end

local function active_window_is_terminal()
  return window_has_tag("terminal")
end

local function unless_terminal(send)
  return function()
    if not active_window_is_terminal() then
      send()
    end
  end
end

-- Select all (mac Cmd+A) is supplied by Omarchy 4.5.

-- Undo/redo (mac Cmd+Z / Cmd+Shift+Z). No-op in terminals so the injected
-- CTRL+Z can't suspend a running shell job.
o.bind("SUPER + Z", "Universal undo", unless_terminal(send_shortcut_once("CTRL", "Z")))
o.bind("SUPER + SHIFT + Z", "Universal redo", unless_terminal(send_shortcut_once("CTRL + SHIFT", "Z")))

-- Word movement (mac Option+Arrow -> CTRL+Arrow).
o.bind("ALT + LEFT", "Move cursor one word left", send_shortcut_once("CTRL", "LEFT"))
o.bind("ALT + RIGHT", "Move cursor one word right", send_shortcut_once("CTRL", "RIGHT"))

-- Scroll one page in the focused app.
o.bind("ALT + UP", "Page up", send_shortcut_once("", "Page_Up"))
o.bind("ALT + DOWN", "Page down", send_shortcut_once("", "Page_Down"))

-- Word selection (mac Option+Shift+Arrow -> CTRL+SHIFT+Arrow).
o.bind("ALT + SHIFT + LEFT", "Select one word left", send_shortcut_once("CTRL + SHIFT", "LEFT"))
o.bind("ALT + SHIFT + RIGHT", "Select one word right", send_shortcut_once("CTRL + SHIFT", "RIGHT"))

-- Word deletion (mac Option+Backspace -> CTRL+Backspace). In terminals,
-- replay the raw chord instead: readline's Meta-Backspace is
-- backward-kill-word, while CTRL+BACKSPACE only deletes one char there.
o.bind("ALT + BACKSPACE", "Delete previous word", function()
  if active_window_is_terminal() then
    send_shortcut_once("ALT", "BACKSPACE")()
  else
    send_shortcut_once("CTRL", "BACKSPACE")()
  end
end)

-- Delete next word (mac fn+Option+Delete -> CTRL+Delete). In terminals,
-- replay the raw chord (forward-kill-word is a readline M- binding).
o.bind("ALT + DELETE", "Delete next word", function()
  if active_window_is_terminal() then
    send_shortcut_once("ALT", "DELETE")()
  else
    send_shortcut_once("CTRL", "DELETE")()
  end
end)

-- Line/document navigation (mac Cmd+Arrow) replaces Omarchy's window focus.
-- Window focus uses CTRL+ALT+SHIFT+Arrows below.

o.rebind("SUPER + LEFT", "Cursor to line start", send_shortcut_once("", "HOME"))
o.rebind("SUPER + RIGHT", "Cursor to line end", send_shortcut_once("", "END"))
o.rebind("SUPER + UP", "Cursor to document start", send_shortcut_once("CTRL", "HOME"))
o.rebind("SUPER + DOWN", "Cursor to document end", send_shortcut_once("CTRL", "END"))

-- Selection (mac Cmd+Shift+Arrow) replaces Omarchy's window swaps.
-- Swaps use SUPER+CTRL+SHIFT+Arrows below.

o.rebind("SUPER + SHIFT + LEFT", "Select to line start", send_shortcut_once("SHIFT", "HOME"))
o.rebind("SUPER + SHIFT + RIGHT", "Select to line end", send_shortcut_once("SHIFT", "END"))
o.rebind("SUPER + SHIFT + UP", "Select to document start", send_shortcut_once("CTRL + SHIFT", "HOME"))
o.rebind("SUPER + SHIFT + DOWN", "Select to document end", send_shortcut_once("CTRL + SHIFT", "END"))

-- Window focus (relocated twice over: was SUPER+Arrow, then SUPER+ALT+Arrow —
-- SUPER+Arrow is now text nav and SUPER+ALT+Arrow is the Moom nudge below).
o.bind("CTRL + ALT + SHIFT + LEFT", "Focus on left window", hl.dsp.focus({ direction = "l" }))
o.bind("CTRL + ALT + SHIFT + RIGHT", "Focus on right window", hl.dsp.focus({ direction = "r" }))
o.bind("CTRL + ALT + SHIFT + UP", "Focus on above window", hl.dsp.focus({ direction = "u" }))
o.bind("CTRL + ALT + SHIFT + DOWN", "Focus on below window", hl.dsp.focus({ direction = "d" }))

-- Moom-style window management (see omarchy/docs/moom-omarchy-plan.md in the
-- dotfiles repo).
-- Active Plan A floats windows and places them on the literal grid.
-- Optional Plan B resizes tiled splits; see moom.conf.
local function moom(action)
  return "omarchy-moom " .. action
end

-- Remove Show time using its original modifier spelling. The layout-cycle
-- rebind below uses SUPER+ALT+CTRL+T; unbinding that spelling alone does not
-- remove the stock SUPER+CTRL+ALT+T handler on this Hyprland version.
hl.unbind("SUPER + CTRL + ALT + T")

-- Fractions: literal grid placement in active Plan A. Narrow panels and
-- three-quarter placement replace stock workspace moves and battery display.
o.bind("SUPER + CTRL + ALT + LEFT", "Moom: half width", moom("half-left"))
o.bind("SUPER + CTRL + ALT + RIGHT", "Moom: half width", moom("half-right"))
o.bind("SUPER + CTRL + ALT + UP", "Moom: top half", moom("half-top"))
o.bind("SUPER + CTRL + ALT + DOWN", "Moom: bottom half", moom("half-bottom"))
o.rebind("SUPER + SHIFT + ALT + LEFT", "Moom: narrow left panel", moom("narrow-left"))
o.rebind("SUPER + SHIFT + ALT + RIGHT", "Moom: narrow right panel", moom("narrow-right"))
o.bind("SUPER + SHIFT + CTRL + ALT + LEFT", "Moom: wide left panel", moom("wide-left"))
o.bind("SUPER + SHIFT + CTRL + ALT + RIGHT", "Moom: wide right panel", moom("wide-right"))
o.bind("SUPER + CTRL + ALT + M", "Moom: center two-thirds", moom("center"))
o.rebind("SUPER + CTRL + ALT + B", "Moom: left three-quarters", moom("threequarter"))
o.rebind("SUPER + CTRL + ALT + F", "Moom: fill", moom("fill"))

-- Placement keys (float-first on tiled windows).
o.bind("SUPER + ALT + Q", "Moom: corner top left", moom("corner-tl"))
o.bind("SUPER + ALT + W", "Moom: corner top right", moom("corner-tr"))
o.bind("SUPER + ALT + Z", "Moom: corner bottom left", moom("corner-bl"))
o.bind("SUPER + ALT + X", "Moom: corner bottom right", moom("corner-br"))
o.bind("SUPER + CTRL + ALT + Q", "Moom: quarter top left", moom("quarter-tl"))
o.rebind("SUPER + CTRL + ALT + W", "Moom: quarter top right", moom("quarter-tr"))
o.rebind("SUPER + CTRL + ALT + Z", "Moom: quarter bottom left", moom("quarter-bl"))
o.bind("SUPER + CTRL + ALT + X", "Moom: quarter bottom right", moom("quarter-br"))

-- Window swap (relocated twice over: was SUPER+SHIFT+Arrow, now
-- SUPER+CTRL+SHIFT+Arrow — SUPER+SHIFT+Arrow is text selection and the last
-- free arrow chord is spent here). Move-into-group (ceded to Moom nudges in
-- stock Omarchy) is currently unbound; if ever missed its fallback chord is
-- SUPER+CTRL+SHIFT+ALT+UP/DOWN (still free):
--   o.bind("SUPER + CTRL + SHIFT + ALT + UP", "Move window into group above", hl.dsp.window.move({ into_group = "u" }))
o.rebind("SUPER + SHIFT + CTRL + LEFT", "Swap window to the left", hl.dsp.window.swap({ direction = "l" }))
o.rebind("SUPER + SHIFT + CTRL + RIGHT", "Swap window to the right", hl.dsp.window.swap({ direction = "r" }))
o.rebind("SUPER + SHIFT + CTRL + UP", "Swap window up", hl.dsp.window.swap({ direction = "u" }))
o.rebind("SUPER + SHIFT + CTRL + DOWN", "Swap window down", hl.dsp.window.swap({ direction = "d" }))

-- Cede Omarchy's move-into-group chords to Moom nudges. Grouping itself is
-- untouched: SUPER+G toggles, SUPER+ALT+G moves out, SUPER+ALT+TAB cycles,
-- SUPER+CTRL+Arrows moves grouped focus.

-- Nudges (floating only, confined to display).
o.rebind("SUPER + ALT + LEFT", "Moom: nudge left", moom("nudge-left"), { repeating = true })
o.rebind("SUPER + ALT + RIGHT", "Moom: nudge right", moom("nudge-right"), { repeating = true })
o.rebind("SUPER + ALT + UP", "Moom: nudge up", moom("nudge-up"), { repeating = true })
o.rebind("SUPER + ALT + DOWN", "Moom: nudge down", moom("nudge-down"), { repeating = true })

-- Reset all tiled windows on the active workspace to even dwindle splits.
-- No built-in reset dispatcher exists; dwindle's `splitratio 1 exact`
-- layout message re-centers the split containing the focused window, so
-- focusing each tiled window in turn evens out every internal split.
local function reset_tiled_sizes()
  local active = hl.get_active_workspace()
  if not active then
    return
  end

  local tiled = {}
  for _, w in ipairs(hl.get_windows({ floating = false })) do
    if w.workspace and w.workspace.id == active.id then
      table.insert(tiled, w)
    end
  end

  local orig = hl.get_active_window()
  for _, w in ipairs(tiled) do
    hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
    hl.dispatch(hl.dsp.layout("splitratio 1 exact"))
  end
  if orig then
    hl.dispatch(hl.dsp.focus({ window = "address:" .. orig.address }))
  end
end

-- Resize mode (submap). Every arrow chord in the global map is spent, so
-- resizing lives in a mode: SUPER+ALT+R enters, arrows resize (arrow = what
-- the window does: wider/narrower/taller/shorter), SHIFT fine / CTRL coarse,
-- 0 resets splits, ESCAPE or RETURN exits. The mode is bannered with the
-- Omarchy shell OSD (theme-styled; duration 0 = stays open until closed by
-- the exit binds). Stock Omarchy's SUPER+MINUS/EQUAL resize family is
-- untouched and still works without entering the mode.
local function show_resize_osd()
  -- Single-quoted shell arg: no quotes in the JSON, safe as-is.
  hl.exec_cmd("omarchy-shell -q osd show '{\"icon\":\"keyboard\",\"message\":\"Resize: ←→↑↓ Reset: 0\",\"duration\":\"0\"}'")
end

local function exit_resize_mode()
  hl.exec_cmd("omarchy-shell -q osd close")
  hl.dispatch(hl.dsp.submap("reset"))
end

-- A reload while in the mode leaves a stale open-ended banner; sweep it up.
hl.exec_cmd("omarchy-shell -q osd close")

o.bind("SUPER + ALT + R", "Resize mode", function()
  hl.dispatch(hl.dsp.submap("resize"))
  show_resize_osd()
end)

-- Global reset, reachable without entering the mode.
o.bind("SUPER + ALT + 0", "Reset tiled window sizes", reset_tiled_sizes)

-- Use evdev XKB keycodes for arrows and Return. On Hyprland 0.56.2,
-- the screenshot selector's named-key unbinds also remove matching binds
-- in other submaps. Keycodes keep resize binds distinct from those names.
-- RIGHT=114, LEFT=113, DOWN=116, UP=111, RETURN=36.
local resize_bind_list = {}
for _, tier in ipairs({
  { prefix = "", step = 100 },
  { prefix = "SHIFT + ", step = 25 },
  { prefix = "CTRL + ", step = 300 },
}) do
  for _, dir in ipairs({
    { key = "code:114", dx = 1, dy = 0, desc = "Expand width" },
    { key = "code:113", dx = -1, dy = 0, desc = "Shrink width" },
    { key = "code:116", dx = 0, dy = 1, desc = "Expand height" },
    { key = "code:111", dx = 0, dy = -1, desc = "Shrink height" },
  }) do
    table.insert(resize_bind_list, {
      keys = tier.prefix .. dir.key,
      desc = dir.desc,
      repeating = true,
      dispatcher = hl.dsp.window.resize({ x = dir.dx * tier.step, y = dir.dy * tier.step, relative = true }),
    })
  end
end
for _, mode_bind in ipairs({
  { keys = "0", desc = "Reset tiled window sizes", dispatcher = reset_tiled_sizes },
  { keys = "ESCAPE", desc = "Exit resize mode", dispatcher = exit_resize_mode },
  { keys = "code:36", desc = "Exit resize mode", dispatcher = exit_resize_mode },
}) do
  table.insert(resize_bind_list, mode_bind)
end

-- Register once per config load; no runtime removal of potentially stale
-- handles. The former watchdog counted handles, not surviving bindings.
hl.define_submap("resize", function()
  for _, spec in ipairs(resize_bind_list) do
    hl.bind(spec.keys, spec.dispatcher, { description = spec.desc, repeating = spec.repeating })
  end
end)

-- Send focused window to prev/next monitor (wraps around).
o.bind("CTRL + ALT + LEFT", "Moom: previous display", moom("display-prev"))
o.bind("CTRL + ALT + RIGHT", "Moom: next display", moom("display-next"))

-- Revert last Moom action for the focused window (replaces reminders).
o.rebind("SUPER + CTRL + ALT + R", "Moom: revert", moom("revert"))

-- New tab (mac Cmd+T): terminals get CTRL+SHIFT+T (ghostty's new_tab),
-- GUI apps get CTRL+T (chromium etc.). Relocates Omarchy's toggle
-- floating/tiling, now on SUPER+ALT+T below.
o.rebind("SUPER + T", "New tab", function()
  if active_window_is_terminal() then
    send_shortcut_once("CTRL + SHIFT", "T")()
  else
    send_shortcut_once("CTRL", "T")()
  end
end)

-- Address/search bar (mac Cmd+L): inject CTRL+L, which Chromium and most
-- GUI apps handle. No-op in terminals so the injected CTRL+L can't clear
-- a running shell. Relocates Omarchy's workspace-layout toggle to
-- SUPER+ALT+CTRL+T.
o.rebind("SUPER + L", "Address / search bar", unless_terminal(send_shortcut_once("CTRL", "L")))
o.rebind("SUPER + ALT + CTRL + T", "Cycle workspace layout", "omarchy-hyprland-workspace-layout-toggle")

-- New window (mac Cmd+N): terminals get nothing (CTRL+N is meaningless
-- there), GUI apps get CTRL+N (chromium new window, new doc elsewhere).
o.bind("SUPER + N", "New window", unless_terminal(send_shortcut_once("CTRL", "N")))

-- Find (mac Cmd+F): inject CTRL+F. No-op in terminals so the injected
-- CTRL+F can't become readline forward-char. Exclusive fullscreen moves
-- to SUPER+CTRL+SHIFT+F; maximize stays on SUPER+ALT+F, tiled/client
-- fullscreen on SUPER+CTRL+F.
o.rebind("SUPER + F", "Find", unless_terminal(send_shortcut_once("CTRL", "F")))
o.bind("SUPER + CTRL + SHIFT + F", "Full screen", hl.dsp.window.fullscreen({ mode = "fullscreen" }))

-- Reload (mac Cmd+R): inject CTRL+R. No-op in terminals so the injected
-- CTRL+R can't become reverse-i-search.
o.bind("SUPER + R", "Reload", unless_terminal(send_shortcut_once("CTRL", "R")))

-- Tab navigation (mac Cmd+{ / Cmd+}): previous/next tab in chromium,
-- ghostty, and most GUI apps. Injects the universal ctrl+shift+tab /
-- ctrl+tab chords, which keep working directly too. Binds must use the
-- unshifted keysym (bracketleft, not braceleft): Hyprland resolves the
-- pressed key against a mod-free xkb state, so braceleft never matches.
hl.unbind("SUPER + SHIFT + BRACELEFT")
hl.unbind("SUPER + SHIFT + BRACERIGHT")
o.bind("SUPER + SHIFT + BRACKETLEFT", "Previous tab", send_shortcut_once("CTRL + SHIFT", "TAB"))
o.bind("SUPER + SHIFT + BRACKETRIGHT", "Next tab", send_shortcut_once("CTRL", "TAB"))

-- Toggle window floating/tiling (relocated from SUPER+T).
o.bind("SUPER + ALT + T", "Toggle window floating/tiling", hl.dsp.window.float({ action = "toggle" }))

-- Mac-style Cmd+W uses Ghostty's native close-tab chord and Ctrl+W in
-- other tabbed apps. In other terminals it closes the active window.
o.rebind("SUPER + W", "Close tab / window", function()
  local window = hl.get_active_window()
  if active_window_is_terminal()
      and window
      and (window.class == "com.mitchellh.ghostty" or window.initial_title == "Ghostty") then
    send_shortcut_once("CTRL + SHIFT", "W")()
  elseif window_has_tag("multi-tab") then
    send_shortcut_once("CTRL", "W")()
  else
    hl.dispatch(hl.dsp.window.close())
  end
end)

-- Mac-style Cmd+Q: quit the whole app by closing every window of its class.
-- Universal — no injected chords, so apps that ignore CTRL+Q (omawrite,
-- claude, omacalc) still quit. On a terminal this closes all terminal windows.
-- Apps tagged "confirm-quit" (see looknfeel.lua: Chromium, T3 Code, Emacs) require
-- a second SUPER+Q press within the timeout window so fast-typing slips don't
-- wipe out every browser profile, active T3 Code session, or Emacs session.
local QUIT_CONFIRM_MS = 1500
local pending_quit_class = nil
local pending_quit_token = 0

local function quit_confirm_label(window)
  if window_has_tag("chromium-based-browser") then
    return "Chromium"
  end
  local class = window.class or window.initial_class or window.initialClass or "app"
  if class == "com.t3tools.T3Code" or class == "t3code" then
    return "T3 Code"
  end
  if class == "emacs" or class == "Emacs" then
    return "Emacs"
  end
  return class:gsub("[^%w%s%._%-]", "")
end

o.rebind("SUPER + Q", "Quit app", function()
  local window = hl.get_active_window()
  if not window then
    return
  end

  if not window_has_tag("confirm-quit") then
    if pending_quit_class ~= nil then
      pending_quit_class = nil
      pending_quit_token = pending_quit_token + 1
      hl.exec_cmd("omarchy-shell -q osd close")
    end
    hl.exec_cmd("omarchy-quit-app")
    return
  end

  local class = window.class or window.initial_class or window.initialClass or ""
  if pending_quit_class == class then
    pending_quit_class = nil
    pending_quit_token = pending_quit_token + 1
    hl.exec_cmd("omarchy-shell -q osd close")
    hl.exec_cmd("omarchy-quit-app")
    return
  end

  pending_quit_class = class
  pending_quit_token = pending_quit_token + 1
  local token = pending_quit_token
  local label = quit_confirm_label(window)

  -- label is sanitized to safe ASCII chars, so single-quoted JSON is safe.
  hl.exec_cmd(string.format(
    "omarchy-shell -q osd show '{\"icon\":\"keyboard\",\"message\":\"Press Super+Q again to quit %s\",\"duration\":\"%d\"}'",
    label,
    QUIT_CONFIRM_MS
  ))

  hl.timer(function()
    if pending_quit_token == token then
      pending_quit_class = nil
      hl.exec_cmd("omarchy-shell -q osd close")
    end
  end, { timeout = QUIT_CONFIRM_MS, type = "oneshot" })
end)

-- Screenshot shortcuts (mac-ish chords). All three open the capture menu for
-- now; mode-specific binds kept tripping over capture quirks (silent exits
-- with stale slurp pickers, clipboard not landing). Revisit later.
o.bind("CTRL + SUPER + SHIFT + 3", "Screenshot: capture menu", "omarchy-menu toggle trigger.capture")
o.bind("CTRL + SUPER + SHIFT + 4", "Screenshot: capture menu", "omarchy-menu toggle trigger.capture")
o.bind("CTRL + SUPER + SHIFT + 5", "Screenshot: capture menu", "omarchy-menu toggle trigger.capture")

-- 1Password Quick Access: popup whose search box is focused on open.
-- Replaces monitor scaling down (never used; scaling up remains on SUPER+/).
o.rebind("SUPER + ALT + SLASH", "1Password Quick Access", "1password --quick-access")

-- Clipboard history (same command as the default SUPER+CTRL+V bind).
o.bind("SUPER + ALT + C", "Clipboard manager", "omarchy-shell shell toggle omarchy.clipboard")

-- Minimize sits one missed modifier away from SUPER+ALT+M (Blip) and
-- SUPER+CTRL+M (mail: move to folder). The titlebar "-" button still minimizes.
hl.unbind("SUPER + M")

-- Blip: toggle the bar dropdown panel for quick iMessage replies.
o.bind("SUPER + ALT + M", "Blip", "omarchy-shell shell toggle nixfred.blip")

-- Switchboard: full-screen live window overview (also on 3-finger swipe up,
-- see input.lua). Bound by keycode (SUPER+SHIFT+backslash) per the plugin's
-- recommendation; unbound in stock Omarchy.
o.bind("SUPER + SHIFT + code:51", "Switchboard: window overview", "omarchy-shell -q switchboard toggle")

-- Left Ctrl+arrows mirror workspace swipes and Switchboard gestures.
-- Hyprland 0.56 treats CTRL as either side. Check the physical keysym and
-- pass right-Ctrl chords through to the app, preserving normal text navigation.
local function with_left_ctrl(action)
  return function()
    if not hl.is_key_down("Control_L") then
      return { pass_event = true }
    end
    action()
  end
end

o.bind("CTRL + LEFT", "Left Ctrl: previous workspace", with_left_ctrl(function()
  hl.dispatch(hl.dsp.focus({ workspace = "m-1" }))
end))
o.bind("CTRL + RIGHT", "Left Ctrl: next workspace", with_left_ctrl(function()
  hl.dispatch(hl.dsp.focus({ workspace = "m+1" }))
end))
o.bind("CTRL + UP", "Left Ctrl: Switchboard overview", with_left_ctrl(function()
  hl.exec_cmd("omarchy-shell -q switchboard toggle")
end))
o.bind("CTRL + DOWN", "Left Ctrl: dismiss Switchboard", with_left_ctrl(function()
  hl.exec_cmd("omarchy-shell -q switchboard close")
end))

-- WoW's third action bar uses Ctrl+1 through Ctrl+=. Translate the Super
-- number row while WoW has focus and run the stock desktop action otherwise.
local function bind_wow_action_bar(code, description, desktop_action)
  local key = "code:" .. code

  o.rebind("SUPER + " .. key, description .. " / WoW action bar", function()
    local window = hl.get_active_window()
    if window and window.class == "steam_app_battlenet" and window.initial_title == "World of Warcraft" then
      -- Wine on XWayland needs Ctrl key events as well as the modifier mask.
      hl.dispatch(hl.dsp.send_key_state({ mods = "", key = "Control_L", state = "down" }))
      hl.dispatch(hl.dsp.send_key_state({ mods = "CTRL", key = key, state = "down" }))
      hl.dispatch(hl.dsp.send_key_state({ mods = "CTRL", key = key, state = "up" }))
      hl.dispatch(hl.dsp.send_key_state({ mods = "CTRL", key = "Control_L", state = "up" }))
    else
      hl.dispatch(desktop_action)
    end
  end)
end

for slot = 1, 10 do
  bind_wow_action_bar(slot + 9, "Switch to workspace " .. slot, o.workspaces.focus(slot))
end
bind_wow_action_bar(20, "Expand window left", hl.dsp.window.resize({ x = -100, y = 0, relative = true }))
bind_wow_action_bar(21, "Shrink window left", hl.dsp.window.resize({ x = 100, y = 0, relative = true }))

-- Switcharoo: MRU grid window switcher (io.github.gabrielvincent.switcharoo).
-- Replaces both Omarchy's stock workspace-local ALT+TAB cycling and the
-- retired altswitch fork (which previously held SUPER+TAB; still in git
-- history under omarchy/plugins/io.github.pablo-merino.altswitch/).
-- The plugin's release-watch and commit path are patched locally (see
-- omarchy/plugins/patches/switcharoo-local.patch): commit-on-release watches
-- the Super keys (without it SUPER+TAB would open the grid but never commit
-- on release), and commits run omarchy-window-raise-front so a committed
-- tiled window covered by a floater is floated in place and raised. Removal, if ever needed:
--   1. delete this block
--   2. omarchy plugin remove io.github.gabrielvincent.switcharoo --yes
-- The "Switcharoo switcher" description acts as a sentinel: the plugin checks
-- for it in `hyprctl binds` to detect that the binding is installed.
o.rebind("ALT + TAB", "Switcharoo switcher", hl.dsp.global("omarchy-switcharoo:next"), { repeating = true })

o.rebind("ALT + SHIFT + TAB", "Switcharoo switcher", hl.dsp.global("omarchy-switcharoo:previous"), { repeating = true })

o.rebind("ALT + GRAVE", "Switcharoo switcher", hl.dsp.global("omarchy-switcharoo:previous"), { repeating = true })

hl.layer_rule({ match = { namespace = "omarchy-switcharoo" }, no_anim = true })

-- SUPER+TAB / SUPER+SHIFT+TAB (mac Cmd+Tab muscle memory) share ALT+TAB's
-- global shortcuts. These chords no longer switch workspaces: use SUPER+1..0,
-- scroll, or gestures.
o.rebind("SUPER + TAB", "Switcharoo switcher", hl.dsp.global("omarchy-switcharoo:next"), { repeating = true })
o.rebind("SUPER + SHIFT + TAB", "Switcharoo switcher", hl.dsp.global("omarchy-switcharoo:previous"), { repeating = true })

-- Hide Others (macOS Cmd+Opt+H): hide all windows of other apps to
-- special:minimized while recording their workspace and geometry so
-- Switcharoo (SUPER+TAB) restores the app back into place.
o.bind("SUPER + ALT + H", "Hide other applications", "omarchy-hide-others")

-- SUPER+RETURN (macOS muscle memory):
--   - Emacs / Ghostty: toggle edge-to-edge fullscreen
--   - Slack / Discord: send CTRL+RETURN (macOS Cmd+Enter submit)
--   - Everything else: keep Omarchy's default Terminal launcher
local launch_terminal = o.launch_terminal()
o.rebind("SUPER + RETURN", "Terminal / Fullscreen / Send", function()
  local window = hl.get_active_window()
  local class = window and (window.class or window.initial_class or window.initialClass or "") or ""
  local lower = class:lower()

  if lower == "emacs" or lower == "com.mitchellh.ghostty" or lower == "ghostty" then
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen" }))
  elseif lower == "slack" or lower == "discord" or lower == "vesktop" or lower:match("^chrome%-discord%.com__") then
    send_shortcut_once("CTRL", "RETURN")()
  else
    launch_terminal()
  end
end)

-- Mouse chords (mac-style). Window drag lives on SUPER+ALT+click —
-- intentionally not on SUPER+click, so muscle-memory Super+clicks can't
-- drag windows around. Chromium ignores Meta+click on Linux/Wayland
-- (only Ctrl+click opens background tabs; middle-click also works), and
-- Hyprland can't inject mouse buttons, so Super+click is deliberately
-- left unbound: the button reaches the client as usual (e.g. VS Code
-- go-to-definition). SUPER+right-click resize is untouched.
hl.unbind("SUPER + mouse:272")
o.bind("SUPER + ALT + mouse:272", "Move window", hl.dsp.window.drag(), { mouse = true })

-- Mail commands for Thunderbird and Sealwax.
-- The mail apps receive command chords, never plain letters in editable fields.
-- Sealwax's chords are extra keys set in ~/.config/sealwax/keys.toml.
local function mail_shortcut(chords)
  return function()
    local window = hl.get_active_window()
    local chord = window and chords[window.class]
    if not chord then
      return
    end
    hl.dispatch(hl.dsp.send_key_state({ mods = chord.mods, key = chord.key, state = "down" }))
    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = chord.mods, key = chord.key, state = "up" }))
    end, { timeout = 50, type = "oneshot" })
  end
end

o.bind("SUPER + E", "Mail: archive", mail_shortcut({
  ["org.mozilla.Thunderbird"] = { mods = "CTRL + ALT + SHIFT", key = "E" },
  ["io.github.pixdevsapps.Sealwax"] = { mods = "CTRL + ALT + SHIFT", key = "E" },
}))
o.bind("SUPER + CTRL + M", "Mail: move to folder", mail_shortcut({
  ["org.mozilla.Thunderbird"] = { mods = "CTRL + SHIFT", key = "N" },
  ["io.github.pixdevsapps.Sealwax"] = { mods = "CTRL + ALT + SHIFT", key = "M" },
}))
