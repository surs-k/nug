-- The PC used from away (the command "remote away"): nobody sits at it, so its own
-- screens stay dark and its own keyboards and mice do nothing. Everything is on the
-- streamed screen. "remote off" takes the mark away, and all of it comes back.
-- It is a part of the desktop's files and not a command given once, because the next
-- setting you change reads the files again and would light it all up.

local mark = (os.getenv("XDG_RUNTIME_DIR") or "/run/user/none") .. "/rebuild-away"

function dream.used_from_away() return dream.there(mark) end

-- what belongs to this PC, by the names Hyprland uses: small letters, - for a space.
-- The laptop's keyboard and mouse are made up by Sunshine and sit under /devices/virtual.
-- The PC's own Bluetooth ones sit there too, in uhid, where Sunshine only puts its
-- controllers, and those carry its name. Anything this list does not know stays on, so
-- you never lose the laptop's
local function own(at, name)
	-- the button on the case is heard: it gives the PC back (dream.away)
	if name == "Power Button" and at:match("^/devices/platform/") then return false end
	if at:match("^/devices/virtual/misc/uhid/") then return not name:match("libvirtualhid") end
	return not at:match("^/devices/virtual/")
end
function dream.plugged(list)
	local out, name = {}, ""
	for line in (list or ""):gmatch("[^\n]+") do
		name = line:match('^N: Name="(.*)"') or name
		local at = line:match("^S: Sysfs=(.*)")
		if at and own(at, name) then out[(name:lower():gsub(" ", "-"))] = true end
	end
	return out
end

-- Hyprland has no word for a keyboard that is plugged in, so it looks again every second
local deaf, looking = {}, nil
local function look()
	if not dream.used_from_away() then return end
	local here = dream.plugged(dream.read("/proc/bus/input/devices"))
	for _, d in ipairs(hl.get_devices()) do
		-- a second one of the same name gets a number
		if not deaf[d.name] and (here[d.name] or here[(d.name:gsub("%-%d+$", ""))]) then
			deaf[d.name] = true
			hl.device({ name = d.name, enabled = false })
		end
	end
end

function dream.away()
	if not dream.used_from_away() then return end
	deaf = {}
	look()
	looking = looking or hl.timer(look, { timeout = 1000, type = "repeat" })
	-- somebody at the PC presses it: the screens come back, locked (scripts/remote.sh)
	hl.unbind("XF86PowerOff")
	hl.bind("XF86PowerOff", hl.dsp.exec_cmd("remote off"), { description = "Give the PC back", locked = true })
end
