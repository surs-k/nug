// Your internet speed, measured when you ask for it.

import QtQuick
import qs.core
import qs.parts

Column {
	id: root
	readonly property var now: Speed.busy ? Speed.fresh : Speed.last
	readonly property bool shows: Speed.busy || now.down !== undefined
	readonly property real most: Math.max(1, Speed.live, now.down ?? 0, now.up ?? 0)
	spacing: 4
	// a click on OpenSnitch's question closes this view: then the test goes on, and the island says the result
	Component.onCompleted: Speed.watched = true
	Component.onDestruction: Speed.watched = false

	component Lane: Item {
		id: lane
		property string name
		property string part
		readonly property bool live: Speed.busy && Speed.part === part && root.now[part] === undefined
		readonly property real speed: live ? Speed.live : root.now[part] ?? 0
		visible: root.shows
		width: root.width
		height: 32
		Label { width: 84; height: parent.height; text: lane.name; color: lane.live ? Look.text : Look.text2 }
		Bar { x: 88; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 88 - 116; height: 8; part: lane.speed / root.most; pace: lane.live ? 260 : Look.settle; fill: lane.part === "down" ? Look.accent : Look.fade(Look.accent, 0.55) }
		Label { anchors.right: parent.right; width: 108; height: parent.height; horizontalAlignment: Text.AlignRight; even: true; text: lane.speed > 0 ? Speed.mbit(lane.speed) + " Mbit/s" : ""; color: lane.live ? Look.text2 : Look.text }
	}
	Lane { name: "Download"; part: "down" }
	Lane { name: "Upload"; part: "up" }

	Label { visible: Speed.waiting; width: parent.width; text: "OpenSnitch may be asking about “curl”. Allow it there, and the test goes on."; wrapMode: Text.WordWrap; color: Look.text2 }
	Label { visible: Speed.trouble !== ""; width: parent.width; text: Speed.trouble; wrapMode: Text.WordWrap; color: Look.text2 }
	Item {
		width: root.width
		height: 32
		Label {
			width: parent.width - go.width - 12
			height: parent.height
			elide: Text.ElideRight
			font.pixelSize: Look.small
			color: Look.text2
			even: true
			text: Speed.busy ? Speed.part === "" ? "Finding the test server…" : "Measuring…"
				: root.shows ? [Speed.day(root.now.when), root.now.delay !== undefined ? root.now.delay + " ms delay" : "", root.now.vpn ? "with VPN" : ""].filter(t => t).join("  ·  ")
				: "About 10 seconds"
		}
		Button {
			id: go
			anchors.right: parent.right
			implicitHeight: 32
			text: Speed.busy ? "Stop" : root.shows ? "Measure again" : "Measure my internet speed"
			onTapped: Speed.busy ? Speed.stop() : Speed.measure()
		}
	}
}
