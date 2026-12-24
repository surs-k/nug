pragma Singleton

// How fast your internet is, over the connection you use now: through the VPN when it
// is on. Only when you ask for it; shell/computer/speed.sh does the work.
// Kept in ~/.local/state/dream/speed.json: the speeds, the delay and the day.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	property bool busy: false
	property string part: ""               // what is measured now: down or up
	property real live: 0                  // Mbit/s right now
	property bool waiting: false           // OpenSnitch may be asking you
	property string trouble: ""            // why it stopped, as a sentence
	property var fresh: ({})               // { down, up, delay } of this run
	property var last: ({})                // { when, down, up, delay, vpn }

	function measure() { if (busy) return; busy = true; halted = waiting = false; part = ""; live = 0; trouble = ""; fresh = {}; run.running = true }
	function stop() { if (busy) { halted = true; run.running = false } }
	property bool halted: false
	property bool watched: false           // the view that shows it is open

	Process {
		id: run
		// setpriv: it hears about it when this shell is gone
		command: ["setpriv", "--pdeathsig", "TERM", "bash", Quickshell.shellDir + "/computer/speed.sh"]
		stdout: SplitParser { onRead: l => { try { root.heard(JSON.parse(l)) } catch (e) {} } }
		onExited: { if (root.busy && !root.halted && !root.trouble) root.trouble = "The test stopped halfway."; root.busy = root.waiting = false; root.part = "" }
	}
	function heard(m) {
		if (m.waiting !== undefined) waiting = m.waiting
		else if (m.live !== undefined) { part = m.part; live = m.live / 1000 }
		else if (m.trouble) trouble = ({ refused: "The test server wants no more tests right now. Try again in an hour.",
			offline: Vpn.on ? "There is no internet to measure." : "There is no internet to measure. While the VPN is off, Mullvad may be blocking it.",
			held: "The test server did not answer. If you said no to “curl”, change that in OpenSnitch under Rules.",
			silent: "The test server sends nothing. Try again in a while." })[m.trouble] ?? "The test did not work."
		else if (m.part) { fresh = Object.assign({}, fresh, { [m.part]: m.speed / 1000 }, m.delay !== undefined ? { delay: m.delay } : {}); live = 0; if (m.part === "down") part = "up" }
		else if (m.done) { last = Object.assign({ when: Date.now(), vpn: Vpn.on }, fresh); store.setText(JSON.stringify(last) + "\n"); busy = false
			if (!watched) Ui.tell("Word", { icon: "speed", text: mbit(last.down) + " Mbit/s down" + (last.up ? ", " + mbit(last.up) + " up" : "") }, 4000) }
	}

	function mbit(v) { return Load.fast(v)[0] }
	function day(t) {
		const d = new Date(t), then = new Date(d.getFullYear(), d.getMonth(), d.getDate()), n = new Date(), days = Math.round((new Date(n.getFullYear(), n.getMonth(), n.getDate()) - then) / 864e5)
		return days === 0 ? "Today at " + Qt.formatTime(d, Settings.clock.hours24 === false ? "h:mm AP" : "HH:mm") : days === 1 ? "Yesterday" : days < 7 ? Qt.locale().dayName(d.getDay()) : Qt.locale().toString(d, "d MMMM")
	}

	FileView {
		id: store
		path: Settings.state + "/speed.json"
		blockLoading: true
		printErrors: false
		onLoaded: { try { const l = JSON.parse(text()); if (l && typeof l.down === "number") root.last = l } catch (e) {} }
	}
}
