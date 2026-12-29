pragma Singleton

// Bluetooth: what is connected, what this computer knows, and finding new things.
// Never shows or logs a device's address.

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io

Singleton {
	id: root
	readonly property var adapter: Bluetooth.defaultAdapter
	readonly property bool there: adapter !== null
	readonly property bool on: adapter?.enabled ?? false
	readonly property bool held: adapter?.state === BluetoothAdapterState.Blocked      // flight mode, or a key on the computer
	readonly property var devices: adapter ? [...adapter.devices.values] : []
	readonly property var connected: devices.filter(d => d.connected)
	readonly property string icon: !on ? "bluetooth_disabled" : connected.length ? "bluetooth_connected" : "bluetooth"
	readonly property string words: !there ? "None found" : !on ? "Off" : connected.length === 1 ? name(connected[0])
		: connected.length ? connected.length + " devices" : "Nothing connected"
	function set(to) { if (!to) look(false); if (adapter) adapter.enabled = to }

	// a device without a name reports its address instead: then say what it is
	readonly property var address: /^([0-9a-f]{2}[-:_]){5}[0-9a-f]{2}$/i
	readonly property var kinds: ({
		"audio-headphones": ["headphones", "Headphones"], "audio-headset": ["headset_mic", "Headset"], "audio-card": ["speaker", "Speaker"], "input-mouse": ["mouse", "Mouse"],
		"input-keyboard": ["keyboard", "Keyboard"], "input-gaming": ["sports_esports", "Game controller"], "input-tablet": ["draw", "Tablet"], "phone": ["smartphone", "Phone"], "computer": ["computer", "Computer"],
		"video-display": ["tv", "Screen"], "camera-photo": ["photo_camera", "Camera"], "camera-video": ["videocam", "Camera"], "printer": ["print", "Printer"], "multimedia-player": ["music_note", "Player"]
	})
	function named(d) { return d.name !== "" && !address.test(d.name) }
	function name(d) { return named(d) ? d.name : kinds[d.icon]?.[1] ?? "A device without a name" }
	function glyph(d) { return kinds[d.icon]?.[0] ?? "bluetooth" }
	function power(d) { return d.batteryAvailable ? Math.round(d.battery * 100) + " %" : "" }

	readonly property var known: devices.filter(d => d.paired || d.connected).sort((a, b) => b.connected - a.connected || name(a).localeCompare(name(b)))
	readonly property var found: devices.filter(d => !d.paired && !d.connected && named(d))       // in the order they turn up, so nothing moves under your pointer

	// ---- looking for new ones: half a minute, or until you leave the page --------
	readonly property bool looking: adapter?.discovering ?? false
	property bool looked: false            // it has looked at least once, so an empty list means something
	function look(on) {
		if (!adapter || adapter.discovering === on) return
		if (on) clear()
		adapter.discovering = on
		if (on) { looked = false; enough.restart() } else { looked = true; enough.stop() }
	}
	Timer { id: enough; interval: 30000; onTriggered: root.look(false) }

	// ---- joining and leaving ------------------------------------------------------
	property var trying: null
	property string failed: ""             // the path of the last one that did not work
	property string why: ""                // and what to do about it
	property bool pairing: false
	property bool wasThere: false          // it was connected when that went wrong
	// BlueZ keeps every device somebody tried to pair. One that did not pair may be
	// tried again while you look at it, and goes when you leave or look anew
	property var strays: []
	function clear() { for (const d of devices) if (strays.includes(d.dbusPath) && !d.paired && !d.connected) d.forget(); strays = [] }
	function sounds(d) { return d.icon.startsWith("audio-") }
	function join(d) {
		if (trying) return
		failed = ""; why = ""; code = null; trying = d; pairing = !d.paired
		look(false); looked = false        // it has been found, and looking on only disturbs
		// trusted from the start: headphones open their buttons by themselves while they
		// pair, and one you connect yourself may come back by itself later on
		d.trusted = true
		if (d.paired) reach()
		else { asking = true; if (answers.ready) ask(); else alone.restart() }
	}

	// Being paired is not enough for headphones: the line is there, but nobody has
	// asked for their sound, and they hang up again. So this asks, also when the
	// line is there already, which Quickshell's own connect() refuses to do.
	property int tries: 0
	function reach() { tries = 0; link.running = true }
	Process {
		id: link
		command: ["busctl", "--system", "--timeout=40", "call", "org.bluez", root.trying?.dbusPath ?? "/", "org.bluez.Device1", "Connect"]
		stderr: StdioCollector { id: said }
		property int status: 0
		onExited: s => { status = s; weigh.restart() }
	}
	Timer {
		id: weigh
		interval: 60                       // its last words may come after it has gone
		onTriggered: {
			const d = root.trying, t = said.text, status = link.status
			if (!d) return
			if (status !== 0 && /in progress|busy|not ready/i.test(t) && root.tries++ < 8) { again.restart(); return }
			// a mouse that is there needs nothing more; headphones without sound do
			if (status !== 0 && !/already.connected/i.test(t) && (!d.connected || root.sounds(d))) root.why = root.reason(t)
			settle.restart()
		}
	}
	Timer { id: again; interval: 500; onTriggered: if (root.trying) link.running = true }
	function reason(t) {
		return /key.?missing|authentication|refused|rejected/i.test(t) ? "It no longer knows this computer. Forget it, and pair it again."
			: /profile|protocol/i.test(t) ? "It is there, but its sound did not come. Forget it, and pair it again."
			: "It did not answer. Is it on, near, and not busy with your phone?"
	}

	// Somebody on this computer has to say yes to a new device, and the shell can't:
	// without that a mouse connects, drops, and never comes back. This program does,
	// and only while one you chose is pairing: what asks by itself gets no answer.
	// Phones and keyboards show a code, or want one; then the page asks you. The
	// pairing itself goes past Quickshell, which gives up while you still type.
	property bool asking: false            // the new one waits until somebody can answer
	property var code: null                // { kind: "same" | "type" | "show", text }
	function put(kind, text) { if (code?.kind !== kind || code.text !== text) code = { kind, text } }       // a question is printed again and again
	function ask() { alone.stop(); if (asking) { asking = false; if (trying) pair.running = true } }
	Process {
		id: pair
		command: ["busctl", "--system", "--timeout=90", "call", "org.bluez", root.trying?.dbusPath ?? "/", "org.bluez.Device1", "Pair"]
		stderr: StdioCollector {}
		onExited: settle.restart()
	}
	function answer(text) { code = null; if (answers.running) answers.write(text.replace(/[^\x20-\x7e]/g, "").slice(0, 16) + "\n") }
	Process {
		id: answers
		property bool ready: false
		property string heard: ""
		command: ["bluetoothctl", "--agent", "KeyboardDisplay"]
		stdinEnabled: true
		running: root.on && root.trying !== null && root.pairing
		onRunningChanged: if (!running) { ready = false; heard = ""; root.code = null }
		// its questions end without a new line, so every piece counts as it comes. They
		// start a line; the name of a device never does, so no name can pass for one
		stdout: SplitParser { splitMarker: ""; onRead: piece => answers.hear(piece) }
		readonly property var words: [
			[/^Agent registered/m, () => write("default-agent\n")],
			[/^Default agent request successful/m, () => { ready = true; root.ask() }],
			[/^\[agent\] Confirm passkey (\d{6}) \(yes\/no\):/m, m => root.put("same", m[1])],
			[/^\[agent\] Enter (?:passkey \(number in 0-999999\)|PIN code):/m, () => root.put("type", "")],
			[/^\[agent\] (?:Passkey|PIN code): (\w+) *\n/m, m => root.put("show", m[1])],
			// only something that asks by itself: the one you chose gets its yes without
			[/^\[agent\] (?:Accept pairing|Authorize service \S+) \(yes\/no\):/m, () => write("no\n")],
			[/^Request canceled/m, () => root.code = null]
		]
		function hear(piece) {
			heard = (heard + piece).slice(-4000)
			for (;;) {
				const plain = heard.replace(/\x1b\[[0-9;?]*[A-Za-z]|[\x01\x02]/g, "").replace(/\r/g, "\n")
				let first = null, act = null
				for (const [w, f] of words) { const m = plain.match(w); if (m && (!first || m.index < first.index)) { first = m; act = f } }
				if (!first) return
				heard = plain.slice(first.index + first[0].length)
				act(first)
			}
		}
	}
	Timer { id: alone; interval: 2500; onTriggered: root.ask() }       // it never came up: try without
	function busy(d) { return d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting || d === trying }
	Connections {
		target: root.trying
		function onPairedChanged() { if (root.trying.paired) { root.pairing = false; root.code = null; root.reach() } }
	}
	onOnChanged: if (!on) stop()
	onDevicesChanged: if (trying && !devices.includes(trying)) stop()
	function stop() { pair.running = false; link.running = false; weigh.stop(); again.stop(); alone.stop(); pairing = false; asking = false; code = null; trying = null }
	Timer {
		id: settle
		interval: 300
		onTriggered: {
			const d = root.trying
			if (!d || pair.running || link.running || weigh.running || again.running) return
			if (!d.paired) { d.trusted = false; root.strays = [...root.strays, d.dbusPath]; root.why = "It did not pair. Is it still in pairing mode?" }
			else if (!d.connected && root.why === "") root.why = root.reason("")
			if (root.why !== "") { root.failed = d.dbusPath; root.wasThere = d.connected }
			root.pairing = false; root.asking = false; root.code = null; root.trying = null
		}
	}

	// say it when something comes or goes; not for what was there from the start
	property var seen: null
	readonly property string here: JSON.stringify(connected.map(d => [d.dbusPath, name(d), glyph(d)]))
	Timer { interval: 3000; running: root.there && root.seen === null; onTriggered: root.seen = JSON.parse(root.here) }
	onHereChanged: {
		if (seen) news.restart()
		// it came after all, by itself: then nothing is wrong any more
		if (failed !== "" && !wasThere && connected.some(d => d.dbusPath === failed)) { failed = ""; why = "" }
	}
	Timer {
		id: news
		interval: 600                      // the battery is known a moment after the device
		onTriggered: {
			const now = JSON.parse(root.here), was = root.seen
			const came = now.find(n => !was.some(w => w[0] === n[0])), went = was.find(w => !now.some(n => n[0] === w[0]))
			root.seen = now
			if (came) { const d = root.connected.find(d => d.dbusPath === came[0]); Ui.tell("Word", { icon: came[2], text: came[1], more: (d && root.power(d)) || "Connected" }, 2500) }
			else if (went && root.on) Ui.tell("Word", { icon: went[2], text: went[1], more: "Disconnected" })
		}
	}
}
