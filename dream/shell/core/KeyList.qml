pragma Singleton

// Every key: what ships in keys.json, what you changed, and your own.
// Hyprland binds them (hypr/parts/keys.lua reads the same files); the shell
// hears about its own ones through "global shortcuts", which start no program.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	// ---- what a key, the launcher or "dream do NAME" can do in the shell -------
	readonly property var acts: ({
		"settings": () => Ui.openSettings(),
		"sound.up": () => Sound.step(1), "sound.down": () => Sound.step(-1), "sound.mute": () => Sound.mute(), "sound.mic": () => Sound.muteMic(),
		"sound.window": () => Sound.muteWindow(), "window.see": () => See.next(),
		"light.up": () => Bright.step(1), "light.down": () => Bright.step(-1),
		"media.play": () => Media.flip(), "media.next": () => Media.next(), "media.previous": () => Media.previous(),
		"look.next": () => Look.next(), "wallpaper.next": () => Look.nextWallpaper(1), "wallpaper.previous": () => Look.nextWallpaper(-1),
		"quiet": () => Modes.setQuiet(!Modes.quiet), "night": () => Modes.setNight(!Modes.night), "awake": () => Modes.awake = !Modes.awake, "game": () => Modes.setGame(!Modes.game),
		"shot.part": () => Shots.part(), "shot.screen": () => Shots.screen(), "shot.all": () => Shots.all(), "shot.words": () => Shots.words(), "shot.record": () => Shots.record(),
		"island.down": () => Ui.pull(true), "island.up": () => Ui.pull(false),
		"lock": () => Session.lock(), "vpn": () => Vpn.flip(), "sky": () => Sky.flip(), "sky.map": () => Sky.chart()
	})
	signal acted(string name)
	function act(name) { if (acts[name]) { acts[name](); acted(name) } else console.warn("nothing is called", name) }

	// all of them with their words, one per line, for "dream do"
	function told() {
		const word = n => shipped.find(k => k.do === "do " + n)?.name ?? ({ "settings": "Settings", "look.next": "The next theme", "awake": "Stay awake, and back", "night": "Night light", "sky": "The stars over the windows, in the theme Constellations", "sky.map": "Their map", "island.down": "Open the island, as three fingers down do", "island.up": "Close it, or bring the launcher" })[n] ?? ""
		return Object.keys(acts).map(n => "  " + n.padEnd(20) + word(n)).join("\n")
	}

	// ---- the list --------------------------------------------------------------
	readonly property var shipped: { try { return JSON.parse(file.text() || "[]") } catch (e) { console.warn("keys.json:", e.message); return [] } }
	property var missing: []               // programs a key needs that are not installed
	// written by hand, one key may be a word instead of a list; what is no key is passed over
	function listed(v) { return typeof v === "string" ? [v] : Array.isArray(v) ? v.filter(c => typeof c === "string") : undefined }
	// { id, group, name, does, keys: ["SUPER + A"], shipped: […], changed, own, series, mouse }
	readonly property var all: shipped.filter(k => !k.needs || !missing.includes(k.needs)).map(k => ({
		id: k.id, group: k.group, name: k.name, does: k.do, series: k.series ?? "", mouse: k.mouse ?? false,
		keys: listed(Settings.keys[k.id]) ?? k.keys, shipped: k.keys, changed: listed(Settings.keys[k.id]) !== undefined, own: false
	})).concat((Settings.all.ownKeys ?? []).map((k, i) => ({
		id: "own" + (i + 1), group: "Yours", name: String(k?.name ?? "Your own"), does: k?.do, series: "", mouse: false, keys: listed(k?.keys) ?? [], shipped: [], changed: true, own: true, at: i
	})).filter(k => typeof k.does === "string"))
	readonly property var groups: [...new Set(all.map(k => k.group))]

	function find(id) { return all.find(k => k.id === id) ?? null }
	function first(k) { return Look.sky && k.does === "open Launcher" ? k.keys.find(c => c.includes("+")) ?? k.keys[0] : k.keys.find(c => !button(c)) ?? k.keys[0] }      // there Super alone would bring the stars
	function hint(id) { const f = find(id), k = f ? first(f) : ""; return k ? pretty(k).join(" ") : "" }       // "Super A", for a tooltip
	function keysOf(id, keys) { const o = Object.assign({}, Settings.keys); const k = shipped.find(s => s.id === id); if (keys === undefined || JSON.stringify(keys) === JSON.stringify(k?.keys)) delete o[id]; else o[id] = keys; Settings.set("keys", o) }
	function reset(id) { keysOf(id, undefined) }
	function resetAll() { Settings.reset("keys") }
	function own() { return JSON.parse(JSON.stringify(Settings.all.ownKeys ?? [])) }
	function add(name, does, keys) { Settings.set("ownKeys", own().concat([{ name: name, do: does, keys: keys }])) }
	function change(at, what) { const l = own(); l[at] = Object.assign(l[at], what); Settings.set("ownKeys", l) }
	function remove(at) { const l = own(); l.splice(at, 1); Settings.set("ownKeys", l) }

	// what already uses these keys, or null. Knows that "SUPER + #" covers all numbers or arrows.
	function clash(combo, exceptId) {
		const want = spread(combo, "")
		return all.find(k => k.id !== exceptId && k.keys.some(c => spread(c, k.series).some(x => want.includes(x)))) ?? null
	}
	function spread(combo, series) {
		const c = normal(combo)
		if (!c.includes("#")) return [c]
		const names = series === "arrows" ? ["LEFT", "RIGHT", "UP", "DOWN"] : series === "pad" ? [] : ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
		return names.map(n => c.replace("#", n))
	}
	function button(combo) { return /^(side|mouse):\d+$/i.test(combo) }       // a button of the mouse, by itself
	function normal(combo) {
		const p = combo.toUpperCase().split("+").map(s => s.trim()).filter(s => s), order = ["SUPER", "CTRL", "ALT", "SHIFT"]
		return order.filter(m => p.includes(m)).concat(p.filter(x => !order.includes(x))).join(" + ")
	}

	// "SUPER + SHIFT + slash" as you would say it: ["Super", "Shift", "/"]
	readonly property var words: ({
		SUPER: "Super", CTRL: "Ctrl", ALT: "Alt", SHIFT: "Shift", RETURN: "Enter", ESCAPE: "Esc", DELETE: "Delete", BACKSPACE: "Backspace", SPACE: "Space", TAB: "Tab",
		SLASH: "/", COMMA: ",", PERIOD: ".", MINUS: "-", EQUAL: "=", SEMICOLON: ";", APOSTROPHE: "'", GRAVE: "`", BRACKETLEFT: "[", BRACKETRIGHT: "]", BACKSLASH: "\\",
		LEFT: "←", RIGHT: "→", UP: "↑", DOWN: "↓", PRIOR: "Page Up", NEXT: "Page Down", PRINT: "Print",
		"MOUSE:272": "left drag", "MOUSE:273": "right drag", "MOUSE:274": "middle button", "MOUSE:275": "Mouse back", "MOUSE:276": "Mouse forward", "MOUSE:277": "Mouse extra", MOUSE_UP: "wheel up", MOUSE_DOWN: "wheel down",
		XF86AUDIORAISEVOLUME: "Volume up", XF86AUDIOLOWERVOLUME: "Volume down", XF86AUDIOMUTE: "Mute", XF86AUDIOMICMUTE: "Mic mute", XF86AUDIOPLAY: "Play", XF86AUDIOPAUSE: "Pause",
		XF86AUDIONEXT: "Next", XF86AUDIOPREV: "Previous", XF86MONBRIGHTNESSUP: "Brightness up", XF86MONBRIGHTNESSDOWN: "Brightness down"
	})
	function pretty(combo, series) {
		return normal(combo).split(" + ").map(p => p === "#" ? (series === "arrows" ? "arrow" : series === "pad" ? "number pad" : "1…0") : words[p] ?? (p.startsWith("SIDE:") ? "Mouse " + p.slice(5) : p.length === 1 ? p : p.charAt(0) + p.slice(1).toLowerCase()))
	}

	FileView { id: file; path: Quickshell.shellDir + "/../keys.json"; blockLoading: true }
	Process {
		running: true
		command: ["sh", "-c", 'for f; do case $f in "~"*) p=$HOME${f#"~"} ;; *) p=$f ;; esac; [ -e "$p" ] || printf "%s\\n" "$f"; done', "sh", ...root.shipped.filter(k => k.needs).map(k => k.needs)]
		stdout: StdioCollector { onStreamFinished: root.missing = text.split("\n").filter(l => l) }
	}
}
