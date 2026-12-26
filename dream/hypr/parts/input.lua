-- Keyboard, mouse and touchpad.

-- "auto" takes the layout this computer was set up with
local function keyboard()
	local x = dream.read("/etc/X11/xorg.conf.d/00-keyboard.conf") or ""
	local layout, variant = x:match('XkbLayout"%s+"([^"]*)"'), x:match('XkbVariant"%s+"([^"]*)"')
	if layout and layout ~= "" then return layout, variant or "" end
	if (dream.read("/etc/vconsole.conf") or ""):match("KEYMAP=[\"']?colemak") then return "us", "colemak" end
	return "us", ""
end

-- a key you hold: how long until it says its letter again, and how often a second then
local held = { later = { 600, 25 }, normal = { 350, 35 }, sooner = { 230, 50 } }

-- a touchpad has a feel of its own: a pointer that never speeds up is good on a mouse and sticky here
local function pads()
	local out = {}
	for told in (dream.read("/proc/bus/input/devices") or ""):gmatch('Name="([^"\n]*)"') do
		local name = told:lower():gsub(" ", "-")
		if name:find("touchpad", 1, true) or name:find("trackpad", 1, true) then out[#out + 1] = name end
	end
	return out
end

function dream.input()
	local s = dream.set.input
	local again = held[s.heldKeys] or held.normal
	local layout, variant = keyboard()
	if s.layout ~= "auto" then layout, variant = s.layout, s.variant ~= "auto" and s.variant or "" end
	hl.config({
		input = {
			kb_layout = layout, kb_variant = variant, numlock_by_default = true,
			repeat_delay = again[1], repeat_rate = again[2],
			follow_mouse = 1, float_switch_override_focus = 0,
			accel_profile = s.flatMouse and "flat" or "adaptive", sensitivity = s.mouseSpeed,
			touchpad = { natural_scroll = s.naturalScroll, tap_to_click = s.tapToClick, clickfinger_behavior = true, disable_while_typing = true, scroll_factor = s.padScroll },
		},
		cursor = { hide_on_key_press = s.hidePointer },
		gestures = { workspace_swipe_touch = true },      -- on a touch screen: one finger in from the edge
	})
	for _, name in ipairs(pads()) do hl.device({ name = name, accel_profile = "adaptive", sensitivity = s.padSpeed }) end
end

-- three fingers: sideways from one workspace to the next; down pulls the island open,
-- up pushes it back, or brings the launcher; a pinch looks closer
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
for _, way in ipairs({ "up", "down" }) do
	hl.gesture({ fingers = 3, direction = way, action = function() hl.dispatch(hl.dsp.global("dream:do.island." .. way)) end })
end
hl.gesture({ fingers = 3, direction = "pinch", action = "cursor_zoom", zoom_level = 1, mode = "live" })
