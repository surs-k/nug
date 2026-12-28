pragma Singleton

// The choices about how the desktop looks, one after the other, for the view "Try". What
// you pick is set at once, on the desktop you see. Settings has the same choices as rows.
//   options   [{ name, about, paper }]        at    () => which one counts now
//   put       i => take that one              show  { text, does, away }: something to look at;
//             "away" is how long, in ms, the island makes room for it

import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
	id: root
	property int step: 0
	readonly property var now: all[Math.min(step, all.length - 1)]
	function go(by) { step = Math.max(0, Math.min(all.length - 1, Math.min(step, all.length - 1) + by)) }

	// one setting with a few values: [[value, name, about], …]
	function pick(name, path, options, more) {
		return Object.assign({
			name: name, options: options.map(o => ({ name: o[1], about: o[2] ?? "" })),
			at: () => options.findIndex(o => o[0] === (Settings.get(path) ?? null)), put: i => { Settings.set(path, options[i][0]); Settings.hurry() }
		}, more ?? {})
	}
	function set(all) { for (const path in all) Settings.set(path, all[path]); Settings.hurry() }

	// ---- something to look at -------------------------------------------------------
	readonly property int windows: Hyprland.focusedWorkspace?.toplevels.values.length ?? 0
	readonly property var two: windows >= 2 ? null : { text: "Open two windows", away: 1500, does: () => { for (const a of ["app terminal", "app files"].slice(windows)) Finder.perform(a) } }
	function show(it) {
		if (!it.away) { it.does(); return }
		Ui.close()
		then.does = it.does; then.restart()
		back.interval = 320 + it.away; back.restart()
	}
	Timer { id: then; property var does; interval: 320; onTriggered: does() }
	Timer { id: back; onTriggered: { Sky.trial = ""; if (Sky.called) Sky.close(); if (Ui.open === "") Ui.show("Try") } }
	function star(whole) { Sky.call(); if (whole) Sky.trial = "kitty"; soon.whole = whole; soon.restart() }
	Timer { id: soon; property bool whole; interval: 420; onTriggered: Sky.show(whole ? "canisminor" : "", whole) }

	// ---- the choices --------------------------------------------------------------------
	readonly property var skies: Papers.of(Settings.look.name).filter(p => !p.yours).slice(0, 3)
	readonly property var said: ({
		"Constellations/night-sky.jpg": "Thousands of faint stars", "Constellations/clear-night.jpg": "Fewer, and each one sharp", "Constellations/deep-sky.jpg": "The Milky Way in its colours"
	})
	readonly property var all: [
		skies.length > 1 ? { name: Look.sky ? "The sky" : "The wallpaper", options: skies.map(p => ({ name: p.name, about: said[p.value] ?? "", paper: p })), at: () => skies.findIndex(p => p.value === (Settings.look.wallpaper || Look.l.wallpaper)), put: i => Papers.choose(skies[i].value) } : null,
		...(Look.sky ? [
			pick("The stars you link", "sky.stars", [["soft", "Quiet", "Small and soft"], ["bright", "Bright", "Larger, in their true colours"], ["rays", "With rays", "The brightest have four"]], { show: { text: "Show them", away: 2300, does: () => root.star(false) } }),
			pick("The line in your hand", "sky.line", [["thread", "Light", "A soft thread"], ["dust", "Stardust", "Grains that settle into a line"], ["chart", "Star chart", "Dashes, and a ring round each star"]], { show: { text: "Show it", away: 2300, does: () => root.star(false) } }),
			pick("A window opens after a figure", "windows.opens", [["soft", "Light", "It runs through the figure"], ["corners", "Four corners", "Stars fly out and hold the window"], ["figure", "Out of the figure", "A frame of light grows"]], { show: { text: "Open one", away: 3000, does: () => root.star(true) } }),
			pick("A message comes", "sky.meteors", [["always", "A shooting star", "Over your windows too"], ["sky", "Only in the sky", "When no window is open"], ["never", "Without a star"]], { show: { text: "Send one", away: 3400, does: () => Quickshell.execDetached(["notify-send", "-a", "Dream", "A message", "This is how it comes"]) } })
		] : []),
		pick("The window you are in", "windows.front", [["solid", "Solid"], ["glass", "Dark glass", "Soft behind it"], ["clear", "Clear", "Sharp behind it"]], { more: KeyList.hint("see") ? KeyList.hint("see") + " changes it for one program" : "", show: two }),
		{ name: "The windows you are not in", options: [{ name: "Clear", about: "Sharp behind them" }, { name: "Frosted", about: "Soft behind them" }, { name: "Solid", about: "" }], show: two,
			at: () => Settings.windows.others >= 1 ? 2 : Settings.windows.sharp ? 0 : 1, put: i => set({ "windows.others": i === 2 ? 1 : Settings.windows.others < 1 ? Settings.windows.others : Settings.original("windows.others"), "windows.sharp": i === 1 ? false : true }) },
		pick("How it stands out", "windows.edge", [["frame", "A bright frame"], ["fine", "A fine line", "Lit from above"], ["glow", "A glow", "No frame, light behind it"]], { show: two }),
		pick("Corners and gaps", "windows.adapt", [[true, "By their number", "Soft for one window, tight from six"], [false, "Always the same", "As the theme has them"]], { show: { text: "Open a window", away: 1300, does: () => Finder.perform("app terminal") } }),
		pick("The time", "island.shape", [["bare", "Only the time", "Nothing behind it"], ["pill", "A pill"], ["edge", "Part of the edge", "It grows out of the screen"]], { show: { text: "Look at it", away: 2200, does: () => {} } }),
		pick("How things move", "look.motion", [["normal", "Quick and calm"], ["spring", "Springy", "A little swing at the end"], ["off", "Hardly at all"]], { show: two }),
		pick("Icons", "look.icons", [["own", "Their own colours"], ["one", "One colour"], ["chosen", "Colour where you are"]], { show: { text: "Look at them", away: 2600, does: () => Ui.show("Launcher") } }),
		pick("The lock screen", "lock.look", [["soft", "Blurred", "A large time"], ["sky", "Clear", "The picture sharp, stars for your PIN"], ["bare", "Only the time", "Stars while you type"]], { show: { text: "Lock now", does: () => Quickshell.execDetached(["dream", "lock"]) } })
	].filter(q => q)
}
