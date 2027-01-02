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

-- A finger reaches the PC only while Moonlight does not hold the pointer: Hyprland drops every touch on a window
-- that holds it, or keeps it inside. bin/loose lets go of it while nothing moves, and hides this computer's arrow.
-- With two screens it stays held, and Ctrl Alt Shift M changes between holding it (games) and not (desktop, touch).
-- On one screen Moonlight then keeps it inside. Its key for that, Ctrl Alt Shift L, only turns it round, and from
-- the second press on Moonlight leaves it as it is: pressed twice as the picture opens it is off, and M is enough
local function picture(w) return w and w.class == "com.moonlight_stream.Moonlight" and (w.title or ""):match(". %- Moonlight$") end
hl.on("window.open", function(w)
	if not picture(w) then return end
	hl.dispatch(hl.dsp.exec_cmd(dream.root .. "/bin/loose"))
	local keep = hl.dsp.send_shortcut({ mods = "CTRL ALT SHIFT", key = "L", window = "address:" .. w.address })
	for i = 1, 2 do hl.timer(function() hl.dispatch(keep) end, { timeout = 1500 + 300 * i, type = "oneshot" }) end
end)
-- should bin/loose ever end before it could say so, the arrow comes back with the picture's end
hl.on("window.close", function(w) if picture(w) then hl.config({ cursor = { invisible = false } }) end end)
