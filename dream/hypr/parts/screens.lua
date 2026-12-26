-- Where each screen is, and how big things are on it.
-- First the file 60-uprefs writes, or you by hand, then what you chose
-- in Dream's own Settings.

-- what stands in that file is remembered: a folded laptop turns on top of it (fold.lua)
dream.yours = {}
if not dream.used_from_away() then
	local tell = hl.monitor
	pcall(function() hl.monitor = function(r) if type(r) == "table" and r.output then dream.yours[r.output] = r end return tell(r) end end)
	pcall(require, dream.home .. "/.config/hypr/monitors")
	pcall(function() hl.monitor = tell end)
end

function dream.screens()
	if dream.used_from_away() then
		hl.monitor({ output = "", disabled = true })
		hl.monitor({ output = "SUNSHINE", mode = "1920x1080@60", position = "0x0", scale = 1 })
		return
	end
	for name, s in pairs(dream.set.screens or {}) do
		if type(s) == "table" then hl.monitor({
			output = name,
			mode = s.mode or "preferred",
			position = s.x and s.y and ("%dx%d"):format(s.x, s.y) or "auto",
			scale = s.scale or "auto",
			transform = dream.stands(name),
			disabled = s.off == true and not dream.alone,
		}) end
	end
end

-- a screen you switched off comes back when it is the only one left, as on a laptop
-- taken away from its big screen; with the other one back it is off again
local function count()
	local on = 0
	for _, m in ipairs(hl.get_monitors()) do if m.name ~= "FALLBACK" then on = on + 1 end end
	return on
end
local function look()
	if dream.used_from_away() or count() > 0 then return end
	dream.alone = true
	dream.screens()
end
hl.on("monitor.removed", function() hl.timer(look, { timeout = 300, type = "oneshot" }) end)
hl.on("hyprland.start", function() hl.timer(look, { timeout = 1500, type = "oneshot" }) end)
hl.on("monitor.added", function(m)
	local s = m and (dream.set.screens or {})[m.name]
	if dream.alone and not (s and s.off) then dream.alone = false dream.screens() end
end)
