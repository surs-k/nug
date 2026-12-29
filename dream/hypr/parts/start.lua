-- What starts with the desktop.

if dream.stage then return end

-- the system leaves this mark when the disk's PIN came from your laptop, over the
-- network: nobody sits at the PC, so its desktop starts locked. It is gone at the
-- next start, and only the system can make it (rebuild, 36-away)
local function away()
	local mark = io.open("/run/rebuild-away")
	if mark then mark:close() end
	return mark ~= nil
end

hl.on("hyprland.start", function()
	-- locked first, and nothing else starts before it is. When the lock does not come
	-- up, this logs out again, and the login screen asks for your password
	local first = ""
	if away() then
		hl.exec_cmd(dream.root .. "/bin/dream lock now")
		first = "locked() { hyprctl locked -j | grep -q true; };"
			.. " for _ in $(seq 300); do locked && break; sleep 0.1; done;"
			.. " locked || { uwsm stop; exit; }; "
	end
	-- one line, because the order counts:
	--   the new parts must know which screen to draw on
	--   nothing may start what this desktop does itself, such as notifications
	--   the shell, so its pop-ups and the place for background programs are there
	--   before "uwsm finalize" lets in the programs that start by themselves
	--   the admin password window and the lock need the desktop's name first
	--   the last two only make the first programs quicker: a terminal that stands
	--   ready, and the helper that every window asks for its colours
	local ready = dream.set.speed.terminal and dream.set.apps.terminal:match("^%S*kitty$") and " dream-terminal.service" or ""
	hl.exec_cmd(first .. "systemctl --user import-environment WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE;"
		.. " systemctl --user start dream-alone.service dream-shell.service;"
		.. " uwsm finalize DREAM_DIR;"
		.. " systemctl --user start hyprpolkitagent.service dream-idle.service dream-clip.service;"
		.. " systemctl --user start --no-block dream-pen.service;"
		.. " systemctl --user start --no-block xdg-desktop-portal.service" .. ready)
end)
