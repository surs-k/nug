-- The PC at home as a place beside your workspaces. One key goes there and back: its
-- picture stays open meanwhile, and the terminal that brought it is there too.
-- The picture takes every other key for itself; this one is heard before it (keys.json, "through").

local place, from = "name:pc", nil     -- from: where you were before

local function here()
	local w = hl.get_active_workspace()
	return w ~= nil and w.name == "pc"
end
local function go(where) hl.dispatch(hl.dsp.focus({ workspace = where })) end
local function back() go(from or "previous") end
local function open() return #hl.get_workspace_windows(place) > 0 end

function dream.pc()
	if here() then return back() end
	local w = hl.get_active_workspace()
	if w and w.id and w.id > 0 then from = w.id end
	if open() then return go(place) end
	-- open or on its way already, somewhere else? The picture counts more than its terminal
	local other
	for _, w in ipairs(hl.get_windows()) do
		if w.class == "com.moonlight_stream.Moonlight" then other = w break end
		if w.title == "pc" then other = w end
	end
	if other then return hl.dispatch(hl.dsp.window.move({ window = "address:" .. other.address, workspace = place })) end
	go(place)
	hl.dispatch(hl.dsp.exec_cmd(dream.run((dream.set.apps.terminal or "kitty") .. " -e pc")))
end

hl.on("workspace.active", function(w)
	if w and not w.special and w.name ~= "pc" then from = w.id and w.id > 0 and w.id or "name:" .. w.name end
end)

-- its last window is gone: nothing is left to see there
hl.on("window.close", function()
	hl.timer(function() if here() and not open() then back() end end, { timeout = 60, type = "oneshot" })
end)

-- A finger reaches the PC only while Moonlight leaves the pointer free: Hyprland drops every touch on a window
-- that holds it, or keeps it inside. Ctrl Alt Shift M changes between holding it (games) and not (desktop, touch),
-- but with one screen Moonlight then keeps it inside. Its key for that, Ctrl Alt Shift L, only turns it round, and
-- from the second press on Moonlight leaves it as it is. So it is pressed twice as the picture opens: off, whatever
-- the screens, and M alone is enough
hl.on("window.open", function(w)
	if not w or w.class ~= "com.moonlight_stream.Moonlight" or not (w.title or ""):match(". %- Moonlight$") then return end
	local loose = hl.dsp.send_shortcut({ mods = "CTRL ALT SHIFT", key = "L", window = "address:" .. w.address })
	for i = 1, 2 do hl.timer(function() hl.dispatch(loose) end, { timeout = 1500 + 300 * i, type = "oneshot" }) end
end)
