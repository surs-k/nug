pragma Singleton

// The look Constellations: which figures stand in the sky, what each one opens, and
// whether the sky is called over the windows. shell/sky/ draws it, data/stars.json
// holds the real stars. What a figure does is written as in keys.json ("app files").
//   sky.stars   how the stars you link look: soft, bright or rays
//   sky.line    the line between them: thread, dust or chart
//   sky.meteors a message comes with a shooting star: always, sky (only when you see it) or never
//   sky.links   after how many links the rest draws itself
//   sky.keys    another thing for a figure: { "lyra": "run spotify" }
//   sky.own     figures you drew

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.settings

Singleton {
	id: root

	readonly property bool on: Look.sky
	readonly property int links: Look.number(Settings.sky.links, 1, 12) ?? 3
	readonly property string stars: ["bright", "rays"].includes(Settings.sky.stars) ? Settings.sky.stars : "soft"
	readonly property string line: ["dust", "chart"].includes(Settings.sky.line) ? Settings.sky.line : "thread"
	readonly property var data: { const t = on ? file.text() : ""; try { return t ? JSON.parse(t) : none } catch (e) { console.warn("stars.json:", e.message); return none } }
	readonly property var none: ({ figures: [], skies: [] })
	FileView { id: file; path: root.on ? Quickshell.shellDir + "/data/stars.json" : ""; blockLoading: true }

	// ---- the sky over the windows ---------------------------------------------------
	property bool called: false
	property var screen: null
	property bool map: false               // every figure with its name
	property bool changing: false          // on the map: a click changes what a figure opens
	property bool drawing: false           // you link a figure of your own
	property string card: ""               // the figure whose card is open; "draft" is the one just drawn
	property point menu: Qt.point(-1, -1)  // a right click on the empty sky

	function call(where) { Ui.close(); map = drawing = changing = false; card = ""; menu = Qt.point(-1, -1); screen = where ?? Ui.here(); called = true }
	function close() { called = map = drawing = changing = false; card = ""; menu = Qt.point(-1, -1) }
	function change(where) { call(where); changing = map = true }
	function flip() { if (!on) return; if (called) close(); else call() }
	function chart(where) { if (!on) Ui.toggle("AllKeys"); else if (called && map) close(); else if (Ui.open === "AllKeys") Ui.close(); else { call(where); map = true } }
	// in this look the key for all keys brings the map of the stars, and a tap on Super,
	// if you gave the launcher that key in Settings, the stars themselves
	function takes(does, tap) {
		if (!on) return false
		if (does === "open AllKeys") { chart(); return true }
		if (!tap || does !== "open Launcher") return false
		if (Ui.open !== "" && !called) Ui.close(); else flip()
		return true
	}
	onOnChanged: close()
	Connections { target: Quickshell; function onScreensChanged() { if (root.called && !Quickshell.screens.includes(root.screen)) root.close() } }
	Connections { target: Ui; function onOpenChanged() { if (Ui.open !== "" && root.called) root.close() } }

	// ---- the figures -------------------------------------------------------------------
	// { id, name, as, does, own, changed, shape }
	readonly property var own: Array.isArray(Settings.sky.own) ? Settings.sky.own.filter(o => o && typeof o.do === "string" && Array.isArray(o.stars) && o.stars.length > 1 && Array.isArray(o.links) && o.links.length > 0) : []
	readonly property var all: data.figures.map(f => {
		const to = Settings.sky.keys?.[f.id]
		return { id: f.id, name: f.name, as: f.as, does: typeof to === "string" ? to : f.do, own: false, changed: typeof to === "string", needs: f.needs ?? "", shape: f }
	}).concat(on ? own.map((o, i) => ({ id: o.id ?? "own" + i, name: "Your own", as: "", does: o.do, own: true, changed: false, needs: "", shape: o })) : [])
	readonly property var list: checked ? all.filter(f => f.does !== "" && !missing.includes(f.id)) : []
	readonly property string ids: list.map(f => f.id).join(" ")
	function find(id) { return list.find(f => f.id === id) ?? null }

	// a program that is not there leaves its figure out
	property bool checked: false
	property var missing: []
	readonly property var wanted: on ? all.filter(f => !f.own && !f.changed).map(f => [f.id, f.needs || (f.does.startsWith("app ") ? Settings.apps[f.does.slice(4)] ?? "" : "")]).filter(f => f[1]).reduce((l, f) => l.concat(f), []) : []
	readonly property string wants: on ? JSON.stringify(wanted) + Apps.every.length : ""
	onWantsChanged: if (on) again.restart()
	Timer { id: again; interval: 30; onTriggered: look.running = true }
	Process {
		id: look
		command: ["sh", "-c", 'set -f; while [ $# -gt 1 ]; do id=$1; line=$2; shift 2
			case $line in
				"~/"*) [ -e "$HOME/${line#??}" ] ;;
				/*) [ -e "${line%% *}" ] ;;
				"flatpak run "*) a=; for w in ${line#flatpak run }; do case $w in -*) ;; *) a=$w; break ;; esac; done; [ -e "/var/lib/flatpak/exports/bin/$a" ] || [ -e "$HOME/.local/share/flatpak/exports/bin/$a" ] ;;
				*) command -v "${line%% *}" > /dev/null ;;
			esac || echo "$id"; done', "sh", ...root.wanted]
		stdout: StdioCollector { onStreamFinished: { root.missing = text.split("\n").filter(l => l); root.checked = true } }
	}

	// ---- what they do ---------------------------------------------------------------------
	readonly property var pages: [["Sound", "volume_up", "open Home.sound"], ["Network", "wifi", "open Home.network"], ["Bluetooth", "bluetooth", "open Home.bluetooth"], ["Calendar", "calendar_month", "open Home.calendar"], ["Computer", "monitoring", "open Computer"], ["Find anything", "search", "open Launcher"], ["Power", "power_settings_new", "open Power"], ["Settings", "tune", "do settings"]]
	function app(does) { const m = /^(?:run|sh|app) (.*)$/.exec(does), line = m ? (does.startsWith("app ") ? Settings.apps[m[1]] : m[1].replace(/^gtk-launch (\S+)$/, "$1")) : ""; return line ? Apps.every.find(a => a.id === line || Apps.starts(a, line)) ?? null : null }
	function word(does) {
		const f = data.figures.find(f => f.do === does), p = pages.find(p => p[2] === does), k = KeyList.all.find(k => k.does === does)
		return f?.opens ?? p?.[0] ?? (k ? Finder.more[k.id]?.[2] ?? k.name : app(does)?.name ?? does.split(/[ /]/).pop())
	}
	function key(does) { const k = KeyList.all.find(k => k.does === does && k.keys.length > 0); return k ? KeyList.pretty(KeyList.first(k), k.series).join(" ") : "" }
	function face(does) {
		const p = pages.find(p => p[2] === does), a = p ? null : app(does), k = KeyList.all.find(k => k.does === does)
		return { name: word(does), does: does, icon: a ? a.icon || "none" : "", glyph: p?.[1] ?? Finder.more[k?.id]?.[0] ?? ({ "app terminal": "terminal", "app files": "folder", "app browser": "language", "app editor": "edit_note" })[does] ?? "apps" }
	}
	// a web address or a command of your own, as you typed it
	function typed(t) {
		if (/^(https?:\/\/)?[\w-]+(\.[\w-]+)+(\/\S*)?$/.test(t)) return [{ name: "Open " + t.replace(/^https?:\/\//, ""), about: "Website", glyph: "language", icon: "", does: "run xdg-open " + (/^https?:/.test(t) ? t : "https://" + t) }]
		return t.length > 1 ? [{ name: "Run " + t, about: "Command", glyph: "terminal", icon: "", does: "run " + t }] : []
	}
	// everything a figure could open, the programs you use most first
	function choices(text, now) {
		const q = Apps.clean(text.trim()), roles = Object.keys(Apps.roles).filter(r => Settings.apps[r]).map(r => Object.assign(face("app " + r), { about: app("app " + r)?.name ?? "" })).filter(c => c.name)
		const views = pages.map(p => face(p[2])).concat(KeyList.all.filter(k => /^(open|do) /.test(k.does) && !k.series && Finder.more[k.id]?.[2]).map(k => face(k.does)))
		const all = [...roles, ...Apps.usual.filter(a => !Apps.roleOf[a.id]).map(a => ({ name: a.name, icon: a.icon || "none", does: "run " + Programs.line(a) })), ...views], seen = {}
		const each = all.filter(c => !seen[c.does] && (seen[c.does] = true))
		if (q !== "") return each.map(c => [Math.max(Apps.fit(c.name, q), Apps.fit(c.about, q) * 0.9), c]).filter(c => c[0] > 20).sort((a, b) => b[0] - a[0]).map(c => c[1]).concat(typed(text.trim()))
		return now ? [Object.assign(face(now), { about: "Now" }), ...each.filter(c => c.does !== now)] : each
	}
	// ---- what comes of it ---------------------------------------------------------------------
	// the window it opens: sky/Arrive.qml waits for it, with four stars of the figure in the
	// order of the corners: top left, top right, bottom right, bottom left
	readonly property string opens: ["soft", "figure"].includes(Settings.windows.opens) ? Settings.windows.opens : "corners"
	property var sent: null
	property string trial: ""              // "Try" shows it: a window of this kind closes again by itself
	function send(where, figure) {
		if (opens === "soft" || Look.pace === 0 || !figure) return
		const s = figure.stars, most = f => s.reduce((b, p) => f(p) > f(b) ? p : b, s[0])
		sent = { screen: where, box: figure.box, stars: [most(p => -p.x - p.y), most(p => p.x - p.y), most(p => p.x + p.y), most(p => p.y - p.x)] }
		Hypr.run(`function() if dream then dream.tell(8, "${trial === "kitty" ? "kitty" : ""}") end end`)
		waits.restart()
	}
	function landed(it) { if (sent === it) sent = null }
	Timer { id: waits; interval: 8000; onTriggered: root.sent = null }

	// a message: a shooting star, behind the windows' place or over them. Says whether one comes
	signal fell(var screen)
	property var falling: null             // the screen it falls on over the windows
	function clear(where) { return (Hyprland.monitorFor(where)?.activeWorkspace?.toplevels.values.length ?? 1) === 0 }
	function meteor(where) {
		if (!on || Settings.sky.meteors === "never" || Look.pace === 0 || called || Ui.open !== "" || !where) return false
		if (clear(where)) fell(where)
		else if (Settings.sky.meteors === "sky" || falling) return false
		else falling = where
		return true
	}
	signal show(string id, bool whole)     // "Try" wants to see a figure: its lines, or all that comes of it

	function perform(does, where) {
		if (does.startsWith("open ")) { const p = does.slice(5).split("."); Ui.show(p[0], p[1], where) }
		else Finder.perform(does)
	}
	function give(id, does) {
		const f = all.find(f => f.id === id)
		if (!f) return
		if (f.own) { Settings.set("sky.own", own.map((o, i) => (o.id ?? "own" + i) === id ? Object.assign({}, o, { do: does }) : o)); return }
		const keys = Object.assign({}, Settings.sky.keys)
		if (does === undefined || does === f.shape.do) delete keys[id]; else keys[id] = does
		Settings.set("sky.keys", keys)
	}
	function add(figure) { const id = "own-" + Date.now().toString(36); Settings.set("sky.own", own.concat([Object.assign({ id: id }, figure)])); return id }
	function remove(id) { Settings.set("sky.own", own.filter((o, i) => (o.id ?? "own" + i) !== id)) }

	// ---- how a star looks --------------------------------------------------------------------
	function starFace(star) { return (stars === "soft" ? "star" : stars === "rays" && (star.mag ?? 3) < 1.6 ? "ray" : "sun") + star.kind }
	function starWide(star) { return star.size * (stars === "soft" ? 1 : 1.5 + 0.30 * Math.max(0, Math.min(3.4, 3.4 - (star.mag ?? 3)))) }

	// the lock screen has the same stars: "dream lock" reads them from this file, one a line:
	// screen, how far right of and above its middle, how wide, which picture. All in the
	// screen's own points, as hyprlock counts
	property var told: ({})
	function tell(screen, figures, w, h, scale) {
		if (!on || w < 100 || h < 100) return
		const n = v => Math.round(v * scale)
		told = Object.assign({}, told, { [screen]: figures.reduce((l, f) => l.concat(f.stars), []).map(s => [screen, n(s.x - w / 2), n(h / 2 - s.y), n(starWide(s)), starFace(s)].join(" ")).join("\n") })
		tells.restart()
	}
	Timer { id: tells; interval: 1200; onTriggered: { const t = Object.values(root.told).join("\n") + "\n"; if (t !== kept.text()) kept.setText(t) } }
	FileView { id: kept; path: Settings.state + "/stars"; atomicWrites: true; printErrors: false }

	// ---- where they stand ------------------------------------------------------------------
	// for a screen of this size: { id: { id, stars: [{ x, y, size, kind, dim, reach }], links, box, k } }
	readonly property var kinds: [-0.22, 0, 0.30, 0.60, 1, 1.35, 1.80]        // the colour of star0.png to star6.png, see wallpapers/stars.py
	function place(shown, w, h) {
		const out = {}, way = s => Math.abs(Math.log(w / h * s.h / s.w)), sky = [...data.skies].sort((a, b) => way(a) - way(b))[0]
		if (!sky || w < 100 || h < 100) return out
		const k = sky.k * Math.pow(Math.min(w / sky.w, h / sky.h), 0.93)
		for (const f of shown.filter(f => !f.own)) {
			const at = sky.at[f.id] ?? [0.5, 0.5], s = f.shape
			out[f.id] = finish(f.id, outline(s, s.turn, s.size * k).map((p, i) => ({ x: p[0] + at[0] * w, y: p[1] + at[1] * h, mag: s.stars[i][3], kind: kind(s.stars[i][4]) })), s.links, k)
		}
		for (const f of shown.filter(f => f.own)) {
			const s = f.shape, same = Math.abs(s.w / s.h / (w / h) - 1) < 0.03, r = same ? w / s.w : Math.pow(Math.min(w / s.w, h / s.h), 0.93)
			const mid = [0, 1].map(i => (Math.min(...s.stars.map(p => p[i])) + Math.max(...s.stars.map(p => p[i]))) / 2)
			let p = s.stars.map(p => ({ x: mid[0] * w + (p[0] - mid[0]) * s.w * r, y: mid[1] * h + (p[1] - mid[1]) * s.h * r, mag: p[2], kind: p[3] }))
			if (!same) p = free(p, Object.values(out), w, h, 70 * k)
			out[f.id] = finish(f.id, p, s.links, k)
		}
		return out
	}
	function kind(bv) { return kinds.reduce((best, v, i) => Math.abs(v - bv) < Math.abs(kinds[best] - bv) ? i : best, 0) }
	function finish(id, stars, links, k) {
		const q = Math.max(0.85, Math.min(1.4, Math.sqrt(k)))
		stars.forEach((s, i) => {
			const next = Math.min(400, ...stars.filter((_, j) => j !== i).map(o => Math.hypot(o.x - s.x, o.y - s.y)))
			s.size = Math.round((40 + 15 * (4.6 - Math.max(0, s.mag))) * q)
			s.dim = s.mag > 3.6 ? 0.86 : 1
			s.reach = Math.max(14, Math.min(40 * q, next * 0.46))
		})
		const xs = stars.map(s => s.x), ys = stars.map(s => s.y), l = Math.min(...xs), t = Math.min(...ys)
		return { id: id, stars: stars, links: links, k: q, box: { x: l, y: t, w: Math.max(...xs) - l, h: Math.max(...ys) - t } }
	}
	// the figure as you see it from the ground, north up, then turned, its longer side "size" long
	function outline(f, turn, size) {
		const rad = Math.PI / 180, on = f.stars.map(s => { const a = s[1] * rad, d = s[2] * rad; return [Math.cos(d) * Math.cos(a), Math.cos(d) * Math.sin(a), Math.sin(d)] })
		const sum = [0, 1, 2].map(i => on.reduce((n, v) => n + v[i], 0)), long = Math.hypot(...sum), ra = Math.atan2(sum[1], sum[0]), de = Math.asin(sum[2] / long), t = turn * rad
		const flat = f.stars.map(s => {
			const a = s[1] * rad, d = s[2] * rad, c = Math.sin(de) * Math.sin(d) + Math.cos(de) * Math.cos(d) * Math.cos(a - ra)
			const x = -Math.cos(d) * Math.sin(a - ra) / c, y = -(Math.cos(de) * Math.sin(d) - Math.sin(de) * Math.cos(d) * Math.cos(a - ra)) / c
			return [x * Math.cos(t) - y * Math.sin(t), x * Math.sin(t) + y * Math.cos(t)]
		})
		const x = flat.map(p => p[0]), y = flat.map(p => p[1]), l = Math.min(...x), r = Math.max(...x), u = Math.min(...y), b = Math.max(...y), k = size / Math.max(r - l, b - u)
		return flat.map(p => [(p[0] - (l + r) / 2) * k, (p[1] - (u + b) / 2) * k])
	}
	// how near a point comes to a figure's stars and lines
	function away(x, y, fig) {
		let d = 1e9
		for (const s of fig.stars) d = Math.min(d, Math.hypot(s.x - x, s.y - y))
		for (const [i, j] of fig.links) d = Math.min(d, beside(x, y, fig.stars[i], fig.stars[j]))
		return d
	}
	function beside(x, y, a, b) {
		const dx = b.x - a.x, dy = b.y - a.y, t = Math.max(0, Math.min(1, ((x - a.x) * dx + (y - a.y) * dy) / Math.max(1, dx * dx + dy * dy)))
		return Math.hypot(a.x + t * dx - x, a.y + t * dy - y)
	}
	function island(x, y, w) { return y < 110 && Math.abs(x - w / 2) < 320 }
	// the nearest empty place for a figure drawn on a screen of another shape
	function free(stars, others, w, h, room) {
		let best = stars, least = 1e9
		for (let r = 0; r < Math.max(w, h); r += 40) for (let n = 0; n < Math.max(1, r / 20); n++) {
			const a = n * 40 / Math.max(1, r), dx = r * Math.cos(a), dy = r * Math.sin(a)
			let bad = 0
			for (const s of stars) {
				const x = s.x + dx, y = s.y + dy
				if (x < 40 || y < 40 || x > w - 40 || y > h - 80 || island(x, y, w)) bad += 200
				for (const o of others) bad += Math.max(0, room - away(x, y, o))
			}
			if (bad < least) { least = bad; best = stars.map(s => Object.assign({}, s, { x: s.x + dx, y: s.y + dy })) }
			if (bad === 0) return best
		}
		return best
	}
	// small stars in the empty places, to draw with; always the same ones on the same screen
	function loose(figures, w, h) {
		const out = [], taken = Object.values(figures), q = Math.max(0.85, Math.min(1.4, Math.min(w, h) / 1080)), gap = 70 * q
		let seed = 7
		const roll = () => (seed = (seed * 16807) % 2147483647) / 2147483647
		for (let n = 0; n < 2600 && out.length < 150; n++) {
			const x = 44 + roll() * (w - 88), y = 44 + roll() * (h - 150), mag = 3.7 + roll() * 0.8, kind = Math.floor(roll() * 5)
			if (island(x, y, w) || out.some(o => Math.hypot(o.x - x, o.y - y) < gap) || taken.some(f => (x > f.box.x - 50 && x < f.box.x + f.box.w + 50 && y > f.box.y - 84 && y < f.box.y + f.box.h + 50) || away(x, y, f) < 58 * q)) continue
			out.push({ x: x, y: y, mag: mag, kind: kind })
		}
		return finish("draft", out, [], q * q)
	}
}
