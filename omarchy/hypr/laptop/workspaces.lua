-- Keep five swipe targets on each display, including when all five are empty.
-- Ask Omarchy for the external workspace blocks so docking order and connector
-- renumbering use the same assignments as the bar and number shortcuts.
local external_rules = {}

local function update_external_rules()
  local connected = {}
  for _, monitor in ipairs(hl.get_monitors()) do
    if monitor.name ~= "eDP-1" and monitor.name ~= "FALLBACK" and not monitor.is_mirror then
      local first = o.workspaces.workspace_id(monitor, 1)
      for id = first, first + 4 do
        connected[id] = monitor.name
      end
    end
  end

  for id, previous in pairs(external_rules) do
    if connected[id] ~= previous.monitor then
      previous.rule:set_enabled(false)
      external_rules[id] = nil
    end
  end

  for id, monitor in pairs(connected) do
    if not external_rules[id] then
      external_rules[id] = {
        monitor = monitor,
        rule = hl.workspace_rule({ workspace = tostring(id), monitor = monitor, persistent = true }),
      }
    end
  end
end

-- Omarchy reserves the first block for the built-in panel.
for slot = 1, 5 do
  hl.workspace_rule({ workspace = tostring(slot), monitor = "eDP-1", persistent = true })
end

-- Recompute after Omarchy handles a newly connected or disconnected monitor.
local function after_monitor_change()
  hl.timer(update_external_rules, { timeout = 100, type = "oneshot" })
end

update_external_rules()
hl.on("monitor.added", after_monitor_change)
hl.on("monitor.removed", after_monitor_change)
