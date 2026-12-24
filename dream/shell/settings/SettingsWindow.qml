// The Settings window. It is only there while it is open; closing it gives
// everything back.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.panels

Scope {
	id: root
	// should the shell have stopped while it waited for a new key
	Component.onCompleted: Hypr.run('hl.dsp.submap("reset")')

	LazyLoader {
		activeAsync: Ui.settings
		FloatingWindow {
			id: win
			title: "Settings"
			implicitWidth: 960
			implicitHeight: 660
			minimumSize: Qt.size(720, 480)
			color: Look.solid
			onClosed: Ui.settings = false
			Body { anchors.fill: parent; focus: true }
		}
	}

	// ---- the first greeting: once, and whenever you ask for it ------------------------
	LazyLoader {
		activeAsync: Way.welcome
		Welcome { onDone: { Way.welcome = false; seen.setText("1\n") } }
	}
	FileView {
		id: seen
		path: Settings.state + "/welcome"
		printErrors: false
		onLoadFailed: why => { if (why === FileViewError.FileNotFound && !Quickshell.env("DREAM_STAGE")) soon.start() }
	}
	Timer { id: soon; interval: 1500; onTriggered: Way.welcome = true }
}
