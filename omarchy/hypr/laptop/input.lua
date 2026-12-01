-- MacBook and external trackpads use physical clicks and natural scrolling.
hl.config({
  input = {
    kb_options = "caps:escape",
    natural_scroll = true,
    touchpad = {
      tap_to_click = false,
      natural_scroll = true,
      clickfinger_behavior = true,
      scroll_factor = 0.4,
      disable_while_typing = false,
    },
  },
})

-- Match the actual built-in device and the currently attached Magic Trackpad.
hl.device({ name = "apple-spi-trackpad", natural_scroll = true })
hl.device({ name = "apple-inc.-magic-trackpad", natural_scroll = true })
-- Let the built-in trackpad commit shorter swipes while retaining the
-- compositor's native animated workspace gesture.
hl.config({ gestures = { workspace_swipe_cancel_ratio = 0.4 } })
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

-- Switchboard's source is unavailable. Spaceview provides the live overview.
hl.gesture({
  fingers = 3,
  direction = "up",
  action = function() hl.exec_cmd("omarchy-shell -q shell summon ecylmz.spaceview '{}'") end,
})
hl.gesture({
  fingers = 3,
  direction = "down",
  action = function() hl.exec_cmd("omarchy-shell -q shell hide ecylmz.spaceview") end,
})
