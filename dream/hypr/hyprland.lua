-- The Dream desktop's Hyprland settings. Hyprland places the windows, draws
-- their frames and hears the keys. It reads the same files as the shell:
--   defaults.json, looks.json, keys.json    what Dream ships with
--   ~/.config/dream/settings.json           what you changed; the Settings window writes it
--   ~/.config/dream/hypr/*.lua              yours, read last, so it wins
-- An update replaces this folder and never touches ~/.config/dream.

dream = require("parts.read")      -- one table, shared by the parts and by the shell

require("parts.away")              -- used from the laptop while nobody is here
require("parts.look")              -- colours, gaps, frames, motion
require("parts.see")               -- how much shines through a window
require("parts.input")             -- keyboard, mouse, touchpad
require("parts.tablet")            -- a drawing tablet and its pen
require("parts.screens")           -- where each screen is, how big things are
require("parts.fold")              -- a laptop folded over: picture, touch and pen turn with it
require("parts.keys")              -- every key
require("parts.pc")                -- the PC at home, one key away
require("parts.rules")             -- which windows float, and other exceptions
require("parts.tell")              -- where a new window has come, for the stars
require("parts.start")             -- what starts with the desktop

-- the shell calls this after you change something in Settings
function dream.apply()
	dream.fresh()
	-- each by itself: a slip in one must not take the keys away
	for _, part in ipairs({ "look", "input", "tablet", "screens", "keys", "fold", "away" }) do
		local ok, why = pcall(dream[part])
		if not ok then print("dream: " .. part .. ": " .. tostring(why)) end
	end
end

dream.apply()

-- yours. A mistake in one of these leaves the rest working.
for _, file in ipairs(dream.files(dream.mine .. "/hypr", "%.lua$")) do
	local ok, why = pcall(dofile, file)
	if not ok then print("dream: " .. tostring(why)) end
end

-- used from away nobody sits here, so that has the last word, over your files too
if dream.used_from_away() then dream.screens() dream.away() end
