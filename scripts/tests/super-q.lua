-- Run with Lua from the repo root. Exercises the Super+Q double-tap guard
-- across both desktop and laptop profiles without touching any windows.
local function noop() end
local window, cmds, timers, quit_binding

o = {
  bind = noop,
  rebind = function(chord, _, handler)
    if chord == "SUPER + Q" then quit_binding = handler end
  end,
  workspaces = { focus = noop },
  launch_terminal = function() return noop end,
}

hl = {
  define_submap = noop,
  layer_rule = noop,
  unbind = noop,
  get_active_window = function() return window end,
  exec_cmd = function(cmd) table.insert(cmds, cmd) end,
  timer = function(callback, opts) table.insert(timers, { callback = callback, opts = opts }) end,
  dispatch = noop,
  dsp = {
    global = noop,
    focus = noop,
    submap = noop,
    window = {
      drag = noop, float = noop, fullscreen = noop, move = noop, resize = noop, swap = noop, close = noop,
    },
    send_key_state = noop,
  },
}

local function reset()
  cmds = {}
  timers = {}
end

local function assert_cmds(label, expected)
  assert(#cmds == #expected, label .. ": expected " .. #expected .. " cmds, got " .. #cmds .. " (" .. table.concat(cmds, " | ") .. ")")
  for i, want in ipairs(expected) do
    assert(cmds[i] == want, label .. " cmd[" .. i .. "]: expected " .. want .. ", got " .. cmds[i])
  end
end

for _, path in ipairs({ "omarchy/hypr/bindings.lua", "omarchy/hypr/laptop/bindings.lua" }) do
  quit_binding = nil
  reset()
  dofile(path)
  assert(type(quit_binding) == "function", "missing Super+Q function in " .. path)

  -- Unguarded app quits immediately on first press.
  reset()
  window = { class = "org.gnome.Calculator", tags = {} }
  quit_binding()
  assert_cmds(path .. " unguarded", { "omarchy-quit-app" })

  -- Guarded Chromium: first press arms + shows OSD; second press quits.
  reset()
  window = { class = "chromium", tags = { "chromium-based-browser*", "confirm-quit*" } }
  quit_binding()
  assert_cmds(path .. " chromium first tap", {
    "omarchy-shell -q osd show '{\"icon\":\"keyboard\",\"message\":\"Press Super+Q again to quit Chromium\",\"duration\":\"1500\"}'",
  })
  assert(#timers == 1 and timers[1].opts.timeout == 1500, path .. ": expected 1500ms oneshot timer")

  cmds = {}
  quit_binding()
  assert_cmds(path .. " chromium second tap", {
    "omarchy-shell -q osd close",
    "omarchy-quit-app",
  })

  -- Stale timer after second tap must not close a new OSD or break state.
  cmds = {}
  timers[1].callback()
  assert_cmds(path .. " stale timer", {})

  -- Guarded T3 Code: first press arms, timer expiry clears pending state,
  -- next press arms again instead of quitting.
  reset()
  window = { class = "com.t3tools.T3Code", tags = { "confirm-quit*" } }
  quit_binding()
  assert_cmds(path .. " t3 first tap", {
    "omarchy-shell -q osd show '{\"icon\":\"keyboard\",\"message\":\"Press Super+Q again to quit T3 Code\",\"duration\":\"1500\"}'",
  })
  cmds = {}
  timers[1].callback()
  assert_cmds(path .. " t3 timeout", { "omarchy-shell -q osd close" })

  reset()
  quit_binding()
  assert_cmds(path .. " t3 after timeout", {
    "omarchy-shell -q osd show '{\"icon\":\"keyboard\",\"message\":\"Press Super+Q again to quit T3 Code\",\"duration\":\"1500\"}'",
  })

  -- Switching to another guarded app mid-window must arm the new app, not quit it.
  cmds = {}
  window = { class = "chromium", tags = { "chromium-based-browser*", "confirm-quit*" } }
  quit_binding()
  assert_cmds(path .. " switch guarded app", {
    "omarchy-shell -q osd show '{\"icon\":\"keyboard\",\"message\":\"Press Super+Q again to quit Chromium\",\"duration\":\"1500\"}'",
  })

  -- Switching to an unguarded app clears the OSD and quits immediately.
  cmds = {}
  window = { class = "chrome-discord.com__channels_@me-Default", tags = {} }
  quit_binding()
  assert_cmds(path .. " switch to unguarded PWA", {
    "omarchy-shell -q osd close",
    "omarchy-quit-app",
  })

  print("PASS Super+Q in " .. path)
end
