// How hard the processor works, read every three seconds. A click opens the rest.
import QtQuick
import Quickshell.Io
import qs.core
import qs.parts

Piece {
	id: root
	property var was: null
	property real cpu: 0
	property real used: 0                  // memory, in kB
	property real all: 1
	icon: "memory"
	text: Math.round(cpu * 100) + " %"
	color: cpu > 0.9 || used / all > 0.92 ? Look.warn : Look.text
	tip: "Memory: " + Load.say(Load.room(used)) + " of " + Load.say(Load.room(all))
	Accessible.name: "Processor " + text + ", " + tip
	onTapped: Ui.show("Computer", "", screen)

	Timer { interval: 3000; running: true; repeat: true; triggeredOnStart: true; onTriggered: { stat.reload(); mem.reload() } }
	FileView {
		id: stat
		path: "/proc/stat"
		preload: false
		onLoaded: {
			const n = text().split("\n", 1)[0].trim().split(/\s+/).slice(1, 9).map(Number), sum = n.reduce((a, b) => a + b, 0), idle = n[3] + n[4]
			if (root.was && sum > root.was[0]) root.cpu = Math.max(0, Math.min(1, 1 - (idle - root.was[1]) / (sum - root.was[0])))
			root.was = [sum, idle]
		}
	}
	FileView {
		id: mem
		path: "/proc/meminfo"
		preload: false
		onLoaded: {
			const t = text(), kb = k => Number(new RegExp("^" + k + ":\\s+(\\d+)", "m").exec(t)?.[1] ?? 0)
			root.all = kb("MemTotal") || 1
			root.used = root.all - kb("MemAvailable")
		}
	}
}
