// The time. It stays in the same place while the island grows around it;
// the day and the date stand beside it when there is room.

import QtQuick
import Quickshell
import qs.core
import qs.parts

Item {
	id: root
	property bool full: false
	property bool alone: false             // nothing behind it: a soft rim keeps it readable on any picture
	layer.enabled: alone
	layer.effect: Rim {}
	width: alone ? now.width + 40 : 1

	SystemClock { id: clock; precision: Settings.clock.seconds ? SystemClock.Seconds : SystemClock.Minutes }

	Label {
		id: now
		anchors.horizontalCenter: parent.horizontalCenter
		height: parent.height
		strong: true
		even: true
		font.letterSpacing: 0.2
		text: Settings.time(clock.date)
	}
	Label {
		anchors { right: now.left; rightMargin: 14 }
		height: parent.height
		opacity: root.full ? 1 : 0
		color: Look.text2
		text: Qt.formatDate(clock.date, "dddd")
		Behavior on opacity { NumberAnimation { duration: Look.ease } }
	}
	Label {
		anchors { left: now.right; leftMargin: 14 }
		height: parent.height
		opacity: root.full ? 1 : 0
		color: Look.text2
		text: Qt.formatDate(clock.date, "d MMMM")
		Behavior on opacity { NumberAnimation { duration: Look.ease } }
	}
}
