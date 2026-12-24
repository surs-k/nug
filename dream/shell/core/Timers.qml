pragma Singleton

// One small timer. It is gone when the desktop restarts, and needs nothing
// but a sound file, which it does without if there is none.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	property real ends: 0                  // the moment it is over, in ms; 0 while it does not count
	property real rest: 0                  // what was left when you paused it, in ms
	property int minutes: 0                // what you set it to
	readonly property bool paused: rest > 0
	readonly property bool running: ends > 0 || paused          // there is a timer, counting or paused
	property string left: ""               // "24 min", in the last minute "45 s"; for the island
	property bool rang: false              // time is up, and you have not said yet that you heard it

	function start(min) {
		const m = Math.min(1440, Math.max(0, Number(min) || 0))
		if (m === 0) return
		minutes = Math.ceil(m)
		rest = 0
		ends = Date.now() + m * 60000
		heard()
		tick()
	}
	function begin(min) { start(min); if (running) Ui.tell("Word", { icon: "timer", text: words(over()), more: "Until " + until(), run: () => Ui.show("Home", "timer") }, 2500) }          // with a key
	function until() { return Notices.clocked(new Date(Date.now() + over())) }          // "2:05"
	function heard() { rang = false; bell.running = false; Notices.gone("timer") }
	function pause() { if (ends > 0) { rest = Math.max(1, ends - Date.now()); ends = 0; tick() } }
	function resume() { if (paused) { ends = Date.now() + rest; rest = 0; tick() } }
	function flip() { if (paused) resume(); else pause() }
	function stop() { ends = 0; rest = 0; left = ""; step.stop() }
	function add(min) { if (paused) rest += min * 60000; else if (ends > 0) ends += min * 60000; else return start(min); minutes += min; tick() }
	function over() { return paused ? rest : ends > 0 ? Math.max(0, ends - Date.now()) : 0 }      // what is left now, in ms

	function words(ms) {
		if (ms <= 60000) return Math.ceil(ms / 1000) + " s"
		const m = Math.ceil(ms / 60000), h = Math.floor(m / 60)
		return h === 0 ? m + " min" : h + " h" + (m % 60 ? " " + m % 60 + " min" : "")
	}
	// wakes only when the words change: once a minute, in the last minute once a second
	function tick() {
		step.stop()
		const ms = over()
		if (!running) return
		if (ms <= 0) return done()
		left = words(ms)
		if (paused) return
		const unit = ms > 60000 ? 60000 : 1000
		step.interval = ms - Math.floor((ms - 1) / unit) * unit + 5
		step.start()
	}
	Timer { id: step; onTriggered: root.tick() }

	readonly property string passed: minutes === 1 ? "1 minute has passed." : minutes + " minutes have passed."
	function done() {
		stop()
		rang = true
		bell.running = true
		Notices.say({
			key: "timer", name: "Timer", glyph: "timer", level: "important", title: "Time is up", text: passed,
			run: () => root.heard(), actions: [{ text: "5 more minutes", run: () => root.begin(5) }]
		})
	}
	Connections { target: Notices; enabled: root.rang; function onListChanged() { if (!Notices.find("timer")) root.heard() } }
	Process {
		id: bell
		command: ["sh", "-c", 'for f in alarm-clock-elapsed complete bell; do f=/usr/share/sounds/freedesktop/stereo/$f.oga; [ -r "$f" ] && exec pw-play "$f"; done']
	}
}
