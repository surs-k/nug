// The other programs wear the look too: bin/dress writes their colours, letters
// and icons to places that belong to Dream. It runs when the look has changed and is
// saved, and once after login, in case an update brought something new.

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
	id: root
	readonly property string worn: JSON.stringify([Look.l.base, Look.l.text, Look.accent, Look.l.good, Look.l.warn, Look.l.bad, Look.dark, Look.l.icons, Settings.terminal.picture, See.of("kitty")])
	// bin/dress reads your file. A theme you only look at is not in it yet, so it waits for
	// the save; else the programs would get the theme before it, and keep it
	readonly property string due: Settings.settled ? worn : ""
	property string told: ""               // what the programs wear, or are about to
	property bool begun: false             // its first value is no change; the timer below sees to the login
	Component.onCompleted: { told = due; begun = true }
	onDueChanged: if (begun) ask()
	function ask() { if (due !== "" && due !== told) wait.restart() }
	function go() { told = due; dress.running = true }
	Timer { id: wait; interval: 120; onTriggered: if (!dress.running && root.due !== "" && root.due !== root.told) root.go() }
	Timer { interval: 4000; running: true; onTriggered: if (!dress.running && root.due !== "") root.go(); else restart() }
	Process {
		id: dress
		command: [Quickshell.shellDir + "/../bin/dress"]
		// it changed again meanwhile, or it did not work: once more
		property bool failed: false
		onExited: code => { if (code !== 0 && !failed) { failed = true; root.told = "" } else failed = false; Qt.callLater(root.ask) }
	}
}
