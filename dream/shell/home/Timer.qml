// A small timer: pick minutes or type them. While it runs it shows what is left;
// when it is over it rings, and says so here too.

import QtQuick
import qs.core
import qs.parts

Column {
	id: root
	spacing: 8
	readonly property string mood: Timers.rang ? "over" : Timers.running ? "runs" : "idle"
	property string clock: ""
	Component.onCompleted: { see(); Qt.callLater(settle) }
	onMoodChanged: { see(); Qt.callLater(settle) }
	function settle() { (mood === "over" ? done : mood === "runs" ? pause : presets.itemAt(Math.max(0, [5, 10, 25].indexOf(Timers.minutes))))?.forceActiveFocus() }
	function see() {
		const s = Math.ceil(Timers.over() / 1000), two = n => String(n).padStart(2, "0")
		clock = (s >= 3600 ? Math.floor(s / 3600) + ":" + two(Math.floor(s / 60) % 60) : String(Math.floor(s / 60))) + ":" + two(s % 60)
	}
	Tick { running: Timers.ends > 0; at: Timers.ends; onTicked: root.see() }          // only while this page is open
	Connections { target: Timers; function onLeftChanged() { root.see() } function onMinutesChanged() { root.see() } }

	// a figure typed anywhere goes into the field
	Keys.onPressed: e => { if (mood === "idle" && /^[0-9]$/.test(e.text) && !field.input.activeFocus) { field.input.forceActiveFocus(); field.text = e.text; e.accepted = true } }
	function go() {
		const m = Number(field.text.trim().replace(",", "."))
		if (m > 0 && m <= 1440) { Timers.start(m); field.text = "" } else field.wrong = true
	}

	PageHead { title: "Timer"; onBack: Ui.page = "" }

	Row {
		visible: root.mood === "idle"
		spacing: 8
		Repeater {
			id: presets
			model: [5, 10, 25]
			Tap {
				required property int modelData
				width: (root.width - 16) / 3
				height: 76
				round: Look.roundCard
				rest: Look.card
				Accessible.name: modelData + " minutes"
				onTapped: Timers.start(modelData)
				Column {
					anchors.centerIn: parent
					Label { anchors.horizontalCenter: parent.horizontalCenter; text: modelData; even: true; strong: true; font.pixelSize: Look.big }
					Label { anchors.horizontalCenter: parent.horizontalCenter; text: "minutes"; color: Look.text2; font.pixelSize: Look.small }
				}
			}
		}
	}
	Row {
		visible: root.mood === "idle"
		spacing: 8
		Field { id: field; width: root.width - 8 - start.width; hint: "Other minutes"; icon: "timer"; input.maximumLength: 5; onAccepted: root.go() }
		Button { id: start; height: field.height; text: "Start"; enabled: field.text.trim() !== ""; onTapped: root.go() }
	}

	// while it runs, and when it is over
	Column {
		visible: root.mood !== "idle"
		width: parent.width
		topPadding: 4
		bottomPadding: 4
		spacing: 4
		Label {
			width: parent.width
			horizontalAlignment: Text.AlignHCenter
			text: root.mood === "over" ? "Time is up" : root.clock
			even: true
			strong: root.mood === "over"
			color: Timers.paused ? Look.text2 : Look.text
			font.pixelSize: root.mood === "over" ? Look.big : Look.huge
			topPadding: root.mood === "over" ? 12 : 0
		}
		Label {
			width: parent.width
			horizontalAlignment: Text.AlignHCenter
			color: Look.text2
			bottomPadding: 12
			text: root.mood === "over" ? Timers.passed : Timers.paused ? "Paused" : "Until " + Timers.until()
		}
		Row {
			anchors.horizontalCenter: parent.horizontalCenter
			spacing: 8
			Button { id: done; visible: root.mood === "over"; text: "Done"; main: true; onTapped: Timers.heard() }
			Button { visible: root.mood === "over"; text: "5 more minutes"; onTapped: Timers.start(5) }
			Button { id: pause; visible: root.mood === "runs"; width: 116; icon: Timers.paused ? "play_arrow" : "pause"; text: Timers.paused ? "Go on" : "Pause"; main: Timers.paused; onTapped: Timers.flip() }
			Button { visible: root.mood === "runs"; text: "5 more"; icon: "add"; onTapped: Timers.add(5) }
			Button { visible: root.mood === "runs"; text: "Stop"; icon: "stop"; onTapped: Timers.stop() }
		}
	}
}
