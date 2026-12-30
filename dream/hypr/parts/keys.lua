-- Every key, from keys.json and your own changes. What a key does is one of:
--   open Launcher          a view of the island; open Home.network is a page in it
--   do sound.up            something the shell does, the list is in shell/core/KeyList.qml
--   app terminal           the program you chose for that in Settings
--   run kitty btop         any program
--   sh hyprpicker -an      any command, without a place of its own
--   lua hl.dsp.…           anything Hyprland can do
--   keys CTRL + C          other keys, sent to the window you are in
-- "side:5" is the fifth of the twelve buttons at the side of a mouse, "mouse:275" the one for back.

local ways = { Left = "left", Right = "right", Up = "up", Down = "down" }
local step = { left = { -40, 0 }, right = { 40, 0 }, up = { 0, -40 }, down = { 0, 40 } }
local pad = { "End", "Down", "Next", "Left", "Begin", "Right", "Home", "Up", "Prior", "Insert" }   -- the number pad with Num Lock off

function dream.grow(way) return hl.dsp.window.resize({ x = step[way][1], y = step[way][2], relative = true }) end
function dream.move(way)
	return function()
		local w = hl.get_active_window()
		if not w then return end
		if w.floating then hl.dispatch(hl.dsp.window.move({ x = step[way][1], y = step[way][2], relative = true }))
		else hl.dispatch(hl.dsp.window.move({ direction = way })) end
	end
end
-- normal, filling the screen, all of the screen, and round again
function dream.fuller()
	local w = hl.get_active_window()
	if not w then return end
	local n = ((tonumber(w.fullscreen) or 0) + 1) % 3
	hl.dispatch(hl.dsp.window.fullscreen_state({ internal = n, client = n, window = w }))
end

-- Those twelve come as a keyboard of their own that types 1 to =. Only what comes from
-- there is taken: the same keys on your real keyboard stay what they are.
local many = { "naga", "scimitar", "g600", "mmo" }
local function sides()
	local out = {}
	for _, d in ipairs(hl.get_devices() or {}) do
		local n = d.type == "keyboard" and (d.name or ""):lower() or ""
		for _, w in ipairs(many) do if n:find(w, 1, true) then out[#out + 1] = d.name break end end
	end
	table.sort(out)
	return out
end
local side, asks = {}, false           -- the ones that are there now; whether a key asks for them

local function act(what, tap)
	local verb, rest = what:match("^(%S+)%s*(.*)$")
	if verb == "open" or verb == "do" then return hl.dsp.global("dream:" .. (tap and "tap." or "") .. verb .. "." .. rest)
	elseif verb == "app" then
		local cmd = dream.set.apps[rest]
		return cmd and cmd ~= "" and hl.dsp.exec_cmd(dream.run(cmd)) or nil
	elseif verb == "run" then return hl.dsp.exec_cmd(dream.run(rest))
	elseif verb == "sh" then return hl.dsp.exec_cmd(rest)
	elseif verb == "keys" then
		local mods, key = rest:match("^(.-)%s*%+?%s*([^%s+]+)$")
		return hl.dsp.send_shortcut({ mods = mods:gsub("%s*%+%s*", " "), key = key })
	elseif verb == "lua" then return assert(load("return " .. rest))() end
end

-- one key as a word is a list of one; what is no key at all is passed over
local function listed(v)
	if type(v) == "string" then return { v } end
	if type(v) ~= "table" then return nil end
	local out = {}
	for _, c in ipairs(v) do if type(c) == "string" then out[#out + 1] = c end end
	return out
end

local function bind(keys, what, k)
	-- a modifier alone means a tap on it: it acts when you let go, unless you used it for something else
	local tap = ({ SUPER = "SUPER + SUPER_L", ALT = "ALT + ALT_L", CTRL = "CTRL + Control_L" })[keys]
	local n = tonumber(keys:match("side:(%d+)$"))
	if n then
		asks = true
		if #side == 0 or n < 1 or n > 12 then return end
		keys = keys:gsub("side:%d+$", "code:" .. 9 + n)
	end
	local ok, why = pcall(function()
		local does = act(what, tap)
		if does then hl.bind(tap or keys, does, { description = k.name, locked = k.locked, repeating = k["repeat"], mouse = k.mouse, release = tap and true or nil,
			device = n and { inclusive = true, list = side } or nil, dont_inhibit = (n or k.through) and true or nil }) end
	end)
	if not ok then print("dream: the key " .. keys .. ": " .. tostring(why)) end
end

function dream.keys()
	hl.unbind("all")
	side, asks = sides(), false
	local list = dream.json(dream.root .. "/keys.json")
	for i, own in ipairs(dream.set.ownKeys or {}) do
		if type(own) == "table" and type(own["do"]) == "string" then list[#list + 1] = { id = "own" .. i, name = type(own.name) == "string" and own.name or nil, keys = listed(own.keys), ["do"] = own["do"] } end
	end
	for _, k in ipairs(list) do
		if not k.needs or dream.there(k.needs) then
			for _, keys in ipairs(listed((dream.set.keys or {})[k.id]) or k.keys or {}) do
				if k.series == "arrows" then
					for arrow, way in pairs(ways) do bind(keys:gsub("#", arrow), (k["do"]:gsub("%%s", way)), k) end
				elseif k.series == "numbers" then
					for n = 1, 10 do bind(keys:gsub("#", tostring(n % 10)), (k["do"]:gsub("%%d", tostring(n))), k) end
				elseif k.series == "pad" then
					for n = 1, 10 do for _, key in ipairs({ "KP_" .. n % 10, "KP_" .. pad[n] }) do bind(keys:gsub("#", key), (k["do"]:gsub("%%d", tostring(n + 10))), k) end end
				else bind(keys, k["do"], k) end
			end
		end
	end
	-- while Settings waits for you to press a new key, no key does anything else
	hl.define_submap("dream-press", function()
		hl.bind("SUPER + F35", hl.dsp.submap("reset"))
		if #side > 0 then for n = 1, 12 do hl.bind("code:" .. 9 + n, hl.dsp.event("dream-side " .. n), { ignore_mods = true, device = { inclusive = true, list = side } }) end end
	end)
end

-- a mouse that comes back, or comes by another way, may have another name
function dream.sides() if table.concat(sides(), " ") ~= table.concat(side, " ") then dream.keys() end end
-- only with a screen there: "Hyprland --verify-config" has none, and crashes on a clock
local looks = false
local function watch()
	if looks or #hl.get_monitors() == 0 then return end
	looks = true
	hl.timer(function() if asks then dream.sides() end end, { timeout = 4000, type = "repeat" })
end
hl.on("hyprland.start", watch)
hl.on("config.reloaded", watch)
