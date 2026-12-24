pragma Singleton

// How busy the computer is, right now and in the last minute. One small reader
// (load.awk) and, with an NVIDIA card, its own nvidia-smi run only while something
// shows the numbers: set "on" while you do. Which programs make it so: computer/Running.qml.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root
	property bool on: false
	property bool failed: false
	property var has: ({})                 // what there is: processor, card, disks. Known from the first look on
	property var now: ({})                 // the last numbers: cpu, gpu, mem, down… One the computer does not tell is not in it
	readonly property bool ready: now.cpu !== undefined
	readonly property bool graphics: has.card !== undefined || (has.nvidia === true && !mute)          // there is something to say about it
	signal beat()                          // new numbers

	readonly property int span: 60         // the last minute, a point a second; null where nobody looked
	property var past: ({})                // { cpu: [oldest … now], … }
	property real last: 0

	Process {
		running: root.on
		command: ["env", "LC_ALL=C", "gawk", "-f", Quickshell.shellDir + "/core/load.awk"]
		stdout: SplitParser {
			onRead: line => {
				let l
				try { l = JSON.parse(line) } catch (e) { return }
				root.failed = false
				if (l.has) root.has = l.has; else if (root.on) root.take(l)
			}
		}
		onExited: if (root.on) root.failed = true
	}
	onOnChanged: if (!on) { now = ({}); card = null; }

	function take(l) {
		if (card) Object.assign(l, card)
		const t = Date.now(), n = last ? Math.min(span + 1, Math.max(1, Math.round((t - last) / 1000))) : span + 1, was = past, next = {}
		for (const k of ["cpu", "gpu", "mem", "down", "up"]) next[k] = [...(was[k] ?? []), ...Array(n - 1).fill(null), k === "mem" ? l.mem / l.memAll : l[k] ?? null].slice(-span - 1)
		last = t; past = next; now = l
		beat()
	}

	// ---- an NVIDIA card tells its numbers only through its own program ------------
	property var card: null
	property bool mute: false              // there is one, but it tells nothing
	Process {
		running: root.on && root.has.nvidia === true
		command: ["setpriv", "--pdeathsig", "TERM", "nvidia-smi", "--query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw,power.limit,clocks.gr", "--format=csv,noheader,nounits", "-l", "1"]
		stdout: SplitParser {
			onRead: line => {
				const f = line.split(/, */), n = i => /^[\d.]+$/.test(f[i]) ? Number(f[i]) : undefined
				if (f.length < 8) return
				root.mute = false
				root.card = { cardName: f[0].replace(/^NVIDIA /, ""), gpu: n(1) === undefined ? undefined : n(1) / 100, cardMem: n(2) * 1024 || undefined, cardMemAll: n(3) * 1024 || undefined, cardHeat: n(4), cardWatt: n(5), cardWattMost: n(6), gpuGhz: n(7) === undefined ? undefined : n(7) / 1000 }
			}
		}
		onExited: { root.card = null; if (root.on) root.mute = true }
	}

	// ---- numbers as words --------------------------------------------------------
	// each gives [number, unit], so the number can be large and the unit small
	function room(kb) { const g = kb / 1048576; return g >= 1000 ? [(g / 1024).toFixed(1), "TB"] : g >= 10 ? [Math.round(g), "GB"] : g >= 1 ? [g.toFixed(1), "GB"] : [Math.round(kb / 1024), "MB"] }
	function pace(bytes) { return fast(bytes * 8 / 1e6) }
	function fast(mbit) { return [mbit >= 10 ? Math.round(mbit) : mbit >= 0.05 ? mbit.toFixed(1) : 0, "Mbit/s"] }
	function bytes(v) { return v >= 1e9 ? [(v / 1e9).toFixed(1), "GB/s"] : [v >= 1e7 ? Math.round(v / 1e6) : (v / 1e6).toFixed(1), "MB/s"] }
	function fine(v) { return v >= 0.0995 || v < 0.0005 ? part(v) : [(v * 100).toFixed(1), "%"] }
	function part(v) { return [Math.round(v * 100), "%"] }
	function say(two) { return two[0] + " " + two[1] }
	// "4 hours 12 min"
	function long(s) {
		const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60), many = (n, w) => n + " " + w + (n === 1 ? "" : "s")
		return d > 0 ? many(d, "day") + (h ? " " + many(h, "hour") : "") : h > 0 ? many(h, "hour") + (m ? " " + m + " min" : "") : m > 0 ? m + " min" : "less than a minute"
	}
}
