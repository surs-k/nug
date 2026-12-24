// A place to type one line.

import QtQuick
import qs.core

FocusScope {
	id: root
	property alias text: input.text
	property string hint: ""
	property bool hidden: false            // dots instead of letters
	property string icon: ""
	property bool wrong: false             // a red outline until you type again
	property alias input: input
	signal accepted()

	implicitWidth: 240
	implicitHeight: 40
	activeFocusOnTab: false

	Rectangle {
		anchors.fill: parent
		radius: Look.round
		color: Look.card
		border { width: input.activeFocus || root.wrong ? 2 : 1; color: root.wrong ? Look.bad : input.activeFocus ? Look.accentText : Look.edge }
	}
	Icon { id: glyph; visible: root.icon !== ""; x: 12; anchors.verticalCenter: parent.verticalCenter; name: root.icon; size: 18; color: Look.text2 }
	TextInput {
		id: input
		anchors { left: parent.left; leftMargin: root.icon !== "" ? 40 : 12; right: parent.right; rightMargin: root.hidden ? 44 : 12; verticalCenter: parent.verticalCenter }
		focus: true
		activeFocusOnTab: true
		clip: true
		color: Look.text
		selectionColor: Look.accent
		selectedTextColor: Look.accentInk
		echoMode: root.hidden && !eye.on ? TextInput.Password : TextInput.Normal
		passwordCharacter: "•"
		inputMethodHints: root.hidden ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText : Qt.ImhNone
		font { family: Look.font; pixelSize: Look.normal }
		Keys.onTabPressed: e => { Ui.keyboard = true; e.accepted = false }       // the ring shows from the first Tab on
		Keys.onBacktabPressed: e => { Ui.keyboard = true; e.accepted = false }
		onAccepted: root.accepted()
		onTextEdited: root.wrong = false
		Label { visible: input.text === ""; anchors.verticalCenter: parent.verticalCenter; width: parent.width; text: root.hint; color: Look.text3 }
	}
	IconButton {
		id: eye
		visible: root.hidden
		anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
		width: 32; height: 32; size: 18
		icon: on ? "visibility_off" : "visibility"
		tip: on ? "Hide" : "Show"
		color: Look.text2
		rest: "transparent"
		onTapped: on = !on
	}
}
