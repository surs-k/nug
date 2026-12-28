pragma Singleton

// Turns the chosen look into every colour, size and speed the desktop uses.
// A look is a few lines in looks.json: a base, a text and an accent colour, and
// how round things are. All the rest is worked out here, so a new look always
// fits together and stays readable.
// Your own looks go in ~/.config/dream/looks.json, same shape.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	readonly property var shipped: parse(base1.text())
	property var mine: sound(parse(own.text()))
	readonly property var looks: standing(Object.assign({}, shipped, mine))
	readonly property var names: Object.keys(looks)
	readonly property var l: Object.assign({}, fallback, looks[Settings.look.name] ?? looks[names[0]] ?? {})
	readonly property var fallback: ({
		dark: true, wallpaper: "", base: "#15183a", glass: 1, text: "#eef0ff", accent: "#8fb4ff",
		good: "#7fe0b0", warn: "#f2c572", bad: "#ff8a7a", round: 12, gap: 8
	})

	// a picture that came with the desktop and that you removed: the one that took its place
	readonly property var gone: Settings.all.wallpapers?.gone ?? {}
	function stand(v) { for (let i = 0; i < 40 && typeof gone[v] === "string"; i++) v = gone[v]; return v }
	function standing(all) { for (const n in all) if (typeof gone[all[n].wallpaper] === "string") all[n] = Object.assign({}, all[n], { wallpaper: stand(all[n].wallpaper) }); return all }

	// ---- surfaces, from behind to in front --------------------------------
	readonly property bool dark: l.dark
	readonly property color base: l.base
	readonly property real through: number(Settings.look.glass, 0.3, 1) ?? l.glass   // 1 is solid
	readonly property bool glass: through < 1
	readonly property color panel: fade(base, through)                               // the open island
	readonly property color pill: fade(base, glass ? Math.max(0.55, through - 0.14) : 1)   // the island at rest
	readonly property color solid: mix(base, text, dark ? 0.025 : 0.03)              // the Settings window
	readonly property color card: fade(text, dark ? 0.075 : 0.055)                   // a thing lying on a panel
	readonly property color hover: fade(text, dark ? 0.09 : 0.07)
	readonly property color press: fade(text, dark ? 0.16 : 0.13)
	readonly property color line: fade(text, dark ? 0.11 : 0.12)                     // only for looks
	readonly property color edge: fade(text, dark ? 0.46 : 0.55)                     // the outline of a control
	readonly property color track: fade(text, dark ? 0.20 : 0.18)
	readonly property color shadow: Qt.rgba(0, 0, 0, dark ? 0.40 : 0.18)
	readonly property color veil: Qt.rgba(0, 0, 0, dark ? 0.45 : 0.28)

	readonly property string tint: ["one", "chosen"].includes(Settings.look.icons) ? Settings.look.icons : "own"      // programs' icons: in their own colours, in one, or only where you are
	readonly property bool bare: l.bare ?? false                                     // nothing on the desktop but the picture
	readonly property bool sky: l.sky ?? false                                       // stars you link, see shell/sky/

	// ---- words ------------------------------------------------------------
	readonly property color text: l.text
	readonly property color text2: fade(text, dark ? 0.76 : 0.80)                    // quieter
	readonly property color text3: fade(text, dark ? 0.64 : 0.72)                    // hints

	// ---- the one accent, and three signals ----------------------------------
	readonly property color accent: colour(Settings.look.accent) ?? l.accent         // what is on, what is chosen
	readonly property color accentInk: ink(accent)                                   // words on it
	readonly property color accentText: readable(accent)                             // it as words
	readonly property color accentSoft: fade(accent, dark ? 0.20 : 0.16)
	readonly property color good: readable(l.good)
	readonly property color warn: readable(l.warn)
	readonly property color bad: readable(l.bad)
	readonly property color badInk: ink(bad)

	// ---- the picture behind everything ------------------------------------
	readonly property string wallpaper: {
		const w = Settings.look.wallpaper || l.wallpaper
		return w === "" ? "" : w.startsWith("/") ? "file://" + w : w.startsWith("~") ? "file://" + Settings.user + w.slice(1)
			: "file://" + Quickshell.shellDir + "/../wallpapers/" + w
	}

	// ---- letters ------------------------------------------------------------
	readonly property string font: "Adwaita Sans"
	readonly property string mono: "Adwaita Mono"
	readonly property real k: number(Settings.look.textScale, 0.8, 2) ?? 1
	readonly property int small: Math.round(12 * k)      // second lines, hints
	readonly property int bar: Math.round(13 * k)        // the island at rest
	readonly property int normal: Math.round(14 * k)
	readonly property int big: Math.round(16 * k)        // a panel's title
	readonly property int title: Math.round(20 * k)      // a page's title
	readonly property int huge: Math.round(44 * k)

	// ---- shapes: every size is a multiple of 4, so it is sharp on any screen ----
	readonly property int round: number(Settings.look.round, 0, 32) ?? l.round       // buttons and rows
	readonly property int roundCard: round === 0 ? 0 : round + 2      // tiles and cards
	readonly property int roundPanel: round === 0 ? 0 : round + 10    // the island, windows of the shell
	readonly property int pad: 12                 // from a panel's edge to what is in it
	readonly property int gap: 8                  // between things
	readonly property int target: 36              // the height of a button

	// ---- speeds ---------------------------------------------------------------
	readonly property real pace: Settings.look.motion === "off" ? 0 : Settings.look.motion === "calm" ? 1.5 : 1
	readonly property bool springy: Settings.look.motion === "spring"      // things swing a little before they rest
	readonly property int quick: 100 * pace       // hover, press, fade
	readonly property int ease: 200 * pace        // things that move
	readonly property int settle: 280 * pace      // things that make room for others
	readonly property int slow: 420 * pace        // the wallpaper
	readonly property var curve: [0.22, 1, 0.36, 1, 1, 1]     // starts at once, comes to rest softly: for easing.type Easing.BezierSpline

	// ---- sums with colours ------------------------------------------------------
	function fade(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
	function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1) }
	function light(c) {
		const f = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
		return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b)
	}
	function contrast(a, b) { const x = light(a), y = light(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05) }
	// black or white words on a colour, whichever reads better
	function ink(c) { const y = light(c); return (y + 0.05) / 0.055 > 1.05 / (y + 0.05) ? "#10131c" : "#ffffff" }
	// a colour as words: moved towards the text colour until it reads well
	function readable(c) {
		const q = Qt.color(c)
		for (let t = 0; t < 1; t += 0.05) { const m = mix(q, text, t); if (contrast(m, base) >= 5) return m }
		return text
	}

	function parse(text) {
		try { return JSON.parse(text || "{}") }
		catch (e) { console.warn("looks.json:", e.message); return {} }
	}
	// A file written by hand may hold anything. A look needs a base, a text and an accent
	// colour; what is no look is passed over, and what is wrong in one is left out.
	function colour(v) { return typeof v === "string" && /^#[0-9a-f]{6}$/i.test(v) ? v : undefined }
	function number(v, least, most) { return typeof v === "number" && isFinite(v) ? Math.max(least, Math.min(most, v)) : undefined }
	function sound(all) {
		const out = {}, room = { glass: [0.3, 1], round: [0, 32], gap: [0, 48] }
		for (const name in all) {
			const own = all[name], l = {}
			if (!colour(own?.base) || !colour(own.text) || !colour(own.accent)) continue
			for (const k in own) {
				const v = room[k] ? number(own[k], ...room[k]) : String(fallback[k])[0] === "#" ? colour(own[k]) : own[k]
				if (v !== undefined && (fallback[k] === undefined || typeof v === typeof fallback[k])) l[k] = v
			}
			if (l.dark === undefined) l.dark = light(Qt.color(l.base)) < 0.2
			out[name] = l
		}
		return out
	}
	function nextWallpaper(way) { Papers.next(way) }
	function next() { Settings.set("look.name", names[(names.indexOf(Settings.look.name) + 1) % names.length]) }

	FileView { id: base1; path: Qt.resolvedUrl("../looks.json"); blockLoading: true }
	FileView {
		id: own
		path: Settings.dir + "/looks.json"
		blockLoading: true
		watchChanges: true
		printErrors: false
		onFileChanged: reload()
		onLoaded: root.mine = root.sound(root.parse(text()))
		onLoadFailed: root.mine = {}
	}
}
