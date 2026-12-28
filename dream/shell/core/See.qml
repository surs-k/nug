pragma Singleton

// How much shines through the window you are in: solid, dark glass or clear. A program can
// have a way of its own, kept in "windows.each"; the others take "windows.front".
// hypr/parts/see.lua does it, and it hears of a change through the settings file.

import QtQuick
import Quickshell

Singleton {
	id: root
	readonly property var ways: [{ value: "solid", text: "Solid" }, { value: "glass", text: "Dark glass" }, { value: "clear", text: "Clear" }]
	readonly property string front: known(Settings.windows.front) ? Settings.windows.front : "solid"
	readonly property var each: Settings.windows.each ?? {}

	function known(way) { return ways.some(w => w.value === way) }
	function of(program) { return known(each[program]) ? each[program] : front }
	function program(w) { const c = w?.wayland?.appId || w?.lastIpcObject?.class || ""; return c === "dream" || c === "org.quickshell" ? "" : c }
	function name(program) { return DesktopEntries.heuristicLookup(program)?.name || program }
	function icon(program) { return DesktopEntries.heuristicLookup(program)?.icon || program }
	function first(program) { return Settings.original("windows.each")?.[program] ?? "" }      // what it came with

	function give(program, way) {
		const all = Object.assign({}, each)
		if (way === front && first(program) === "") delete all[program]; else all[program] = way
		Settings.set("windows.each", all)
		Settings.hurry()
	}
	// Super C: the next one for the program you are in, and it stays so
	function next() {
		const p = program(Wins.now)
		if (p === "") { Ui.tell("Word", { icon: "opacity", text: "Click a window first" }); return }
		const to = ways[(ways.findIndex(w => w.value === of(p)) + 1) % ways.length]
		give(p, to.value)
		Ui.tell("Word", { icon: "opacity", text: name(p), more: to.text })
	}
}
