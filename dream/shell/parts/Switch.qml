// On or off, at once. The colour changes when it really is on.

import QtQuick
import qs.core

Item {
	id: root
	property bool on: false
	signal flipped(bool to)

	implicitWidth: 44
	implicitHeight: 26
	activeFocusOnTab: enabled
	opacity: enabled ? 1 : 0.5
	Accessible.role: Accessible.CheckBox
	Accessible.checked: on
	Keys.onTabPressed: e => { Ui.keyboard = true; e.accepted = false }       // the ring shows from the first Tab on
	Keys.onBacktabPressed: e => { Ui.keyboard = true; e.accepted = false }
	Keys.onReturnPressed: flipped(!on)
	Keys.onEnterPressed: flipped(!on)
	Keys.onSpacePressed: flipped(!on)

	Rectangle {
		anchors.fill: parent
		radius: Look.round === 0 ? 0 : height / 2
		color: root.on ? Look.accent : "transparent"
		border { width: root.on ? 0 : 1.5; color: Look.edge }
		Behavior on color { ColorAnimation { duration: Look.quick } }
		Rectangle {
			y: (parent.height - height) / 2
			x: root.on ? parent.width - width - 4 : 5
			width: root.on ? 18 : 15
			height: width
			radius: Look.round === 0 ? 0 : width / 2
			color: root.on ? Look.accentInk : Look.text2
			Behavior on x { NumberAnimation { duration: Look.quick; easing.type: Easing.OutCubic } }
			Behavior on width { NumberAnimation { duration: Look.quick } }
		}
		Rectangle {
			anchors { fill: parent; margins: -3 }
			radius: Look.round === 0 ? 0 : height / 2
			visible: root.activeFocus && Ui.keyboard
			color: "transparent"
			border { width: 2; color: Look.accentText }
		}
	}
	MouseArea { anchors { fill: parent; margins: -4 } cursorShape: Qt.PointingHandCursor; onClicked: { Ui.keyboard = false; root.flipped(!root.on) } }
}
