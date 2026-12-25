pragma Singleton

// What runs, for a person: programs with windows, those without, and the parts of the
// system. One small reader (programs.awk) runs only while something shows them: set "on".
// It counts whole programs; which windows, name and picture each has is worked out here.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core

Singleton {
	id: root
	property bool on: false
	property bool held: false              // somebody is on the list: then no line moves away
	property bool failed: false
	property bool ready: false
	property var lines: ({})               // key: { name, icon, use, ram, wins, … }
	property var open: []                  // keys: with a window
	property var rest: []                  // keys: yours, without a window
	property var parts: []                 // keys: of the system
	property var weight: ({})              // how much of the computer each took lately
	readonly property var usual: ({ use: 0, ram: 0 })

	Process {
		running: root.on
		command: ["env", "LC_ALL=C", "gawk", "-f", Quickshell.shellDir + "/computer/programs.awk"]
		stdout: SplitParser { onRead: l => { if (!root.on) return; try { root.take(JSON.parse(l)) } catch (e) { if (!(e instanceof SyntaxError)) console.warn("programs:", e.message) } } }
		onExited: if (root.on) root.failed = true
	}
	onOnChanged: if (on) { failed = false; Hyprland.refreshToplevels() } else { ready = false; last = null; weight = ({}) }
	onHeldChanged: if (!held && last) sort()
	Connections { target: root.on ? Hyprland : null; function onRawEvent(e) { if (e.name === "openwindow" || e.name === "closewindow") Hyprland.refreshToplevels() } }

	// ---- from programs to lines ---------------------------------------------------
	property var last: null
	function take(l) {
		const all = new Map(), of = new Map(), wins = new Map()
		for (const r of l.all) {
			const g = { pid: r[0], born: r[1], com: r[2], heavy: r[3], unit: r[4], use: r[5], ram: r[6], kind: r[7], from: r[8], pids: r[9] }
			all.set(g.pid, g)
			for (const p of g.pids) of.set(p, g.pid)
		}
		for (const w of Hyprland.toplevels.values) {
			const cls = (w.wayland?.appId || w.lastIpcObject?.class || "").toLowerCase()
			let g = all.get(of.get(w.lastIpcObject?.pid))
			// a program in a box of its own (Flatpak) may give a number that means nothing out here
			if (!g && cls) g = [...all.values()].find(x => x.kind === 0 && (x.unit.toLowerCase() === cls || x.com.toLowerCase() === cls))
			if (g?.kind === 0) wins.set(g.pid, [...(wins.get(g.pid) ?? []), w])
		}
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
		const out = {}, put = (key, g, more) => {
			const x = out[key] = out[key] ?? Object.assign({ key: key, pid: g.pid, born: g.born, use: 0, ram: 0, pids: [], wins: [], others: [], count: 0 }, more)
			x.use += g.use; x.ram += g.ram
			return x
		}
		const homes = new Map()
		for (const g of all.values()) {
			const h = g.kind === 0 ? home(g, 0) : g, w = wins.get(h.pid)
			homes.set(g.pid, h.pid)
			// a helper nobody started by hand is a part of the system
			const own = w || !shells.test(h.com) && !/^sshd/.test(h.com) && (h.unit || appOf(h) || shells.test(all.get(h.from)?.com ?? "") || h.use > 0.05)
			if (g.kind === 0 && h.kind === 0 && own) {
				const x = put(h.pid + ":" + h.born, h === g ? g : Object.assign({}, h, { use: 0, ram: 0 }), Object.assign({ yours: true, wins: w ?? [] }, w ? faceOf(w[0], h) : face(h)))
				if (h !== g) { x.use += g.use; x.ram += g.ram }
				if (g.from >= 0 || h === g) x.pids = x.pids.concat(g.pids)
			} else { const name = part(g); put("part " + name, g, { yours: false, name: name, icon: "", sub: "" }) }
		}
		// what a program started but what counts by itself stays when that one is ended
		for (const k in out) if (out[k].yours) out[k].others = [...all.values()].filter(g => homes.get(g.pid) === g.pid && g.pid !== out[k].pid).map(g => g.pid)
		// two of the same: the title says which is which
		const twice = {}
		for (const k in out) if (out[k].yours) { const n = out[k].name; if (!twice[n]) twice[n] = []; twice[n].push(out[k]) }
		for (const n in twice) for (const x of twice[n]) x.sub = leaving[x.key] ? lines[x.key]?.sub ?? "" : x.wins.length > 1 ? x.wins.length + " windows" : twice[n].length > 1 && x.wins.length ? Wins.title(x.wins[0]) : ""

		const w = {}, most = Load.now.memAll || 16e6
		for (const k in out) { const now = out[k].use + out[k].ram / most; w[k] = weight[k] === undefined ? now : weight[k] * 0.6 + now * 0.4 }
		weight = w
		// what ended while somebody is on the list keeps its place until they leave it
		if (held) for (const k of [...open, ...rest]) if (!out[k] && lines[k]) out[k] = Object.assign({}, lines[k], { ended: true, use: 0, ram: 0 })
		last = out
		lines = out
		if (!held || !ready) sort()
		ready = true
	}
	function sort() {
		for (const k in last) if (last[k].ended) delete last[k]
		const keys = Object.keys(last)
		open = calm(open, keys.filter(k => last[k].yours && last[k].wins.length))
		rest = calm(rest, keys.filter(k => last[k].yours && !last[k].wins.length))
		parts = calm(parts, keys.filter(k => !last[k].yours))
	}
	// the most used first; two only change places when the difference is clear
	function calm(was, now) {
		const heavy = k => weight[k] ?? 0, out = was.filter(k => now.includes(k))
		if (!ready) return now.sort((a, b) => heavy(b) - heavy(a))
		for (const k of now) if (!out.includes(k)) { let i = out.length; while (i > 0 && heavy(out[i - 1]) < heavy(k)) i--; out.splice(i, 0, k) }
		for (let again = true, n = 0; again && n < 40; n++) { again = false; for (let i = 1; i < out.length; i++) if (heavy(out[i]) > heavy(out[i - 1]) * 1.25 + 0.01) { [out[i - 1], out[i]] = [out[i], out[i - 1]]; again = true } }
		return out.length === was.length && out.every((k, i) => k === was[i]) ? was : out
	}
	// the few that use the most: "use" or "ram". The system is only named when it takes a lot
	function top(what, n) {
		const least = what === "use" ? 0.005 : 20000, much = what === "use" ? 0.08 : 1500000
		return Object.values(lines).filter(x => !x.ended && x.key !== linux && x[what] > (x.yours ? least : much)).sort((a, b) => b[what] - a[what]).slice(0, n)
	}

	// the memory of all the others, so that a short list adds up to all that is used
	readonly property string linux: "part Linux itself"
	function others(few) {
		let yours = 0, parts = 0
		for (const k in lines) if (k !== linux && !few.some(x => x.key === k)) { if (lines[k].yours) yours += lines[k].ram; else parts += lines[k].ram }
		return [{ key: "-rest", name: "Your other programs", ram: yours }, { key: "-parts", name: "The desktop and the system", ram: parts },
			{ key: linux, name: "Linux itself", ram: lines[linux]?.ram ?? 0, tip: "Its core, the drivers, what programs share, and a reserve it always keeps" }].filter(x => x.ram > 1024)
	}
	function sum(keys) { return keys.reduce((n, k) => n + (lines[k]?.ram ?? 0), 0) }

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
		if (gone && lines[key]) { lines = Object.assign({}, lines, { [key]: Object.assign({}, lines[key], { ended: true, use: 0, ram: 0 }) }); last = lines; if (!held) sort() }
	}
}
