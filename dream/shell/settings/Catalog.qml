pragma Singleton

// Every page of the Settings window and every row on it. The search reads the
// same list, so a new setting is one line here and its default in defaults.json.
//   name    its words                     about  one quiet line under them
//   words   more words the search finds it by
//   path    where it is in the settings   now    () => what counts while nothing is set
//   when    () => is it there at all
// and how it is set, one of
//   flip: true                            a switch
//   pick: [[value, "Word"], …]            a few to choose from
//   some: [[value, "Word"], …]            several of them, each on or off
//   slide: [from, to, step], say: v => …  a line with a knob, and the words beside it
//   choose: () => [{ value, text }, …]    a long list
//   press: "Word", does: () => …          a button
//   block: "Accent"                       a piece of its own, the file Accent.qml here
// A group with bare: true has no card around it.

import QtQuick
import Quickshell
import qs.core

Singleton {
	id: root

	readonly property var pages: [
		{ id: "look", name: "Look", icon: "palette", words: "theme style", groups: [
			{ bare: true, rows: [{ name: "Looks", block: "Looks", words: "theme style colours dark light mood glass night pastel forest" }] },
			{ rows: [{ name: "Try the choices one by one", press: "Start", does: () => { Trying.step = 0; Ui.show("Try") }, about: "On your own desktop, each one at once", words: "looks options details compare test preview" }] },
			{ name: "Colour and picture", rows: [
				{ name: "Accent colour", block: "Accent", words: "highlight blue green red orange purple pink" },
				{ name: "Wallpaper", block: "PaperGrid", words: "background picture image photo desktop file" }
			] },
			{ name: "Letters and shapes", rows: [
				{ name: "Text size", path: "look.textScale", pick: [[1, "Normal"], [1.1, "Large"], [1.25, "Larger"]], words: "letters font bigger smaller read" },
				{ name: "Corners", path: "look.round", now: () => Look.l.round, slide: [0, 20, 2], say: v => v === 0 ? "Square" : v + " px", words: "round radius sharp" },
				{ name: "See-through", path: "look.glass", now: () => Look.l.glass, slide: [0, 0.4, 0.02], back: v => 1 - v, say: v => v === 0 ? "Solid" : Math.round(v * 100) + " %", words: "glass transparent opacity blur" },
				{ name: "Movement", path: "look.motion", pick: [["normal", "Normal"], ["spring", "Springy"], ["calm", "Calm"], ["off", "Off"]], words: "animation motion speed slow fast bounce spring swing" },
				{ name: "Icons", path: "look.icons", pick: [["own", "Own colours"], ["one", "One colour"], ["chosen", "Where you are"]], words: "programs pictures monochrome colour grey" }
			] },
			{ name: "The stars", when: () => Look.sky, rows: [
				{ name: "How they look", path: "sky.stars", pick: [["soft", "Quiet"], ["bright", "Bright"], ["rays", "With rays"]], words: "constellation star sky size glint" },
				{ name: "The line in your hand", path: "sky.line", pick: [["thread", "Light"], ["dust", "Stardust"], ["chart", "Star chart"]], words: "constellation link thread dust chart" },
				{ name: "A window opens", path: "windows.opens", pick: [["soft", "Light"], ["corners", "Four corners"], ["figure", "Out of the figure"]], about: "After you linked a figure", words: "constellation animation appear" },
				{ name: "A shooting star with a message", path: "sky.meteors", pick: [["always", "Always"], ["sky", "Over the empty desktop"], ["never", "No"]], words: "meteor notification" },
				...(Look.sky ? [{ name: "Links until it opens", path: "sky.links", slide: [2, 6, 1], about: "How many stars you link", words: "constellation star sky draw" }, { name: "What the constellations open", press: "Change", does: () => Sky.change(), about: "Or right click one", words: "constellation star sky program shortcut" }] : [])
			] },
			{ rows: [{ name: "Save as a look of my own", block: "SaveLook", words: "keep name new theme" }] }
		] },
		{ id: "island", name: "Island", icon: "toolbar", words: "bar panel time", groups: [
			{ rows: [
				{ name: "Where it is", path: "island.side", pick: [["top", "Top"], ["bottom", "Bottom"]], words: "position place edge" },
				{ name: "Its shape", path: "island.shape", pick: [["bare", "Only the time"], ["pill", "A pill"], ["edge", "Part of the edge"]], words: "form round notch plain transparent" },
				{ name: "Height", path: "island.height", slide: [28, 44, 4], say: v => v + " px", words: "size thick" },
				{ name: "Opens when you rest on it", path: "island.hover", flip: true, words: "hover pointer mouse glance" },
				{ name: "Workspaces under the time", path: "island.spaces", pick: [["auto", "When hidden"], ["always", "Always"], ["never", "Never"]], about: "When one with windows is out of sight", words: "dots marks numbers virtual desktops" },
				{ name: "Shows the music that plays", path: "island.music", flip: true, about: "The cover, beside the time", words: "song media player" },
				{ name: "Windows", path: "island.overWindows", pick: [[false, "Leave it room"], [true, "Go under it"]], words: "over reserve space" }
			] },
			{ name: "How busy the computer is", rows: [
				{ name: "In percent, on the island", path: "island.load", pick: [["never", "No"], ["hover", "When you rest on it"], ["always", "Always"]], words: "percentage used usage cpu gpu ram memory processor graphics disk hardware load performance computer busy" },
				{ name: "Which of them", path: "island.loadParts", some: [["cpu", "Processor"], ["gpu", "Graphics"], ["mem", "Memory"], ["disk", "Fullest disk"]], when: () => Settings.island.load !== "never" || root.pieces.includes("computer"), words: "percentage cpu gpu ram storage" },
				{ name: "Memory and disks", path: "computer.percent", pick: [[true, "In percent"], [false, "In GB"]], about: "Where you look at performance and programs", words: "percentage gigabyte amount ram storage used usage" }
			] },
			{ name: "Tiles in Home", rows: [{ name: "Tiles in Home", block: "Tiles", bare: true, words: "switches order network vpn bluetooth quiet night awake game" }] },
			{ name: "Pieces beside the island", rows: [{ name: "Pieces beside the island", block: "Sides", bare: true, words: "corner left right workspaces title tray battery sound updates computer processor memory percent" }] },
			{ name: "The time", rows: [
				{ name: "Clock", path: "clock.hours24", pick: [[false, "12 hours"], [true, "24 hours"]], words: "am pm" },
				{ name: "Seconds", path: "clock.seconds", flip: true, words: "clock time" },
				{ name: "The week starts on", path: "clock.mondayFirst", pick: [[true, "Monday"], [false, "Sunday"]], words: "calendar first day" }
			] }
		] },
		{ id: "launcher", name: "Launcher", icon: "apps", words: "find start programs", groups: [
			{ rows: [
				{ name: "Rows", path: "launcher.rows", slide: [5, 10, 1], say: v => v + " rows", words: "list length programs" },
				{ name: "Picture beside the list", path: "launcher.picture", flip: true, words: "wallpaper" }
			] },
			{ name: "The program for each thing", rows: [
				{ name: "Terminal", path: "apps.terminal", choose: () => Programs.of("TerminalEmulator"), words: "default app kitty console" },
				{ name: "Files", path: "apps.files", choose: () => Programs.of("FileManager"), words: "default app dolphin folder" },
				{ name: "Web browser", path: "apps.browser", choose: () => Programs.of("WebBrowser"), words: "default app internet mullvad" },
				{ name: "Text editor", path: "apps.editor", choose: () => Programs.of("TextEditor"), none: "The computer decides", words: "default app write" }
			] },
			{ name: "Opening things", rows: [
				{ name: "Keep a terminal ready", path: "speed.terminal", flip: true, about: "Opens at once, takes about 60 MB", words: "fast quick speed kitty memory" },
				{ name: "Get your programs ready after login", path: "speed.warm", flip: true, about: "Reads their files into spare memory, never on battery", words: "fast quick speed start preload" },
				{ name: "Hints in the terminal", path: "terminal.hints", pick: [["sometimes", "Sometimes"], ["always", "Always"], ["never", "Never"]], words: "tips line learn" },
				{ name: "Picture of the system in new terminals", path: "terminal.picture", flip: true, about: "Makes each one open slower", words: "fastfetch logo" }
			] },
			{ name: "Hidden programs", rows: [{ name: "Hidden programs", block: "Hidden", bare: true, words: "show again bring back" }] }
		] },
		{ id: "notifications", name: "Notifications", icon: "notifications", words: "pop-ups messages", groups: [
			{ rows: [
				{ name: "Stay for", path: "notifications.seconds", slide: [2, 15, 1], say: v => v + " s", about: "Important ones stay until you close them", words: "time seconds long" },
				{ name: "Quiet", path: "notifications.quiet", flip: true, about: "Only important ones pop up, the rest wait in the list", words: "do not disturb silent mute" },
				{ name: "Quiet while something fills the screen", path: "notifications.quietInFullscreen", flip: true, about: "During a game or a film", words: "fullscreen do not disturb" }
			] },
			{ name: "Each program", rows: [{ name: "Each program", block: "Voices", bare: true, words: "important normal silent mute app" }] }
		] },
		{ id: "windows", name: "Windows", icon: "select_window", apart: true, words: "gaps frames", groups: [
			{ bare: true, rows: [{ name: "Windows", block: "WindowsSketch", hide: true }] },
			{ rows: [
				{ name: "Space between", path: "windows.gap", now: () => Look.l.gap, slide: [0, 32, 2], say: v => v === 0 ? "None" : v + " px", words: "gap distance margin" },
				{ name: "Fits how many there are", path: "windows.adapt", flip: true, about: "One alone is rounder with more space, six or more stand close", words: "gap corners round single many adaptive smart" },
				{ name: "How the one you are in stands out", path: "windows.edge", pick: [["frame", "Frame"], ["fine", "Fine line"], ["glow", "Glow"]], words: "border edge line outline active focus light" },
				{ name: "Frame", path: "windows.border", when: () => Settings.windows.edge === "frame", slide: [0, 6, 1], say: v => v === 0 ? "None" : v + " px", words: "border edge line outline" },
				{ name: "Shadow", path: "windows.shadow", when: () => Settings.windows.edge !== "glow", flip: true }
			] },
			{ name: "See-through", rows: [
				{ name: "The window you are in", path: "windows.front", pick: See.ways.map(w => [w.value, w.text]), words: "opacity transparent active glass see-through blur" },
				{ name: "The windows you are not in", path: "windows.others", slide: [0.5, 1, 0.05], say: v => v === 1 ? "Solid" : Math.round(v * 100) + " %", words: "opacity transparent others inactive solid see-through" },
				{ name: "What is behind those stays sharp", path: "windows.sharp", when: () => Settings.windows.blur, flip: true, about: "Else it is blurred, as behind dark glass", words: "blur glass clear others inactive" },
				{ name: "Blur", path: "windows.blur", flip: true, about: "Behind dark glass and panels", words: "glass frost" }
			] },
			{ name: "Each program, while you are in it", rows: [{ name: "Each program", block: "Glasses", bare: true, words: "opacity transparent see-through glass clear solid terminal" }] }
		] },
		{ id: "keys", name: "Keys", icon: "keyboard", words: "shortcuts hotkeys", groups: [{ bare: true, rows: [{ name: "Keys", block: "KeyTable", hide: true }] }] },
		{ id: "screens", name: "Screens", icon: "monitor", words: "display", groups: [{ bare: true, rows: [
			{ name: "Where each screen stands", block: "Screens", words: "monitor display resolution speed hertz scale size turn rotate off position" }
		] }, { name: "Brightness", when: () => Bright.there, foot: Bright.clocked ? "A change by hand slowly goes back to what the clock says, within three hours." : "", rows: [
			{ name: "Now", value: () => Bright.level, set: v => Bright.set(v), slide: [0, 1, 0.05], say: v => Math.round(v * 100) + " %", words: "brightness light dark dim monitor" },
			{ name: "Follows the day", path: "light.clock", now: () => Bright.clocked, flip: true, about: "Bright at noon, dim at night", words: "brightness clock time automatic evening" },
			{ name: "At noon", path: "light.noon", when: () => Bright.clocked, set: v => { Settings.set("light.noon", v); Bright.peek(v) }, slide: [0, 1, 0.05], say: v => Math.round(v * 100) + " %", words: "brightness day clock" },
			{ name: "At night", path: "light.night", now: () => Bright.night, when: () => Bright.clocked, set: v => { Settings.set("light.night", v); Bright.peek(v) }, slide: [0, 1, 0.05], say: v => Math.round(v * 100) + " %", words: "brightness evening dark clock" },
			...(Bright.cables.length < 2 ? [] : Bright.cables.map(c => ({ name: Monitors.find(c.name)?.label ?? c.name, path: "light.beside." + c.name, now: () => 0, set: v => { Settings.set("light.beside." + c.name, v); if (!Bright.ours) Bright.set(Bright.level) }, about: "Beside the others", slide: [-0.3, 0.3, 0.05], mark: 0, say: v => Math.abs(v) < 0.01 ? "The same" : (v > 0 ? "+" : "−") + Math.round(Math.abs(v) * 100), words: "brightness monitor balance" })))
		] }, { name: "Folded over", when: () => Fold.there, rows: [
			{ name: "The picture turns with the laptop", path: "fold.turns", flip: true, about: "Touch and the pen turn along", words: "rotate rotation upside down tablet tent flip fold screen" }
		] }, { name: "Games and films", rows: [
			{ name: "The screen waits for them", path: "windows.sync", flip: true, about: "In full screen, each picture is shown when it is ready: less stutter. For screens with FreeSync or G-Sync; if yours flickers, leave it off", words: "adaptive sync vrr freesync gsync variable refresh rate tearing stutter game video" }
		] }] },
		{ id: "input", name: "Mouse and keyboard", icon: "mouse", words: "pointer layout touchpad drawing tablet pen", groups: [
			{ name: "Keyboard", rows: [
				{ name: "Layout", value: () => Layouts.now, choose: () => Layouts.list, set: v => Layouts.set(v), changed: () => Settings.changed("input.layout") || Settings.changed("input.variant"), reset: () => Layouts.set("auto"), words: "language letters colemak qwerty dvorak" },
				{ name: "Held keys repeat", path: "input.heldKeys", pick: [["later", "Later"], ["normal", "Normal"], ["sooner", "Sooner"]], words: "repeat delay rate speed backspace arrows typing" },
				{ name: "Try it", block: "TryKeys", words: "test type" }
			] },
			{ name: "Mouse", rows: [
				{ name: "Speed", path: "input.mouseSpeed", slide: [-1, 1, 0.1], say: v => Math.abs(v) < 0.01 ? "Normal" : (v > 0 ? "+" : "−") + Math.round(Math.abs(v) * 10), mark: 0, words: "pointer fast slow sensitivity" },
				{ name: "Straight movement", path: "input.flatMouse", flip: true, about: "The pointer never speeds up by itself, good for games", words: "acceleration flat raw" },
				{ name: "Its buttons", about: "Any shortcut can be a button of the mouse: the twelve at its side, back and forward", press: "Choose", does: () => Ui.openSettings("keys"), words: "side buttons remap razer naga macro thumb" },
				{ name: "Hides while you type", path: "input.hidePointer", flip: true, about: "And is back as soon as you move it", words: "pointer cursor arrow" }
			] },
			{ name: "Touchpad", when: () => Layouts.touchpad, foot: "Three fingers: sideways to the next workspace, " + (Settings.island.side === "bottom" ? "up for the island, down to close it or to find something" : "down for the island, up to close it or to find something") + ", a pinch to look closer.", rows: [
				{ name: "Touchpad speed", path: "input.padSpeed", slide: [-1, 1, 0.1], say: v => Math.abs(v) < 0.01 ? "Normal" : (v > 0 ? "+" : "−") + Math.round(Math.abs(v) * 10), mark: 0, words: "pointer fast slow sensitivity trackpad" },
				{ name: "Scrolling", path: "input.padScroll", slide: [0.2, 2, 0.1], say: v => Math.abs(v - 1) < 0.01 ? "Normal" : Math.round(v * 100) + " %", mark: 1, words: "touchpad speed fast slow two fingers" },
				{ name: "The page follows your fingers", path: "input.naturalScroll", flip: true, words: "scroll direction natural touchpad" },
				{ name: "Tap to click", path: "input.tapToClick", flip: true, words: "touchpad press" }
			] },
			{ name: "Drawing tablet", when: () => Layouts.pen, rows: [
				{ name: "Try the pen", block: "TryPen", words: "test draw pressure tablet" },
				{ name: "The pen covers", path: "tablet.screen", when: () => Monitors.on.length > 1 || Settings.changed("tablet.screen"), choose: () => root.penScreens, none: "A screen that is not here", words: "tablet screen monitor map output" },
				{ name: "A circle stays a circle", path: "tablet.shape", flip: true, about: "Uses only as much of the tablet as has the shape of the screen", words: "tablet proportions ratio area stretch" },
				{ name: "The pen's upper button", path: "tablet.eraser", pick: [[true, "Eraser"], [false, "A button"]], words: "tablet rubber stylus" },
				{ name: "Looks around in games", path: "tablet.games", flip: true, about: "Where a game holds the pointer, and in the PC's picture, the pen moves like a mouse: tip left, lower button right, upper button middle", words: "tablet minecraft relative camera view mouse stream moonlight" },
				{ name: "Its speed there", path: "tablet.gameSpeed", when: () => Settings.all.tablet.games, slide: [0.25, 3, 0.05], say: v => Math.abs(v - 1) < 0.01 ? "Normal" : Math.round(v * 100) + " %", mark: 1, words: "tablet games sensitivity fast slow" },
				{ name: "Stays still for a click", path: "tablet.gameStill", when: () => Settings.all.tablet.games, slide: [0, 3, 0.25], say: v => v < 0.01 ? "Off" : v + " mm", mark: 1, about: "How far the pen may slip while you click before the view turns", words: "tablet games click camera shake jump steady" },
				{ name: "Turned around", path: "tablet.turned", flip: true, about: "For the left hand: its keys are then on the right", words: "tablet left handed rotate" },
				{ name: "Its keys", when: () => Layouts.decoKeys, about: () => "From the " + (Settings.all.tablet.turned ? "bottom" : "top") + ": brush, eraser on and off, Alt, hold to move the page, save, undo, closer, farther. Made for Krita; save and undo work nearly everywhere", words: "tablet buttons shortcuts express" }
			] }
		] },
		{ id: "sleep", name: "Lock and sleep", icon: "lock_clock", words: "away", groups: [
			{ name: "When you are away", foot: "A film or a game that fills the screen keeps it awake. The computer never goes to sleep by itself.", rows: [
				{ name: "Lock", path: "away.lockMinutes", choose: () => root.minutes, words: "screen password pin time after idle" },
				{ name: "Dark screen", path: "away.screenOffMinutes", choose: () => root.minutes, words: "off monitor idle time after sleep" }
			] },
			{ name: "The lock screen", rows: [
				{ name: "How it looks", path: "lock.look", pick: [["soft", "Blurred"], ["sky", "Clear"], ["bare", "Only the time"]], words: "picture clock pin stars wallpaper" },
				{ name: "See it", press: "Lock now", does: () => Session.lock(), words: "try test" }
			] },
			{ name: "Night light", rows: [
				{ name: "Warmer colours", pick: [["off", "Off"], ["on", "On"], ["evening", "In the evening"]], words: "night light blue eyes red sunset",
					value: () => Settings.night.on ? "on" : Settings.night.auto ? "evening" : "off",
					set: v => { Settings.set("night.auto", v === "evening"); Settings.set("night.on", v === "on") },
					changed: () => Settings.changed("night.on") || Settings.changed("night.auto"), reset: () => { Settings.reset("night.on"); Settings.reset("night.auto") } },
				{ name: "From", path: "night.from", choose: () => root.times, when: () => Settings.night.auto && !Settings.night.on, words: "night light evening time" },
				{ name: "Until", path: "night.to", choose: () => root.times, when: () => Settings.night.auto && !Settings.night.on, words: "night light morning time" },
				{ name: "How warm", path: "night.warmth", slide: [0, 1, 0.05], back: v => Math.round((6000 - v * 3500) / 50) * 50, out: v => (6000 - v) / 3500, say: v => v < 0.3 ? "A little" : v < 0.7 ? "Medium" : "Very", words: "night light temperature colour" }
			] }
		] },
		{ id: "own", name: "Make it yours", icon: "draw", apart: true, words: "customise extend own files", groups: [{ bare: true, rows: [
			{ name: "A look of your own", block: "OwnLook", words: "theme colours file example" },
			{ name: "A tile of your own", block: "OwnTile", words: "home switch file example" },
			{ name: "A view of the island of your own", block: "OwnView", words: "panel file example" }
		] }] },
		{ id: "about", name: "About", icon: "info", words: "version help", groups: [
			{ bare: true, rows: [{ name: "Dream", block: "About", hide: true }] },
			{ rows: [
				{ name: "The folder with your things", press: "Open", does: () => Files.folder(), about: "Your settings, looks, wallpapers, tiles and views", words: "config files" },
				{ name: "The first steps", press: "Show again", does: () => { Way.welcome = true; Ui.settings = false }, words: "welcome tour help start" },
				{ name: "Put everything back as it came", block: "StartOver", words: "reset default factory undo" }
			] }
		] }
	]
	function page(id) { return pages.find(p => p.id === id) ?? pages[0] }

	readonly property var pieces: [...(Settings.sides.left ?? []), ...(Settings.sides.right ?? [])]
	readonly property var penScreens: [{ value: "current", text: "The screen you are on" }].concat(Monitors.on.map(s => ({ value: s.name, text: s.label })))
	readonly property var minutes: [[0, "Never"], [1, "After 1 minute"], [2, "After 2 minutes"], [3, "After 3 minutes"], [5, "After 5 minutes"], [10, "After 10 minutes"], [11, "After 11 minutes"], [15, "After 15 minutes"],
		[20, "After 20 minutes"], [30, "After 30 minutes"], [45, "After 45 minutes"], [60, "After 1 hour"]].map(m => ({ value: m[0], text: m[1] }))
	readonly property var times: {
		const out = []
		for (let i = 0; i < 48; i++) { const d = new Date(2020, 0, 1, i >> 1, i % 2 * 30); out.push({ value: (i >> 1) + ":" + (i % 2 ? "30" : "00"), text: Settings.clock.hours24 ? Qt.formatTime(d, "HH:mm") : Qt.formatTime(d, "h:mm AP") }) }
		return out
	}

	// ---- the search ------------------------------------------------------------------
	function find(text) {
		const q = Apps.clean(text), out = []
		const fit = (name, words, about) => {
			let s = Apps.fit(name, q)
			for (const w of (words ?? "").split(" ")) if (w.startsWith(q)) s = Math.max(s, 60)
			const parts = q.split(/\s+/)
			if (parts.length > 1) { const all = Apps.clean(name + " " + (words ?? "") + " " + (about ?? "")); if (parts.every(p => all.includes(p))) s = Math.max(s, 58) }
			if (s < 40 && q.length > 3 && Apps.clean(about).includes(q)) s = 40
			return s
		}
		for (const p of pages) {
			const own = fit(p.name, p.words)
			if (own >= 50) out.push([own + 4, { page: p.id, at: "", name: p.name, where: "Page", icon: p.icon }])
			for (const g of p.groups) for (const r of g.rows) {
				if (r.hide || (r.when && !r.when()) || (g.when && !g.when())) continue
				const s = fit(r.name, r.words, typeof r.about === "string" ? r.about : "")
				if (s >= 30) out.push([s, { page: p.id, at: r.name, name: r.name, where: p.name, icon: p.icon }])
			}
		}
		for (const k of KeyList.all) {
			const s = Math.max(Apps.fit(k.name, q), k.keys.some(c => Apps.clean(KeyList.pretty(c, k.series).join(" ")) === q) ? 90 : 0)
			if (s >= 50) out.push([s - 8, { page: "keys", at: "key " + k.id, name: k.name, where: k.keys.length ? KeyList.pretty(k.keys[0], k.series).join(" ") : "No key", icon: "keyboard" }])
		}
		return out.sort((a, b) => b[0] - a[0]).slice(0, 24).map(x => x[1])
	}
}
