-- A laptop folded over. The shell listens to the motion sensor and says which way is up
-- (shell/core/Fold.qml); here the picture turns, and touch and the pen turn with it.
-- The hinge is a switch that Hyprland hears. The shell is told, so it can leave the
-- sensor alone while the laptop stands open as a laptop.

dream.turned = 0                   -- quarter turns, on top of the way you chose in Settings

local function own(name) return name:match("^eDP") or name:match("^LVDS") or name:match("^DSI") end
function dream.own_screen()
	for _, m in ipairs(hl.get_monitors()) do if own(m.name) then return m end end
end

-- what your own monitors.lua says about a screen: by its name, or for every screen
local function yours(name) local all = dream.yours or {} return all[name] or all[""] or {} end

-- how a screen stands in all: chosen by you, in Settings or in monitors.lua, and turned by folding
function dream.stands(name)
	local set = (dream.set.screens or {})[name]
	return ((type(set) == "table" and set.turn or yours(name).transform or 0) + (own(name) and dream.turned or 0)) % 4
end

-- what is built in, by the names Hyprland uses: touch and pens lie right on their screen
-- (PROP has bit 2), and the hinge is a switch of the kind "tablet mode" (SW has bit 2); the lid
-- is a switch of its own (SW has bit 1).
-- What came by USB (3) or Bluetooth (5), such as a drawing tablet, stays as it is
function dream.built_in(list)
	local direct, hinges, lids, bus, name = {}, {}, {}, "", ""
	local function last(v) return v and tonumber(v:match("(%x+)%s*$") or "0", 16) or 0 end
	local function bit2(v) return last(v) % 4 >= 2 end
	for line in (list or ""):gmatch("[^\n]+") do
		bus = line:match("^I: Bus=(%x+)") or bus
		name = line:match('^N: Name="(.*)"') or name
		if bit2(line:match("^B: PROP=(.*)")) and bus ~= "0003" and bus ~= "0005" then direct[#direct + 1] = (name:lower():gsub(" ", "-")) end
		if bit2(line:match("^B: SW=(.*)")) then hinges[#hinges + 1] = name end
		if last(line:match("^B: SW=(.*)")) % 2 == 1 then lids[#lids + 1] = name end
	end
	return direct, hinges, lids
end

-- the shell hears this at once, and asks for it when it starts: it may have started anew
-- while the picture is turned
-- An update starts both anew, and the hinge only speaks when it moves. So what it said last is
-- kept until you log out, or an open laptop would turn at every tilt. That it speaks at all is
-- kept for good: then no word at the login means open, since a folded one says so by itself
local said = (os.getenv("XDG_RUNTIME_DIR") or "/run/user/none") .. "/dream-fold"
local speaks = (os.getenv("XDG_STATE_HOME") or dream.home .. "/.local/state") .. "/dream/hinge"
local last = dream.read(said)
local folded = nil
if last then folded = last == "folded" elseif dream.there(speaks) then folded = false end
local function keep(path, word)
	local f = io.open(path, "w")
	if f then f:write(word) f:close() end
end
function dream.tell_fold(all)
	if all and dream.turned ~= 0 then hl.dispatch(hl.dsp.event("dream-turned " .. dream.turned)) end
	if folded ~= nil then hl.dispatch(hl.dsp.event("dream-fold " .. (folded and "folded" or "open"))) end
end

local function stand()
	local s = dream.own_screen()
	if not s or dream.used_from_away() then return end
	local n, set, rule = dream.stands(s.name), (dream.set.screens or {})[s.name], {}
	if type(set) ~= "table" then set = nil for k, v in pairs(yours(s.name)) do rule[k] = v end end
	local x, y, upright = set and set.x, set and set.y, dream.turned % 2 == 1
	if not x and type(rule.position) == "string" then x, y = rule.position:match("^(%-?%d+)x(%-?%d+)$") x, y = tonumber(x), tonumber(y) end
	if x and y and upright then
		-- held upright it is narrower and taller: it stays against the screen beside or below it
		local left, top, w, h = x, y, s.width / s.scale, s.height / s.scale
		if (n - dream.turned) % 2 ~= 0 then w, h = h, w end
		for _, m in ipairs(hl.get_monitors()) do
			if m.name ~= s.name and m.x >= left + w - 2 then x = math.floor(left + w - h) end
			if m.name ~= s.name and m.y >= top + h - 2 then y = math.floor(top + h - w) end
		end
	end
	if s.transform ~= n or x and upright then
		rule.output, rule.transform = s.name, n
		rule.mode = rule.mode or ("%dx%d@%.2f"):format(s.width, s.height, s.refresh_rate)
		rule.position = x and y and ("%dx%d"):format(x, y) or rule.position or "auto"
		rule.scale = set and s.scale or rule.scale or s.scale
		hl.monitor(rule)
	end
	-- the left-hand setting is for a drawing tablet, not for the pen of this screen
	for _, name in ipairs((dream.built_in(dream.read("/proc/bus/input/devices")))) do hl.device({ name = name, transform = n, output = s.name, left_handed = false }) end
end

-- the keys were read anew, so the hinge is bound again too; turning alone does not come here.
-- The PC's picture takes all shortcuts for itself, and the hinge counts as one: dont_inhibit
function dream.fold()
	local _, hinges, lids = dream.built_in(dream.read("/proc/bus/input/devices"))
	for _, name in ipairs(hinges) do
		for state, is in pairs({ on = true, off = false }) do
			hl.bind("switch:" .. state .. ":" .. name, function() folded = is keep(said, is and "folded" or "open") keep(speaks, "") dream.tell_fold() end, { locked = true, dont_inhibit = true })
		end
	end
	-- A screen that went dark with the lid closed stays dark until a key is pressed, and a laptop
	-- you open to a black screen looks dead. So opening it lights the screen, also when it is locked
	for _, name in ipairs(lids) do
		hl.bind("switch:off:" .. name, hl.dsp.dpms({ action = "enable" }), { locked = true, dont_inhibit = true })
	end
	stand()
end

function dream.turn(n)
	dream.turned = n % 4
	stand()
end

-- at the login the files are read before there is a screen, and one that was off comes back later
local function soon() hl.timer(stand, { timeout = 400, type = "oneshot" }) end
hl.on("hyprland.start", soon)
hl.on("monitor.added", function(m) if m and own(m.name) then soon() end end)
