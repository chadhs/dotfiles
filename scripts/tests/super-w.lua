-- Run with Lua from the repo root. Record dispatches without touching a window.
local function noop() end
local window, events, close_binding
o = {
  bind = noop,
  rebind = function(chord, _, handler)
    if chord == "SUPER + W" then close_binding = handler end
  end,
  workspaces = { focus = noop },
  launch_terminal = function() return noop end,
}
hl = {
  define_submap = noop, exec_cmd = noop, layer_rule = noop, unbind = noop,
  get_active_window = function() return window end,
  timer = function(callback) callback() end,
  dispatch = function(event) table.insert(events, event) end,
  dsp = {
    global = noop, focus = noop, submap = noop,
    window = {
      drag = noop, float = noop, fullscreen = noop, move = noop, resize = noop, swap = noop,
      close = function() return "close" end,
    },
    send_key_state = function(key) return key.mods .. " + " .. key.key .. " " .. key.state end,
  },
}

local function check(active, chord)
  window, events = active, {}
  close_binding()
  local expected = chord and (chord .. " down, " .. chord .. " up") or "close"
  local actual = table.concat(events, ", ")
  assert(actual == expected, active.class .. ": expected " .. expected .. ", got " .. actual)
end

for _, path in ipairs({ "omarchy/hypr/bindings.lua", "omarchy/hypr/laptop/bindings.lua" }) do
  close_binding = nil
  dofile(path)
  assert(close_binding, "missing Super+W in " .. path)
  check({ class = "com.mitchellh.ghostty", tags = { "terminal*" } }, "CTRL + SHIFT + W")
  check({ class = "custom", initial_title = "Ghostty", tags = { "terminal" } }, "CTRL + SHIFT + W")
  check({ class = "foot", tags = { "terminal*" } })
  check({ class = "org.mozilla.Thunderbird", tags = { "multi-tab*" } }, "CTRL + W")
  check({ class = "single-window" })
  print("PASS Super+W in " .. path)
end
