// Anything you can press. It shows a soft highlight under the pointer, a
// stronger one while pressed, and a ring when the keyboard is on it.
// Enter and Space press it. Everything clickable in the desktop is one of these.

import QtQuick
import qs.core

Item {
	id: root

	property real round: Look.round
	property bool on: false                // switched on or chosen: filled with the accent colour
	property color rest: "transparent"     // its background when nothing happens
	property int ringGap: 3                // the ring stands this far outside; less than 0 is inside, for lines in a list
	property int reach: 0                  // a small one can be hit this far outside itself
	property string tip: ""                // a few words, shown when you rest on it
	property string tipKey: ""             // the key that does the same, shown beside them
	readonly property bool hovered: area.containsMouse
	readonly property bool pressed: area.pressed
	readonly property bool ringed: activeFocus && Ui.keyboard
	default property alias content: holder.data

	signal tapped()
	signal menu()                          // right button, or two fingers
	signal middle()
	signal wheel(int steps)

	implicitWidth: Look.target
	implicitHeight: Look.target
	activeFocusOnTab: enabled

	// it gives a little under the finger: the same two pixels, whatever its size
	property real give: 2
	scale: pressed && enabled && Look.pace > 0 ? 1 - 2 * give / Math.max(24, width) : 1
	Behavior on scale { NumberAnimation { duration: root.pressed ? 70 : 240; easing.type: root.pressed ? Easing.OutQuad : Easing.OutBack; easing.overshoot: 2.2 } }
	Accessible.role: Accessible.Button
	Accessible.name: tip
	Accessible.onPressAction: tapped()
	Keys.onTabPressed: e => { Ui.keyboard = true; e.accepted = false }       // the ring shows from the first Tab on
	Keys.onBacktabPressed: e => { Ui.keyboard = true; e.accepted = false }
	Keys.onReturnPressed: tapped()
	Keys.onEnterPressed: tapped()
	Keys.onSpacePressed: tapped()
	Keys.onMenuPressed: menu()

	Rectangle {
		anchors.fill: parent
		radius: Math.min(root.round, height / 2)
		color: root.on ? Look.accent : root.rest
		Behavior on color { ColorAnimation { duration: Look.quick } }

		Rectangle {
			anchors.fill: parent
			radius: parent.radius
			color: root.on ? Look.accentInk : Look.text
			opacity: !root.enabled ? 0 : root.pressed ? 0.16 : root.hovered ? 0.085 : 0
			Behavior on opacity { NumberAnimation { duration: root.pressed ? 0 : Look.quick } }
		}
		Rectangle {
			anchors { fill: parent; margins: -root.ringGap }
			radius: parent.radius + Math.max(0, root.ringGap)
			visible: root.ringed
			color: "transparent"
			border { width: 2; color: Look.accentText }
		}
	}

	Item { id: holder; anchors.fill: parent; opacity: root.enabled ? 1 : 0.5 }

	MouseArea {
		id: area
		z: -1                              // under what is in it, so a button inside a line or a tile can be pressed by itself
		anchors { fill: parent; margins: -root.reach }
		hoverEnabled: true
		cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
		acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
		property int turned: 0
		onClicked: e => {
			Ui.keyboard = false
			Ui.dropTip(null)
			if (e.button === Qt.RightButton) root.menu()
			else if (e.button === Qt.MiddleButton) root.middle()
			else root.tapped()
		}
		onWheel: e => {
			turned += e.angleDelta.y
			const n = Math.trunc(turned / 120)
			if (n !== 0) { turned -= n * 120; root.wheel(n) }
			e.accepted = root.eatsWheel
		}
		onContainsMouseChanged: if (root.tip !== "") { if (containsMouse) Ui.askTip(root); else Ui.dropTip(root) }
	}
	property bool eatsWheel: false         // true where the wheel means something here; else a list scrolls on
	onActiveFocusChanged: if (tip !== "" && Ui.keyboard) { if (activeFocus) Ui.askTip(root); else Ui.dropTip(root) }
	Component.onDestruction: Ui.dropTip(root)
}
