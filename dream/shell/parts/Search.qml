// A magnifier that turns into a place to type: rest on it, click it, or just start
// typing. Left empty, it folds up again. The view it belongs to hands it the keys
// it does not use itself:
//   Keys.onPressed: e => { if (…) … else if (search.take(e)) … }

import QtQuick
import qs.core

FocusScope {
	id: root
	property alias text: input.text
	property string hint: "Search"
	property real wide: 220
	property Item home: null               // gets the keyboard back when it folds up
	readonly property bool open: held || stay || text !== "" || input.activeFocus
	property bool held: false              // the pointer rests on it
	property bool stay: false              // something beside it is in use: it does not fold up
	property var first: null               // e => true: the view takes this key before the field does, such as an arrow
	signal accepted()

	width: Math.round(size.value)
	height: 32
	Accessible.name: hint
	Accessible.role: Accessible.EditableText

	// a letter typed anywhere in the view: true when it was one
	function take(e) {
		if (e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return false
		if (e.key === Qt.Key_Backspace && text !== "") { text = text.slice(0, -1); input.forceActiveFocus(); e.accepted = true; return true }
		if (e.text.length === 0 || e.text.charCodeAt(0) < 33) return false
		text += e.text
		input.forceActiveFocus()
		e.accepted = true
		return true
	}
	// Escape: true when there was something to put away
	function fold() {
		if (!open) return false
		text = ""; held = false
		home?.forceActiveFocus()
		return true
	}

	Glide { id: size; goal: root.open ? root.wide : root.height; time: 0.3; bounce: 0.14 }

	Rectangle {
		anchors.fill: parent
		radius: Look.round === 0 ? 0 : height / 2
		color: root.open ? Look.card : area.containsMouse ? Look.hover : "transparent"
		border { width: root.open ? 1 : 0; color: Look.edge }
		Behavior on color { ColorAnimation { duration: Look.quick } }
	}
	Icon { x: (root.height - width) / 2; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 18; color: root.open ? Look.text2 : Look.text }
	MouseArea {
		id: area
		anchors.fill: parent
		hoverEnabled: true
		cursorShape: root.open ? Qt.IBeamCursor : Qt.PointingHandCursor
		onContainsMouseChanged: if (containsMouse) { away.stop(); rest.restart() } else { rest.stop(); away.restart() }
		onClicked: { root.held = true; input.forceActiveFocus() }
	}
	Timer { id: rest; interval: 90; onTriggered: { root.held = true; input.forceActiveFocus() } }
	Timer { id: away; interval: 450; onTriggered: { root.held = false; if (root.text === "" && !root.stay && input.activeFocus) root.home?.forceActiveFocus() } }

	TextInput {
		id: input
		anchors { left: parent.left; leftMargin: 32; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
		focus: true
		clip: true
		visible: root.open
		opacity: root.open ? 1 : 0
		Behavior on opacity { NumberAnimation { duration: Look.quick } }
		color: Look.text
		selectionColor: Look.accent
		selectedTextColor: Look.accentInk
		font { family: Look.font; pixelSize: Look.normal }
		onAccepted: root.accepted()
		Keys.onPressed: e => { if (root.first?.(e)) e.accepted = true }
		Label { visible: input.text === ""; anchors.verticalCenter: parent.verticalCenter; width: parent.width; text: root.hint; color: Look.text3 }
	}
}
