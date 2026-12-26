// Programs that open faster: what is made ready quietly after the login.
//   speed.terminal   one terminal stands ready, so a new window only takes a moment
//   speed.warm       the files of the programs you use are read into memory once
// and the island's own views.
// How a program itself is started is bin/start.

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
	id: root
	readonly property bool stage: Quickshell.env("DREAM_STAGE") !== null
	readonly property string dream: Quickshell.shellDir + "/../bin/dream"

	// a setting also tells its first value, while the login is busiest: that one is not a change
	property bool begun: false
	Component.onCompleted: begun = true

	// Hyprland starts it with the desktop (hypr/parts/start.lua); this follows the setting
	readonly property bool stands: Settings.speed.terminal && /^(\S*\/)?kitty$/.test(Settings.apps.terminal ?? "")
	onStandsChanged: if (begun && !stage) Quickshell.execDetached(stands ? ["systemctl", "--user", "start", "dream-terminal.service"] : [dream, "terminal", "off"])

	// half a minute after the login, once; "dream warm" decides if there is room for it
	Timer { interval: 30000; running: !root.stage; onTriggered: warm.running = true }
	readonly property bool warms: Settings.speed.warm
	onWarmsChanged: if (begun) warm.running = true
	Process { id: warm; command: [root.dream, "warm", root.warms ? "" : "off"] }

	readonly property string hint: Hints.now     // the terminal's hints begin with the desktop

	// the views you open most are read once when it is quiet, one after the other: the first
	// time you open one is then as quick as the second
	property var views: ["Home", "Launcher", "Computer", "Calendar", "Notice", "Level", "Looks"]
	property var made: []
	Timer {
		interval: 400; repeat: true
		running: !root.stage && root.views.length > 0 && late.done
		onTriggered: { const n = root.views[0]; root.views = root.views.slice(1); root.made = [...root.made, Qt.createComponent(Qt.resolvedUrl("../island/" + n + ".qml"), Component.Asynchronous)] }
	}
	Timer { id: late; property bool done: false; interval: 4000; running: true; onTriggered: done = true }
}
