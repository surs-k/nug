-- Keyboard, mouse and touchpad.

-- "auto" takes the layout this computer was set up with
local function keyboard()
	local x = dream.read("/etc/X11/xorg.conf.d/00-keyboard.conf") or ""
	local layout, variant = x:match('XkbLayout"%s+"([^"]*)"'), x:match('XkbVariant"%s+"([^"]*)"')
	if layout and layout ~= "" then return layout, variant or "" end
	if (dream.read("/etc/vconsole.conf") or ""):match("KEYMAP=[\"']?colemak") then return "us", "colemak" end
	return "us", ""
end

function dream.input()
	local s = dream.set.input
	local layout, variant = keyboard()
	if s.layout ~= "auto" then layout, variant = s.layout, s.variant ~= "auto" and s.variant or "" end
	hl.config({
		input = {
			kb_layout = layout, kb_variant = variant, numlock_by_default = true,
			follow_mouse = 1, float_switch_override_focus = 0,
			accel_profile = s.flatMouse and "flat" or "adaptive", sensitivity = s.mouseSpeed,
			touchpad = { natural_scroll = s.naturalScroll, tap_to_click = s.tapToClick, clickfinger_behavior = true, disable_while_typing = true },
		},
	})
end

-- three fingers sideways: from one workspace to the next
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
