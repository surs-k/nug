-- Which windows float, and other exceptions. To add yours, make a file in
-- ~/.config/dream/hypr/, such as games.lua:
--   hl.window_rule({ name = "my-game", match = { class = "my-game" }, fullscreen = true })
-- "hyprctl clients" shows a window's class.

local function rule(name, match, does)
	does.name, does.match = "dream-" .. name, match
	hl.window_rule(does)
end

-- small helper windows float in the middle
rule("float-class", { class = "^(Bitwarden|org\\.keepassxc\\.KeePassXC|hyprland-share-picker|blueman-manager|pavucontrol-qt|org\\.pulseaudio\\.pavucontrol|com\\.gabm\\.satty|vlc|kvantummanager|qt[56]ct|nwg-(look|displays)|nm-(applet|connection-editor)|hyprpolkitagent|.*dialog.*|[Xx]dg-desktop-portal-gtk|org\\.freedesktop\\.impl\\.portal\\.desktop\\.(hyprland|gtk))$" }, { float = true, center = true })
rule("float-title", { title = "^(Choose Files|Save As.*|Confirm to replace files|File Operation Progress|Open|Open File|Authentication Required|Add Folder to Workspace|File Upload.*|Choose wallpaper.*|Library.*|.*dialog.*|Volume Control|Properties for.*)$" }, { float = true })
rule("modal", { title = "^(Choose Files|Open File|Save As.*|File Operation Progress|Authentication Required|File Upload.*)$", modal = true }, { float = true, center = true, pin = true })

-- Dream's own Settings window
rule("settings", { class = "^(dream|org\\.quickshell)$", title = "^(Settings|Welcome)$" }, { float = true, center = true, opacity = "1 override 1 override" })

-- a small video stays in the corner, above everything
rule("picture-in-picture", { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture(.*))$" }, { float = true, pin = true, opacity = "1 override 1 override", move = "(monitor_w*0.73) (monitor_h*0.72)", size = "(monitor_w*0.25) (monitor_h*0.25)" })

-- the terminal and the file manager take their place beside the others, their job windows float
rule("terminal", { class = "^(kitty)$" }, { suppress_event = "maximize" })
rule("files", { class = "^(org\\.kde\\.(dolphin|ark))$" }, { float = false })
rule("files-jobs", { class = "^(org\\.kde\\.dolphin)$", title = "^(Progress Dialog|Copying|Moving|Deleting|File Already Exists) \226\128\148 Dolphin$" }, { float = true })

-- Mullvad Browser does not make you stand out while its page is a round size many others
-- have too: steps of 200 by 100, at most 1400 by 900. It gets the largest that fits the
-- screen; its own guess is far too small where things are drawn 1.5 times as big.
-- 86 is its bars, 52 the island and some air
rule("mullvad", { class = "^(Mullvad Browser)$" }, { float = true, center = true, suppress_event = "maximize",
	size = "(min(1400,200*rint((monitor_w-40)/200-0.499))) (86+min(900,100*rint((monitor_h-138)/100-0.499)))" })

-- the round zoom menu covers the screen
rule("kando", { class = "^(menu\\.kando\\.Kando)$", title = "^(Kando Menu)$" }, { no_blur = true, opaque = true, move = { 0, 0 }, size = { "100%", "100%" }, rounding = 0, border_size = 0, no_anim = true, float = true, pin = true })

-- a film or a game that fills the screen keeps the computer awake
-- another computer, streamed: its window is named after it, Moonlight's own is not
rule("moonlight", { class = "^(com\\.moonlight_stream\\.Moonlight)$", title = ".+ - Moonlight$" }, { fullscreen = true, workspace = "name:pc" })
rule("awake", { class = ".*" }, { idle_inhibit = "fullscreen" })
