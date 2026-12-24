-- Where each screen is, and how big things are on it.
-- First the file nwg-displays writes, which other desktops here use too, then
-- what you chose in Dream's own Settings.

pcall(require, dream.home .. "/.config/hypr/monitors")

function dream.screens()
	for name, s in pairs(dream.set.screens or {}) do
		if type(s) == "table" then hl.monitor({
			output = name,
			mode = s.mode or "preferred",
			position = s.x and s.y and ("%dx%d"):format(s.x, s.y) or "auto",
			scale = s.scale or "auto",
			transform = s.turn or 0,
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
	if count() > 0 then return end
	dream.alone = true
	dream.screens()
end
hl.on("monitor.removed", function() hl.timer(look, { timeout = 300, type = "oneshot" }) end)
hl.on("hyprland.start", function() hl.timer(look, { timeout = 1500, type = "oneshot" }) end)
hl.on("monitor.added", function(m)
	local s = m and (dream.set.screens or {})[m.name]
	if dream.alone and not (s and s.off) then dream.alone = false dream.screens() end
end)
