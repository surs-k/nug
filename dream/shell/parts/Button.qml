// A button with a word on it. At most one "main" button in a panel.

import QtQuick
import qs.core

Tap {
	id: root
	property string text
	property string icon: ""
	property bool main: false              // the one thing you most likely want
	property bool danger: false            // it throws something away

	readonly property int beside: 28 + (icon === "" ? 0 : 26)      // all that is not the word
	implicitWidth: Math.ceil(word.implicitWidth) + beside
	implicitHeight: Look.target
	on: main && !danger
	rest: danger && main ? Look.bad : Look.card
	Accessible.name: text
	readonly property color wordColor: main && danger ? Look.badInk : main ? Look.accentInk : danger ? Look.bad : Look.text

	Row {
		id: row
		anchors.centerIn: parent
		height: parent.height
		spacing: 8
		Icon { visible: root.icon !== ""; height: parent.height; size: 18; name: root.icon; color: root.wordColor }
		Label { id: word; width: Math.min(Math.ceil(implicitWidth), Math.max(0, root.width - root.beside)); height: parent.height; text: root.text; font.weight: Font.Medium; color: root.wordColor }
	}
}
