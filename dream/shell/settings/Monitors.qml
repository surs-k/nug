pragma Singleton

// The screens: how they stand, trying something else, and keeping it. Nothing
// is stored before you say so. Until then it goes back by itself, and Hyprland
// has a clock of its own for that, should the shell stop on the way.
// Only names, makes and sizes are read; a screen's serial number never is.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core

Singleton {
	id: root
	property var list: []                  // { name, label, width, height, hz, x, y, scale, turn, off, modes: [["1920x1080", "60.00"], …] }
	property var was: null                 // how it was, while something new is tried
	property var kept: ({})                // what goes into the settings when you keep it: { name: null } forgets one
	property int left: 0                   // seconds until it goes back
	property bool failed: false
	readonly property var on: list.filter(s => !s.off)
	readonly property var stored: Settings.all.screens ?? {}

	// a laptop that is folded over turns its own screen by itself, on top of what is chosen here
	function folded(name) { return Fold.own(name) ? Fold.turns : 0 }
	function find(name) { return list.find(s => s.name === name) ?? null }
	function wide(s) { return Math.round((s.turn % 2 ? s.height : s.width) / s.scale) }
	function tall(s) { return Math.round((s.turn % 2 ? s.width : s.height) / s.scale) }

	// sizes that give whole pixels, so everything stays sharp
	function sizes(s) {
		const out = []
		for (let k = 90; k <= 360; k++) if (s.width * 120 % k === 0 && s.height * 120 % k === 0) out.push(k / 120)
		return out
	}
	// the few worth choosing from, each the nearest that is sharp, and the one in use
	function steps(s) {
		const all = sizes(s), near = t => all.reduce((a, b) => Math.abs(b - t) < Math.abs(a - t) ? b : a, 1)
		return [...new Set([0.75, 1, 1.25, 1.5, 1.75, 2, 2.5, 3].map(near).concat([s.scale]))].sort((a, b) => a - b)
	}
	function clean(s, scale) { const all = sizes(s); return all.reduce((a, b) => Math.abs(b - scale) < Math.abs(a - scale) ? b : a, all[0] ?? 1) }

	// ---- trying ----------------------------------------------------------------------
	function attempt(name, change) { place(list.map(s => s.name === name ? Object.assign({}, s, change) : s), [name]) }
	// after a change of size the others move up, so no gap and no overlap stays
	function place(next, names) {
		const more = settle(next)
		const seen = {}
		for (const s of more) { const o = find(s.name); if (names.includes(s.name) || o.x !== s.x || o.y !== s.y) seen[s.name] = s }
		if (!was) was = list
		kept = Object.assign({}, kept, seen)
		list = more
		left = 15
		send(more, true)
	}
	function forget(name) {
		if (!was) was = list
		kept = Object.assign({}, kept, { [name]: null })
		left = 15
		send(list, true, name)
	}
	function keep() {
		if (!was) return
		const all = JSON.parse(JSON.stringify(stored))
		for (const n in kept) if (kept[n] === null) delete all[n]; else { const s = kept[n]; all[n] = { mode: mode(s), x: s.x, y: s.y, scale: s.scale, turn: s.turn, off: s.off } }
		was = null; kept = {}; left = 0
		Hypr.run("function() if dream then dream.trial = (dream.trial or 0) + 1 end end")
		Settings.set("screens", Object.keys(all).length ? all : undefined)
	}
	function back() {
		if (!was) return
		const old = was
		was = null; kept = {}; left = 0
		list = old
		send(old, false)
	}
	Timer { interval: 1000; repeat: true; running: root.left > 0; onTriggered: if (--root.left === 0) root.back() }

	function mode(s) { return s.width + "x" + s.height + "@" + s.hz }
	function lua(s, own) {
		if (!/^[\w-]+$/.test(s.name) || !/^\d+x\d+@[\d.]+$/.test(mode(s))) return ""
		return own ? `hl.monitor({ output = "${s.name}", mode = "preferred", position = "auto", scale = "auto", transform = 0, disabled = false }) `
			: `hl.monitor({ output = "${s.name}", mode = "${mode(s)}", position = "${Math.round(s.x)}x${Math.round(s.y)}", scale = ${Number(s.scale).toFixed(6)}, transform = ${(Number(s.turn) + folded(s.name)) % 4}, disabled = ${s.off === true} }) `
	}
	function send(states, trial, forgotten) {
		// the ones that stay on first: there is always one to stand on
		const say = l => [...l].sort((a, b) => a.off - b.off).map(s => lua(s, s.name === forgotten)).join("")
		const watch = trial ? `if dream then dream.trial = (dream.trial or 0) + 1 local n = dream.trial hl.timer(function() if dream.trial == n then ${say(was)} end end, { timeout = 18000, type = "oneshot" }) end` : "if dream then dream.trial = (dream.trial or 0) + 1 end"
		Hypr.run(`function() ${say(states)} ${watch} end`)
		soon.restart()
	}

	// ---- where they can stand ----------------------------------------------------------
	function hits(a, x, y, others) { return others.some(o => x < o.x + wide(o) && o.x < x + wide(a) && y < o.y + tall(o) && o.y < y + tall(a)) }
	// every place beside another screen, as near as it gets to x and y
	function spots(s, x, y, others) {
		const w = wide(s), h = tall(s), out = [], near = (v, all) => { const hit = all.find(a => Math.abs(a - v) < Math.max(60, w * 0.06)); return hit ?? v }
		for (const o of others) {
			const ow = wide(o), oh = tall(o)
			const along = near(Math.max(o.y - h + 120, Math.min(o.y + oh - 120, y)), [o.y, o.y + oh - h, o.y + (oh - h) / 2])
			const over = near(Math.max(o.x - w + 120, Math.min(o.x + ow - 120, x)), [o.x, o.x + ow - w, o.x + (ow - w) / 2])
			out.push([o.x + ow, along], [o.x - w, along], [over, o.y + oh], [over, o.y - h])
		}
		return out.map(p => [Math.round(p[0]), Math.round(p[1])]).filter(p => !hits(s, p[0], p[1], others)).sort((a, b) => Math.hypot(a[0] - x, a[1] - y) - Math.hypot(b[0] - x, b[1] - y))
	}
	function drop(name, x, y) {
		const s = find(name), others = on.filter(o => o.name !== name), spot = spots(s, x, y, others)[0]
		if (spot && (spot[0] !== s.x || spot[1] !== s.y)) place(list.map(o => o === s ? Object.assign({}, s, { x: spot[0], y: spot[1] }) : o), [name])
	}
	// with an arrow key: to that side of the nearest other one, middle to middle
	function nudge(name, dx, dy) {
		const s = find(name), others = on.filter(o => o.name !== name), w = wide(s), h = tall(s)
		const to = others.map(o => dx ? [dx > 0 ? o.x + wide(o) : o.x - w, Math.round(o.y + (tall(o) - h) / 2)] : [Math.round(o.x + (wide(o) - w) / 2), dy > 0 ? o.y + tall(o) : o.y - h])
			.filter(p => !hits(s, p[0], p[1], others) && (dx ? (p[0] - s.x) * dx > 4 : (p[1] - s.y) * dy > 4))
			.sort((a, b) => Math.hypot(a[0] - s.x, a[1] - s.y) - Math.hypot(b[0] - s.x, b[1] - s.y))[0]
		if (to) place(list.map(o => o === s ? Object.assign({}, s, { x: to[0], y: to[1] }) : o), [name])
	}
	// one after the other, each beside those that stand already; then all start at 0, 0
	function settle(next) {
		const done = []
		for (const s of next.filter(o => !o.off).sort((a, b) => a.x + a.y - b.x - b.y)) {
			const c = Object.assign({}, s)
			if (done.length) {
				const touches = done.some(o => (c.x === o.x + wide(o) || o.x === c.x + wide(c)) && c.y < o.y + tall(o) && o.y < c.y + tall(c) || (c.y === o.y + tall(o) || o.y === c.y + tall(c)) && c.x < o.x + wide(o) && o.x < c.x + wide(c))
				if (!touches || hits(c, c.x, c.y, done)) { const p = spots(c, c.x, c.y, done)[0]; if (p) { c.x = p[0]; c.y = p[1] } }
			}
			done.push(c)
		}
		const x0 = Math.min(...done.map(s => s.x)), y0 = Math.min(...done.map(s => s.y))
		for (const c of done) { c.x -= x0; c.y -= y0 }
		return next.map(s => done.find(d => d.name === s.name) ?? s)
	}

	// ---- asking Hyprland ----------------------------------------------------------------
	function refresh() { if (!ask.running) ask.running = true }
	Timer { id: soon; interval: 900; onTriggered: root.refresh() }
	Connections { target: Hyprland; function onRawEvent(e) { if (/^monitor(added|removed)/.test(e.name)) soon.restart() } }
	Process {
		id: ask
		command: ["hyprctl", "monitors", "all", "-j"]
		stdout: StdioCollector {
			onStreamFinished: {
				let l
				try { l = JSON.parse(text) } catch (e) { root.failed = true; return }
				root.failed = false
				root.list = l.filter(m => /^[\w-]+$/.test(m.name) && m.name !== "FALLBACK" && !(Quickshell.env("DREAM_STAGE") && m.name.startsWith("WAYLAND"))).map(m => ({
					name: m.name, label: root.label(m.name, m.make ?? "", m.model ?? ""), width: m.width, height: m.height, hz: (m.refreshRate ?? 60).toFixed(2), x: m.x, y: m.y,
					scale: root.clean(m, m.scale || 1), turn: ((m.transform ?? 0) + 4 - root.folded(m.name)) % 4, off: m.disabled === true,
					modes: (m.availableModes ?? []).map(v => /^(\d+x\d+)@([\d.]+)Hz$/.exec(v)).filter(v => v).map(v => [v[1], v[2]])
				})).sort((a, b) => a.off - b.off || a.x - b.x || a.y - b.y)
			}
		}
	}
	function label(name, make, model) {
		const built = /^(eDP|LVDS|DSI)/.test(name) ? "The computer's own screen" : ""
		const short_ = make.replace(/\b(inc|corp|corporation|co|ltd|gmbh|electric company|electronics|computer|technologies)\b\.?,?/gi, "").replace(/[\s,.]+$/, "").trim()
		if (built || !/[a-z]/i.test(model) || /^0x/i.test(model)) return built || (short_ ? short_ + " screen" : "Screen " + name)
		return model.toLowerCase().startsWith(short_.split(" ")[0].toLowerCase()) ? model : (short_ + " " + model).trim()
	}
}
