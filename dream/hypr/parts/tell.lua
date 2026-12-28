-- Tells the shell where a new window has come, while it waits for one: a figure in the sky
-- was linked, and its stars fly to the corners of what it opened (shell/sky/Arrive.qml).

-- Shown as an example ("Try"), a window of that kind closes again after a moment.

local till, only = 0, ""
function dream.tell(seconds, class) till, only = os.time() + seconds, class or "" end

hl.on("window.open", function(w)
	if os.time() >= till or not (w and w.at and w.size) then return end
	hl.dispatch(hl.dsp.event(("dream-window %d %d %d %d"):format(math.floor(w.at.x), math.floor(w.at.y), math.floor(w.size.x), math.floor(w.size.y))))
	if only ~= "" and w.class == only then
		local it = "address:" .. w.address
		hl.timer(function() if hl.get_window(it) then hl.dispatch(hl.dsp.window.close({ window = it })) end end, { timeout = 1500, type = "oneshot" })
	end
	till = 0
end)
