-- How much shines through a window: solid, dark glass, or clear.
--   windows.front    the one you are in, if its program has no way of its own
--   windows.each     { kitty = "clear" }: the way of one program, by its class
--   windows.others   how solid the ones you are not in are
--   windows.sharp    what lies behind those stays sharp
-- Super C goes through the three for the window you are in (shell/core/See.qml).
-- The terminal lets things shine through by itself, so its letters stay whole:
-- bin/dress tells it how much.

local ways = {                         -- how solid, and whether what is behind stays sharp
	solid = { solid = "1 override", sharp = false },
	glass = { solid = "0.88 override", sharp = false },
	clear = { solid = "0.78 override", sharp = true },
}
local rules = {}

-- a rule with a name keeps its place when it is given again. So these two come first,
-- before rules.lua, and an exception there goes on counting
local function rule(name, match, does)
	does.name, does.match = "dream-see-" .. name, match
	rules[name] = hl.window_rule(does)
	rules[name]:set_enabled(true)
end
rule("front", { focus = true }, { opacity = "1 override", no_blur = false })
rule("others", { focus = false, float = false }, { no_blur = true })

function dream.see(solid)
	local set, seen = dream.set.windows, { front = true, others = true }
	local front = ways[set.front] or ways.solid
	rule("front", { focus = true }, { opacity = solid and "1 override" or front.solid, no_blur = front.sharp and not solid })
	-- one that floats lies over others, and their words would shine through its own
	rule("others", { focus = false, float = false }, { no_blur = set.sharp })
	for class, name in pairs(set.each) do
		local way = ways[name]
		if way and type(class) == "string" and #class < 200 then
			local own = class == "kitty"
			seen[class] = true
			rule(class, { focus = true, class = "^" .. class:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?{}|\\]", "\\%0") .. "$" },
				{ opacity = (solid or own) and "1 override" or way.solid, no_blur = way.sharp and not solid })
		end
	end
	for name, was in pairs(rules) do if not seen[name] then was:set_enabled(false) rules[name] = nil end end
end
