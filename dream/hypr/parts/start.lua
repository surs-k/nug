-- What starts with the desktop.

if dream.stage then return end

hl.on("hyprland.start", function()
	-- one line, because the order counts:
	--   the new parts must know which screen to draw on
	--   nothing may start what this desktop does itself, such as notifications
	--   the shell, so its pop-ups and the place for background programs are there
	--   before "uwsm finalize" lets in the programs that start by themselves
	--   the admin password window and the lock need the desktop's name first
	--   the last two only make the first programs quicker: a terminal that stands
	--   ready, and the helper that every window asks for its colours
	local ready = dream.set.speed.terminal and dream.set.apps.terminal:match("^%S*kitty$") and " dream-terminal.service" or ""
	hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE;"
		.. " systemctl --user start dream-alone.service dream-shell.service;"
		.. " uwsm finalize DREAM_DIR;"
		.. " systemctl --user start hyprpolkitagent.service dream-idle.service dream-clip.service;"
		.. " systemctl --user start --no-block xdg-desktop-portal.service" .. ready)
end)
