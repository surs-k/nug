pragma Singleton

// A laptop folded over: which way is up. The motion sensor says it, through
// iio-sensor-proxy, and the hinge says whether to listen at all. Hyprland turns the
// picture, touch and the pen (hypr/parts/fold.lua). Without a sensor nothing runs here.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
	id: root
	property bool feels: false             // there is a sensor
	property bool hinge: false             // the hinge has told something: from then on the sensor only counts while folded
	property bool folded: false
	property bool nothing: false           // asked, and there is no sensor
	property bool served: false            // the service that reads a sensor is there
	property bool held: false              // stays as it is, such as for drawing with the laptop on your knees
	property string way: ""                // normal, left-up, bottom-up or right-up: the edge that is up
	property int turns: 0                  // what Hyprland was told last, in quarter turns
	readonly property bool there: feels || hinge
	readonly property bool follows: Settings.all.fold?.turns ?? true

	readonly property int goal: !follows || hinge && !folded ? 0 : !feels ? (folded ? 2 : 0)
		: ({ "normal": 0, "left-up": 1, "bottom-up": 2, "right-up": 3 })[way] ?? turns
	onGoalChanged: settle.restart()
	onHeldChanged: settle.restart()
	onFoldedChanged: { if (folded) nothing = false; else held = false }
	// not while you are still turning it. A short dark hides how everything takes its new shape
	property bool dark: false
	Timer { id: settle; interval: 300; onTriggered: if (!root.held && root.goal !== root.turns) { root.turns = root.goal; if (Look.pace > 0) { root.dark = true; shut.restart() } else root.tell() } }
	Timer { id: late; interval: 2000; onTriggered: settle.restart() }
	Timer { id: shut; interval: 120; onTriggered: { root.tell(); open.restart() } }
	Timer { id: open; interval: 380; onTriggered: root.dark = false }
	function tell() { Hypr.run(`function() if dream then dream.turn(${turns}) end end`) }
	// the laptop's own screen, by the name of its plug
	function own(name) { return /^(eDP|LVDS|DSI)/.test(name) }

	Process {
		id: look
		readonly property bool wanted: start.done && root.follows && !root.held && !root.nothing && (root.folded || !root.hinge)
		running: wanted && !rest.running
		command: ["sh", "-c", "command -v monitor-sensor > /dev/null || exit 9; exec setpriv --pdeathsig TERM monitor-sensor --accel"]
		stdout: SplitParser {
			onRead: line => {
				const m = /orientation(?: changed)?: ([a-z-]+)/.exec(line)
				if (line.includes("+++")) root.served = true
				if (!m) { if (line.includes("No accelerometer")) root.nothing = true; return }
				root.feels = true
				if (m[1] !== "undefined") root.way = m[1]
			}
		}
		onExited: code => { if (code === 9) root.nothing = true; else if (wanted) rest.start() }
	}
	// a sensor may be silent for a while: some only speak when they are moved, and the one who
	// asks gets an error after 25 seconds. So it is asked again, after a pause
	Timer { id: rest; interval: 5000 }
	Timer { interval: 10000; running: look.running && !root.served; onTriggered: root.nothing = true }
	Timer { id: start; property bool done: false; interval: 2500; running: true; onTriggered: { done = true; Hypr.run("function() if dream then dream.tell_fold(true) end end") } }
	Connections {
		target: Hyprland
		function onRawEvent(e) {
			if (e.name === "custom" && e.data.startsWith("dream-fold ")) { root.folded = e.data.endsWith(" folded"); root.hinge = true }          // in this order, or the sensor is let go for a moment
			// this shell started anew while the picture was turned: the hinge and the sensor get a moment first
			else if (e.name === "custom" && /^dream-turned [1-3]$/.test(e.data)) { root.turns = Number(e.data.slice(-1)); late.restart() }
			// Hyprland read its files anew and stands upright again
			else if (e.name === "configreloaded" && root.turns !== 0) root.tell()
		}
	}
}
