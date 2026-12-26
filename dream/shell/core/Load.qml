pragma Singleton

// How busy the computer is, right now and in the last minute. One small reader
// (load.awk) and, with an NVIDIA card, its own nvidia-smi run only while something
// shows the numbers: set "on" while a view of them is open, for new ones every second.
// What shows them all the time says so with eye(), and gets them every third second.
// Which programs make it so: computer/Running.qml.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Singleton {
	id: root
	property bool on: false
	property var eyes: []                  // who shows them all the time
	property bool alone: false             // locked by now, so nobody is looking
	readonly property int every: on ? 1 : eyes.length && !alone ? 3 : 0
	// one for each waiting time: it does not notice when its own changes
	Variants {
		model: root.eyes.length ? [(Settings.all.away?.lockMinutes || 10) * 60 + 5] : []
		IdleMonitor { required property int modelData; timeout: modelData; respectInhibitors: true; onIsIdleChanged: root.alone = isIdle; Component.onDestruction: root.alone = false }
	}
	function eye(who, open) { if (eyes.includes(who) !== open) eyes = open ? [...eyes, who] : eyes.filter(e => e !== who) }
	property bool failed: false
	property var has: ({})                 // what there is: processor, card, disks. Known from the first look on
	property var now: ({})                 // the last numbers: cpu, gpu, mem, down… One the computer does not tell is not in it
	readonly property bool ready: now.cpu !== undefined
	readonly property bool graphics: has.card !== undefined || (has.nvidia === true && !mute)          // there is something to say about it
	signal beat()                          // new numbers

	readonly property int span: 60         // the last minute, a point a second; null where nobody looked
	property var past: ({})                // { cpu: [oldest … now], … }
	property real last: 0

	// asked for more often, or less: a new reader; the numbers stay until it has its first ones
	Variants {
		model: root.every ? [root.every] : []
		Process {
			required property int modelData
			running: true
			command: ["env", "LC_ALL=C", "gawk", "-v", "every=" + modelData, "-f", Quickshell.shellDir + "/core/load.awk"]
			stdout: SplitParser {
				onRead: line => {
					let l
					try { l = JSON.parse(line) } catch (e) { return }
					root.failed = false
					if (l.has) root.has = l.has; else if (root.every) root.take(l)
				}
			}
			onExited: if (root.every) root.failed = true
		}
	}
	onEveryChanged: if (!every) { now = ({}); card = null }

	function take(l) {
		if (l.cpu === undefined && ready) return           // a new reader's first look, which has nothing to compare with yet
		if (card) Object.assign(l, card)
		const t = Date.now(), n = last ? Math.min(span + 1, Math.max(1, Math.round((t - last) / 1000))) : span + 1, next = {}
		for (const k of ["cpu", "gpu", "mem", "down", "up"]) {
			const was = past[k] ?? [], a = was[was.length - 1] ?? null, b = k === "mem" ? l.mem / l.memAll : l[k] ?? null, between = []
			for (let i = 1; i < n; i++) between.push(n < 6 && a !== null && b !== null ? a + (b - a) * i / n : null)       // looked at every third second: straight on
			next[k] = [...was, ...between, b].slice(-span - 1)
		}
		last = t; past = next; now = l
		beat()
	}

	// ---- an NVIDIA card tells its numbers only through its own program ------------
	property var card: null
	property bool mute: false              // there is one, but it tells nothing
	Variants {
		model: root.every && root.has.nvidia === true ? [root.every] : []
		Process {
			required property int modelData
			running: true
			// asked over and over it keeps its first answer to itself until the second one, so it is asked once before
			command: ["setpriv", "--pdeathsig", "TERM", "sh", "-c", '"$@"; exec "$@" -l "$0"', String(modelData), "nvidia-smi", "--query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw,power.limit,clocks.gr", "--format=csv,noheader,nounits"]
			stdout: SplitParser {
				onRead: line => {
					const f = line.split(/, */), n = i => /^[\d.]+$/.test(f[i]) ? Number(f[i]) : undefined
					if (f.length < 8) return
					root.mute = false
					root.card = { cardName: f[0].replace(/^NVIDIA /, ""), gpu: n(1) === undefined ? undefined : n(1) / 100, cardMem: n(2) * 1024 || undefined, cardMemAll: n(3) * 1024 || undefined, cardHeat: n(4), cardWatt: n(5), cardWattMost: n(6), gpuGhz: n(7) === undefined ? undefined : n(7) / 1000 }
				}
			}
			onExited: { root.card = null; if (root.every) root.mute = true }
		}
	}

	// ---- how much of each is in use, 0 to 1 -----------------------------------------
	readonly property var drives: (now.disks ?? []).map((d, i) => ({ name: has.disks?.[i] ?? "", read: d[0], write: d[1], free: d[2], all: d[3], heat: d[4] })).filter(d => d.all > 0)
	readonly property var fullest: drives.reduce((a, d) => !a || d.free / d.all < a.free / a.all ? d : a, null)
	readonly property var parts: ({ cpu: ["memory", "Processor"], gpu: ["developer_board", "Graphics"], mem: ["memory_alt", "Memory"], disk: ["hard_drive", "Fullest disk"] })
	// the ones you want to have in sight, and this computer has
	readonly property var chosen: (Settings.island.loadParts ?? []).filter(k => parts[k] !== undefined && (k !== "gpu" || graphics))
	function share(k) { return k === "mem" ? now.mem / now.memAll : k === "disk" ? fullest ? 1 - fullest.free / fullest.all : undefined : now[k] }

	// ---- numbers as words --------------------------------------------------------
	// each gives [number, unit], so the number can be large and the unit small
	function room(kb) { const g = kb / 1048576; return g >= 1000 ? [(g / 1024).toFixed(1), "TB"] : g >= 10 ? [Math.round(g), "GB"] : g >= 1 ? [g.toFixed(1), "GB"] : [Math.round(kb / 1024), "MB"] }
	function pace(bytes) { return fast(bytes * 8 / 1e6) }
	function fast(mbit) { return [mbit >= 10 ? Math.round(mbit) : mbit >= 0.05 ? mbit.toFixed(1) : 0, "Mbit/s"] }
	function bytes(v) { return v >= 1e9 ? [(v / 1e9).toFixed(1), "GB/s"] : [v >= 1e7 ? Math.round(v / 1e6) : (v / 1e6).toFixed(1), "MB/s"] }
	// how much of something is in use, the way you like to see it: in percent, or in GB
	readonly property bool percent: Settings.all.computer?.percent ?? true
	function much(kb, all) { return percent && all > 0 ? fine(kb / all) : room(kb) }
	function outOf(kb, all) { const a = room(kb), b = room(all); return (a[1] === b[1] ? a[0] : say(a)) + " of " + say(b) }        // "1.5 of 5 GB"
	function fine(v) { return v >= 0.0995 || v < 0.0005 ? part(v) : [(v * 100).toFixed(1), "%"] }
	function part(v) { return [Math.round(v * 100), "%"] }
	function say(two) { return two[0] + " " + two[1] }
	// "4 hours 12 min"
	function long(s) {
		const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60), many = (n, w) => n + " " + w + (n === 1 ? "" : "s")
		return d > 0 ? many(d, "day") + (h ? " " + many(h, "hour") : "") : h > 0 ? many(h, "hour") + (m ? " " + m + " min" : "") : m > 0 ? m + " min" : "less than a minute"
	}
}
