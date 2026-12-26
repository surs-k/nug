pragma Singleton

// What runs, for a person: programs with windows, those without, and the parts of the
// system. One small reader (programs.awk) runs only while something shows them: set "on".
// It counts whole programs; which windows, name and picture each has is worked out here.
// With "cards" it also says how much of the graphics card each one keeps busy.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core

Singleton {
	id: root
	property var askers: []                // [{ who, cards }]: gone with the last of them
	readonly property bool on: askers.length > 0
	function ask(who, yes, card) { askers = [...askers.filter(a => a.who !== who), ...(yes ? [{ who, cards: card === true }] : [])] }
	property bool held: false              // somebody is on the list: then no line moves away
	property bool failed: false
	property bool ready: false
	property var lines: ({})               // key: { name, icon, use, ram, wins, … }
	property var open: []                  // keys: with a window
	property var rest: []                  // keys: yours, without a window
	property var parts: []                 // keys: of the system
	property var weight: ({})              // key: how much of the computer each took lately: { all, use, gpu, ram }
	property var first: ({ use: [], gpu: [], ram: [] })       // keys: who uses the most of it
	property string by: ""                 // what the list is sorted by: use, gpu or ram; "" is all together
	property var whole: ({ use: 0, gpu: 0, ram: 0 })          // what all of them take together
	onByChanged: if (last) sort(true)

	// ---- who uses the graphics card: an NVIDIA one says it through its own program -----
	readonly property bool cards: askers.some(a => a.cards)
	property bool drawn: false             // the card does tell
	property var round: ({})               // number of a process: [share, memory in kB]
	property var coming: ({})
	property var titles: []
	Variants {
		model: root.on && root.cards && Load.has.nvidia === true ? [1] : []
		Process {
			required property int modelData
			running: true
			command: ["setpriv", "--pdeathsig", "TERM", "nvidia-smi", "pmon", "-s", "um", "-d", "2"]
			stdout: SplitParser {
				onRead: l => {
					const f = l.trim().split(/\s+/)
					if (l[0] === "#") { if (f[1] === "gpu") root.titles = f.slice(1); return }
					const at = n => { const v = Number(f[root.titles.indexOf(n)]); return isFinite(v) ? v : 0 }, pid = at("pid")
					if (pid > 0) { const was = root.coming[pid] ?? [0, 0]; root.coming[pid] = [was[0] + at("sm") / 100, was[1] + at("fb") * 1024] }
					all.restart()
				}
			}
		}
	}
	Timer { id: all; interval: 60; onTriggered: { root.round = root.coming; root.coming = ({}); root.drawn = true } }        // a round comes in one go

	Variants {
		model: root.on ? [Load.has.card !== undefined ? 1 : 0] : []
		Process {
			required property int modelData
			running: true
			command: ["env", "LC_ALL=C", "gawk", "-v", "card=" + modelData, "-f", Quickshell.shellDir + "/computer/programs.awk"]
			stdout: SplitParser { onRead: l => { if (!root.on) return; try { root.take(JSON.parse(l)) } catch (e) { if (!(e instanceof SyntaxError)) console.warn("programs:", e.message) } } }
			onExited: if (root.on) root.failed = true
		}
	}
	onOnChanged: if (on) { failed = false; Hyprland.refreshToplevels() } else { ready = false; last = null; weight = ({}); first = ({ use: [], gpu: [], ram: [] }); round = ({}); drawn = false }
	onHeldChanged: if (!held && last) sort()
	Connections { target: root.on ? Hyprland : null; function onRawEvent(e) { if (e.name === "openwindow" || e.name === "closewindow") Hyprland.refreshToplevels() } }

	// ---- from programs to lines ---------------------------------------------------
	property var last: null
	function take(l) {
		const all = new Map(), of = new Map(), wins = new Map()
		for (const r of l.all) {
			const g = { pid: r[0], born: r[1], com: r[2], heavy: r[3], unit: r[4], use: r[5], ram: r[6], kind: r[7], from: r[8], pids: r[9], gpu: r[10] ?? 0, held: r[11] ?? 0 }
			all.set(g.pid, g)
			for (const p of g.pids) { of.set(p, g.pid); if (round[p]) { g.gpu += round[p][0]; g.held += round[p][1] } }
			if (g.held > 0) drawn = true
		}
		for (const w of Hyprland.toplevels.values) {
			const cls = (w.wayland?.appId || w.lastIpcObject?.class || "").toLowerCase()
			let g = all.get(of.get(w.lastIpcObject?.pid))
			// a program in a box of its own (Flatpak) may give a number that means nothing out here
			if (!g && cls) g = [...all.values()].find(x => x.kind === 0 && (x.unit.toLowerCase() === cls || x.com.toLowerCase() === cls))
			if (g?.kind === 0) wins.set(g.pid, [...(wins.get(g.pid) ?? []), w])
		}
		// what the card did for all of them is what it says itself; the shares are fitted into it
		const said = [...all.values()].reduce((n, g) => n + g.gpu, 0), card = Load.now.gpu ?? said
		if (said > card) for (const g of all.values()) g.gpu *= said > 0 ? card / said : 0
		// a command in a terminal belongs to the terminal's line, a helper to its program
		const shells = /^(ba|z|fi|da|nu|k)?sh$|^(tmux|screen|sudo|doas|su|reaper|systemd-run)/
		const home = (g, deep) => {
			if (wins.has(g.pid) || deep > 20) return g
			const up = all.get(Math.abs(g.from))
			if (!up || up.kind !== 0) return g
			if (g.from < 0) return !appOf(g) && g.use < 0.05 && g.ram < 400000 ? home(up, deep + 1) : g
			const h = home(up, deep + 1)
			return wins.has(h.pid) || !shells.test(h.com) && !appOf(g) ? h : g
		}
		const out = {}, add = (x, g) => { x.use += g.use; x.ram += g.ram; x.gpu += g.gpu; x.held += g.held }, put = (key, g, more) => {
			const x = out[key] = out[key] ?? Object.assign({ key: key, pid: g.pid, born: g.born, use: 0, ram: 0, gpu: 0, held: 0, pids: [], wins: [], others: [], count: 0 }, more)
			add(x, g)
			return x
		}
		const homes = new Map()
		for (const g of all.values()) {
			const h = g.kind === 0 ? home(g, 0) : g, w = wins.get(h.pid)
			homes.set(g.pid, h.pid)
			// a helper nobody started by hand is a part of the system
			const own = w || !shells.test(h.com) && !/^sshd/.test(h.com) && (h.unit || appOf(h) || shells.test(all.get(h.from)?.com ?? "") || h.use > 0.05)
			if (g.kind === 0 && h.kind === 0 && own) {
				const x = put(h.pid + ":" + h.born, h === g ? g : Object.assign({}, h, { use: 0, ram: 0, gpu: 0, held: 0 }), Object.assign({ yours: true, wins: w ?? [] }, w ? faceOf(w[0], h) : face(h)))
				if (h !== g) add(x, g)
				if (g.from >= 0 || h === g) x.pids = x.pids.concat(g.pids)
			} else { const name = part(g); put("part " + name, g, { yours: false, name: name, icon: "", sub: "" }) }
		}
		// what a program started but what counts by itself stays when that one is ended
		for (const k in out) if (out[k].yours) out[k].others = [...all.values()].filter(g => homes.get(g.pid) === g.pid && g.pid !== out[k].pid).map(g => g.pid)
		// two of the same: the title says which is which
		const twice = {}
		for (const k in out) if (out[k].yours) { const n = out[k].name; if (!twice[n]) twice[n] = []; twice[n].push(out[k]) }
		for (const n in twice) for (const x of twice[n]) x.sub = leaving[x.key] ? lines[x.key]?.sub ?? "" : x.wins.length > 1 ? x.wins.length + " windows" : twice[n].length > 1 && x.wins.length ? Wins.title(x.wins[0]) : ""

		const w = {}, most = Load.now.memAll || 16e6, sum = { use: 0, gpu: card, ram: 0 }
		for (const k in out) {
			// with nothing to do, the bigger one comes first
			const x = out[k], now = { use: x.use + x.ram * 1e-9, gpu: x.gpu + x.held * 1e-9, ram: x.ram / most }, was = weight[k]
			now.all = now.use + now.ram + x.gpu
			if (was) for (const n in now) now[n] = was[n] * 0.6 + now[n] * 0.4
			w[k] = now; sum.use += x.use; sum.ram += x.ram
		}
		weight = w; whole = sum
		// what ended while somebody is on the list keeps its place until they leave it
		if (held) for (const k of [...open, ...rest]) if (!out[k] && lines[k]) out[k] = Object.assign({}, lines[k], { ended: true, use: 0, ram: 0, gpu: 0, held: 0 })
		last = out
		const mine = Object.keys(out).filter(k => !out[k].ended && k !== linux)
		first = ({
			use: calm(first.use, mine.filter(k => out[k].yours || w[k].use > 0.08), "use"),
			gpu: calm(first.gpu, mine.filter(k => out[k].yours && out[k].held + out[k].gpu > 0 || w[k].gpu > 0.08), "gpu"),
			ram: calm(first.ram, mine.filter(k => out[k].yours && out[k].ram > 20000 || out[k].ram > 1500000), "ram")
		})
		lines = out
		if (!held || !ready) sort()
		ready = true
	}
	function sort(anew) {
		for (const k in last) if (last[k].ended) delete last[k]
		const keys = Object.keys(last), what = by || "all"
		open = calm(anew ? [] : open, keys.filter(k => last[k].yours && last[k].wins.length), what)
		rest = calm(anew ? [] : rest, keys.filter(k => last[k].yours && !last[k].wins.length), what)
		parts = calm(anew ? [] : parts, keys.filter(k => !last[k].yours), what)
	}
	// the most used first; two only change places when the difference is clear
	function calm(was, now, what) {
		const heavy = k => weight[k]?.[what] ?? 0, out = was.filter(k => now.includes(k))
		if (!ready || !was.length) return now.sort((a, b) => heavy(b) - heavy(a))
		for (const k of now) if (!out.includes(k)) { let i = out.length; while (i > 0 && heavy(out[i - 1]) < heavy(k)) i--; out.splice(i, 0, k) }
		for (let again = true, n = 0; again && n < 40; n++) { again = false; for (let i = 1; i < out.length; i++) if (heavy(out[i]) > heavy(out[i - 1]) * 1.25 + 0.01) { [out[i - 1], out[i]] = [out[i], out[i - 1]]; again = true } }
		return out.length === was.length && out.every((k, i) => k === was[i]) ? was : out
	}
	// the few that use the most of it: "use", "gpu" or "ram". The system is only named when it takes a lot
	function top(what, n) { return first[what].slice(0, n).map(k => lines[k]).filter(x => x) }

	// all the others, so that a short list adds up to all that is used
	readonly property string linux: "part Linux itself"
	function others(few, what) {
		let yours = 0, parts = 0, some = false
		for (const k in lines) if (k !== linux && !few.some(x => x.key === k)) { if (!lines[k].yours) parts += lines[k][what]; else { yours += lines[k][what]; if (what !== "gpu" || lines[k].held + lines[k].gpu > 0) some = true } }
		const line = (key, name, v, tip) => { const x = { key: key, name: name, yours: false, tip: tip ?? "", use: 0, gpu: 0, ram: 0 }; x[what] = v; return x }
		if (what === "gpu") parts = Math.max(0, whole.gpu - yours - few.reduce((s, x) => s + x.gpu, 0))        // and what the card does not explain
		return [...(some ? [line("-rest", "Your other programs", yours)] : []), line("-parts", "The desktop and the system", parts),
			...(what === "gpu" ? [] : [line(linux, "Linux itself", lines[linux]?.[what] ?? 0, what === "use" ? "Its core and the drivers" : "Its core, the drivers, what programs share, and a reserve it always keeps")])]
	}
	function sum(keys, what) { return keys.reduce((n, k) => n + (lines[k]?.[what] ?? 0), 0) }

	// ---- names and pictures ----------------------------------------------------------
	property var known: ({})
	function appOf(g) {
		const id = g.unit + "|" + g.com
		if (known[id] !== undefined) return known[id]
		const plain = s => s.replace(/[^A-Za-z0-9]+/g, "-").toLowerCase()
		return known[id] = (g.unit && Apps.every.find(a => plain(a.id) === plain(g.unit))) || (g.com.length > 2 && Apps.every.find(a => !a.runInTerminal && (Apps.starts(a, g.com) || a.startupClass === g.com || g.com.length === 15 && (a.command[0] ?? "").split("/").pop().startsWith(g.com)))) || (g.unit && DesktopEntries.heuristicLookup(g.unit)) || null
	}
	function face(g) { const a = appOf(g); return { name: a?.name ?? nice[g.com] ?? upper(g.com), icon: a?.icon ?? "", glyph: a ? "" : "terminal", sub: "" } }
	function faceOf(w, g) { const a = Wins.app(w), f = face(g); return { name: a?.name || f.name, icon: Wins.icon(w) || f.icon, glyph: "", sub: "" } }
	function upper(s) { return s.charAt(0).toUpperCase() + s.slice(1) }
	readonly property var nice: ({ python3: "Python", python: "Python", node: "Node.js", java: "Java", gawk: "A script", cc1plus: "Building a program", cargo: "Cargo", make: "Make", sleep: "Sleep" })
	function part(g) {
		const c = g.com
		return g.pid === 2 ? "Linux itself" : /^(qs|quickshell|\.quickshell)/.test(c) ? "Dream, this desktop" : /^Hyprland|^start-hypr|^uwsm/.test(c) ? "Hyprland, which places the windows" : /^(pipewire|wireplumber)/.test(c) ? "Sound"
			: c === "Xwayland" ? "Windows of older programs" : /^dbus/.test(c) ? "Messages between programs" : /^xdg-/.test(c) ? "What programs share" : /^(NetworkManager|wpa_supplicant|iwd|systemd-network|systemd-resolve|nm-)/.test(c) ? "Network"
			: c === "bluetoothd" ? "Bluetooth" : /^mullvad/.test(c) ? "Mullvad VPN" : /^opensnitch/.test(c) ? "OpenSnitch firewall" : /^(dockerd|containerd|docker-proxy)/.test(c) ? "Containers" : /^(sddm|login|agetty)/.test(c) ? "Login" : /^(libvirtd|virt|qemu)/.test(c) ? "Virtual machines"
			: /^(udisksd|gvfs|btrfs|snapper)/.test(c) ? "Disks and files" : /^(systemd|init|\(sd-pam\)|polkit|rtkit|udev)/.test(c) ? "System services" : /^(ba|z|fi|da|nu|k)?sh$|^(tmux|screen|ssh|sudo|su)/.test(c) ? "Command lines" : /^hypr/.test(c) ? "Lock, idle and passwords" : upper(c)
	}

	// ---- ending -----------------------------------------------------------------------
	property var leaving: ({})             // key: a Goodbye
	Component { id: bye; Goodbye {} }
	function start(key) {
		const line = lines[key]
		if (leaving[key]) return leaving[key]
		if (!line?.yours || line.ended) return null
		const g = bye.createObject(root, { line: line })
		g.over.connect(gone => root.left(key, g, gone))
		leaving = Object.assign({}, leaving, { [key]: g })
		return g
	}
	function quit(key) { start(key) }
	function force(key) {
		const line = lines[key]
		if (leaving[key]) return leaving[key].force()
		if (line?.yours && !line.ended) start(key)?.force()
	}
	function left(key, g, gone) {
		const l = Object.assign({}, leaving); delete l[key]; leaving = l
		g.destroy()
		if (gone && lines[key]) { lines = Object.assign({}, lines, { [key]: Object.assign({}, lines[key], { ended: true, use: 0, ram: 0, gpu: 0, held: 0 }) }); last = lines; if (!held) sort() }
	}
}
