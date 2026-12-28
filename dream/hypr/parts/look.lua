-- Colours, gaps, frames, blur and motion, from the look you chose.

local function rgba(hex, a) return ("rgba(%s%02x)"):format(hex:gsub("#", ""):sub(1, 6), math.floor((a or 1) * 255 + 0.5)) end

local gaming = false

function dream.look(game)
	if game ~= nil then gaming = game end
	local s, l = dream.set, dream.style
	local round, gap = math.floor(s.look.round or l.round), math.floor(s.windows.gap or l.gap)
	local accent = s.look.accent ~= "" and s.look.accent or l.accent
	local calm = gaming
	-- how you see which window you are in: a frame, a fine line lit from above, or a glow
	local edge = calm and "frame" or s.windows.edge
	local lit = edge == "fine" and { colors = { rgba(l.text, 0.72), rgba(l.text, 0.16) }, angle = 90 } or rgba(accent, edge == "glow" and 0.34 or 1)

	hl.config({
		general = {
			layout = "dwindle",
			gaps_in = gap // 2,
			gaps_out = gap,
			border_size = edge ~= "frame" and 1 or s.windows.border,
			col = { active_border = lit, inactive_border = rgba(l.text, edge ~= "frame" and 0.16 or l.dark and 0.14 or 0.18) },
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
			inactive_opacity = calm and 1 or s.windows.others,      -- more on this in see.lua
			fullscreen_opacity = 1,
			shadow = edge == "glow" and { enabled = true, range = 50, render_power = 4, color = rgba(accent, l.dark and 0.24 or 0.3), color_inactive = rgba("#000000", l.dark and 0.35 or 0.16) }
				or { enabled = s.windows.shadow and not calm, range = 18, render_power = 3, color = rgba("#000000", l.dark and 0.35 or 0.16), color_inactive = rgba("#000000", l.dark and 0.35 or 0.16) },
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
	local k, springy = s.look.motion == "calm" and 1.5 or 1, s.look.motion == "spring"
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
	-- with a little swing at the end; windows hardly, or the words in them are hard to read
	if springy then
		hl.curve("dreamSwing", { type = "spring", mass = 1, stiffness = 420, damping = 26 })
		hl.curve("dreamSway", { type = "spring", mass = 1, stiffness = 300, damping = 27 })
		local function swing(leaf, spring, style) hl.animation({ leaf = leaf, enabled = true, speed = 1, spring = spring, style = style }) end
		swing("windowsIn", "dreamSwing", "popin 88%")
		swing("windowsMove", "dreamSwing")
		swing("workspaces", "dreamSway", "slide")
	end
	dream.see(calm)

	-- one window alone stands softer, from six on they stand closer; between, as the theme has
	-- it. Hyprland counts them by itself, when one comes or goes. Towards the island nothing
	-- changes: there they always begin right under it
	local function stand(name, many, r, g)
		if calm or not s.windows.adapt or round == 0 then r, g = round, gap end
		local out = { top = g, right = g, bottom = g, left = g }
		out[s.island.side == "bottom" and "bottom" or "top"] = gap
		hl.workspace_rule({ workspace = many, gaps_in = g // 2, gaps_out = out })
		hl.window_rule({ name = "dream-stand-" .. name, match = { float = false, workspace = many }, rounding = r })
	end
	stand("alone", "w[tv1]", math.max(24, round), math.max(16, gap))
	stand("crowd", "w[tv6-99]", math.min(6, round), math.min(4, gap))
end

-- the shell says at its start that no game is on: it may have stopped in the middle of one
function dream.play(on) if gaming ~= on then dream.look(on) end end

-- the island moves by itself, so Hyprland must not move it too
hl.layer_rule({ name = "dream", match = { namespace = "dream-.*" }, no_anim = true, blur_popups = true })
