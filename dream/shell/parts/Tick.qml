// Once a second while it runs, in step with a moment you give it, so that a
// clock counting towards that moment (or away from it) never skips a second.

import QtQuick

Item {
	id: root
	property bool running: false
	property real at: 0                    // that moment, in ms
	signal ticked()
	visible: false
	Component.onCompleted: go()
	onRunningChanged: go()
	onAtChanged: go()
	function go() {
		if (!running) { beat.stop(); return }
		ticked()
		beat.interval = 1005 - ((Date.now() - at) % 1000 + 1000) % 1000
		beat.restart()
	}
	Timer { id: beat; onTriggered: root.go() }
}
