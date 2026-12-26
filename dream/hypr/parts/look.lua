-- Colours, gaps, frames, blur and motion, from the look you chose.

local function rgba(hex, a) return ("rgba(%s%02x)"):format(hex:gsub("#", ""):sub(1, 6), math.floor((a or 1) * 255 + 0.5)) end

local gaming = false

function dream.look(game)
	if game ~= nil then gaming = game end
	local s, l = dream.set, dream.style
	local round, gap = math.floor(s.look.round or l.round), math.floor(s.windows.gap or l.gap)
	local accent = s.look.accent ~= "" and s.look.accent or l.accent
	local calm = gaming

	hl.config({
		general = {
			layout = "dwindle",
			gaps_in = gap // 2,
			gaps_out = gap,
			border_size = s.windows.border,
			col = { active_border = rgba(accent), inactive_border = rgba(l.text, l.dark and 0.14 or 0.18) },
			resize_on_border = true,
			extend_border_grab_area = 12,
			-- a floating window you move comes to rest at an edge, or beside another
			snap = { enabled = true, window_gap = 14, monitor_gap = 14, respect_gaps = true },
		},
		-- a new window comes in on the right or below; else it goes where the mouse is, and the others jump
		dwindle = { preserve_split = true, force_split = 2 },
		decoration = {
			rounding = round,
			active_opacity = 1,
			inactive_opacity = calm and 1 or s.windows.others,
			fullscreen_opacity = 1,
			shadow = { enabled = s.windows.shadow and not calm, range = 18, render_power = 3, color = rgba("#000000", l.dark and 0.35 or 0.16) },
			blur = {
				enabled = s.windows.blur and not calm,
				size = 8, passes = 3, noise = 0.012, contrast = 1,
				brightness = l.dark and 0.62 or 1.04, vibrancy = 0.2,
				popups = true,
			},
		},
		group = {
			col = { border_active = rgba(accent), border_inactive = rgba(l.text, 0.14) },
			groupbar = {
				font_family = "Adwaita Sans", font_size = 12, height = 24, gradients = true, rounding = math.max(0, round - 4), gradient_rounding = math.max(0, round - 4),
				text_color = l.text, col = { active = rgba(l.base, 0.95), inactive = rgba(l.base, 0.6) },
			},
		},
		misc = {
			disable_hyprland_logo = true, disable_splash_rendering = true, force_default_wallpaper = 0,
			background_color = rgba(l.base), allow_session_lock_restore = true, focus_on_activate = true,
			disable_xdg_env_checks = true,         -- the name "Hyprland:Dream" is meant that way
			-- a dark screen always comes back, whoever made it dark
			key_press_enables_dpms = true, mouse_move_enables_dpms = true,
			vrr = s.windows.sync and 2 or 0,       -- 2: only for what fills the screen
		},
		ecosystem = { no_update_news = true, no_donation_nag = true },
		xwayland = { force_zero_scaling = true },
		cursor = { zoom_rigid = true, zoom_detached_camera = true },
		animations = { enabled = s.look.motion ~= "off" and not calm },
	})

	-- quick, and it settles without bouncing. The numbers are tenths of a second.
	local k = s.look.motion == "calm" and 1.5 or 1
	hl.curve("dreamOut", { type = "bezier", points = { { 0.2, 0.9 }, { 0.25, 1 } } })
	hl.curve("dreamIn", { type = "bezier", points = { { 0.4, 0 }, { 0.8, 0.6 } } })
	local function move(leaf, time, curve, style) hl.animation({ leaf = leaf, enabled = true, speed = time * k, bezier = curve, style = style }) end
	move("windowsIn", 2.0, "dreamOut", "popin 94%")
	move("windowsOut", 1.4, "dreamIn", "popin 96%")
	move("windowsMove", 2.4, "dreamOut")
	move("fade", 1.4, "dreamOut")
	move("fadeIn", 0.8, "dreamOut")        -- a new window can be read from its first moment
	move("fadeSwitch", 1.8, "dreamOut")
	move("border", 1.5, "dreamOut")
	move("workspaces", 2.6, "dreamOut", "slide")
	move("specialWorkspace", 2.4, "dreamOut", "slidefadevert 12%")
	move("layers", 1.5, "dreamOut", "fade")
	move("zoomFactor", 2.0, "dreamOut")
end

-- the shell says at its start that no game is on: it may have stopped in the middle of one
function dream.play(on) if gaming ~= on then dream.look(on) end end

-- the island moves by itself, so Hyprland must not move it too
hl.layer_rule({ name = "dream", match = { namespace = "dream-.*" }, no_anim = true, blur_popups = true })
