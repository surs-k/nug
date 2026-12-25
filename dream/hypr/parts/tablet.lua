-- A drawing tablet. The kernel reads the pen; here is where it goes on the screen.
-- The pen covers one screen. Of the tablet only as much is used as has the shape
-- of that screen, so a circle you draw is a circle.

-- tablets whose size is known, the pen's field in millimetres. One that is not
-- here works too, with all of its field
local known = {
	-- XP-Pen Deco 01 V3: there are two makes of it, each with a name of its own
	{ name = "ugtablet-deco-01-v3", wide = 254, high = 158.75 },
	{ name = "xppen-deco-01-v3", wide = 255.98, high = 159.13 },
}

-- how high the screen is for its width: the one you chose, or the one you work on
local function shape()
	local name = dream.set.tablet.screen
	local s = name ~= "current" and hl.get_monitor(name) or hl.get_active_monitor() or hl.get_monitors()[1]
	if not s or s.width == 0 or s.height == 0 then return 9 / 16 end
	return s.transform % 2 == 0 and s.height / s.width or s.width / s.height
end

local last
function dream.tablet()
	local t = dream.set.tablet
	last = shape()
	hl.config({ input = {
		tablet = { output = t.screen, left_handed = t.turned },
		tablettool = { eraser_button_mode = t.eraser and 0 or 1 },
	} })
	for _, k in ipairs(known) do
		local w, h = k.wide, k.high
		if t.shape then
			if h / w > last then h = w * last else w = h / last end
		end
		hl.device({ name = k.name .. "-pen", active_area_size = { w, h }, active_area_position = { (k.wide - w) / 2, (k.high - h) / 2 } })
		-- its keys are the keys of a plain keyboard, such as Ctrl Z. In another
		-- layout they would be other letters, so theirs stays plain
		hl.device({ name = k.name .. "-keyboard", kb_layout = "us", kb_variant = "" })
	end
end

-- a screen of another shape came, or you went to one
local function again() if last and math.abs(shape() - last) > 0.001 then dream.tablet() end end
hl.on("monitor.focused", again)
hl.on("monitor.layout_changed", again)
