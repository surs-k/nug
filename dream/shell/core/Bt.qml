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
	readonly property var other: Who.app(["blueman-manager"])                                   // for devices that want a code, which this page can't ask for
	function openOther() { Ui.close(); Apps.start(other) }

	// ---- looking for new ones: half a minute, or until you leave the page --------
	readonly property bool looking: adapter?.discovering ?? false
	property bool looked: false            // it has looked at least once, so an empty list means something
	function look(on) {
		if (!adapter || adapter.discovering === on) return
		adapter.discovering = on
		if (on) { looked = false; enough.restart() } else { looked = true; enough.stop() }
	}
	Timer { id: enough; interval: 30000; onTriggered: root.look(false) }

	// ---- joining and leaving ------------------------------------------------------
	property var trying: null
	property string failed: ""             // the path of the last one that did not work
	property bool pairing: false
	function join(d) {
		failed = ""; trying = d; pairing = !d.paired
		if (d.paired) d.connect()
		else if (answers.ready) d.pair()
		else { asking = true; alone.restart() }
	}

	// Somebody on this computer has to say yes to a new device, and the shell can't:
	// without that a mouse connects, drops, and never comes back. This program says it,
	// for things that show no code, and only while you look or pair. A device that
	// asks by itself gets no yes from it.
	property bool asking: false            // the new one waits until somebody can answer
	function ask() { alone.stop(); if (asking) { asking = false; trying?.pair() } }
	Process {
		id: answers
		property bool ready: false
		command: ["bluetoothctl", "--agent", "NoInputNoOutput"]
		stdinEnabled: true
		running: root.on && (root.looking || root.trying !== null)
		onRunningChanged: if (!running) ready = false
		stdout: SplitParser {
			onRead: line => {
				if (line.includes("Agent registered")) answers.write("default-agent\n")
				else if (line.includes("Default agent request successful")) { answers.ready = true; root.ask() }
			}
		}
	}
	Timer { id: alone; interval: 2500; onTriggered: root.ask() }       // it never came up: try without
	function busy(d) { return d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting || d.pairing || (d === trying && pairing) }
	Connections {
		target: root.trying
		// once it is paired it may come back by itself later on, and we want it now
		function onPairedChanged() { const d = root.trying; if (d.paired) { root.pairing = false; d.trusted = true; if (!d.connected) d.connect() } }
		function onPairingChanged() { if (!root.trying.pairing) settle.restart() }
		function onStateChanged() { if (root.trying.state !== BluetoothDeviceState.Connecting) settle.restart() }
	}
	Timer {
		id: settle
		interval: 300
		onTriggered: {
			const d = root.trying
			if (!d || d.pairing || d.state === BluetoothDeviceState.Connecting) return
			if (!d.connected) root.failed = d.dbusPath
			root.pairing = false; root.asking = false; root.trying = null
		}
	}

	// say it when something comes or goes; not for what was there from the start
	property var seen: null
	readonly property string here: JSON.stringify(connected.map(d => [d.dbusPath, name(d), glyph(d)]))
	Timer { interval: 3000; running: root.there && root.seen === null; onTriggered: root.seen = JSON.parse(root.here) }
	onHereChanged: if (seen) news.restart()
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
