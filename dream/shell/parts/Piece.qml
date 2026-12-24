// A piece for the strips beside the island: an icon, a word if it helps, and
// what a click does.  Piece { icon: "favorite"; text: "Hi"; onTapped: … }

import QtQuick
import Quickshell
import qs.core

Tap {
	id: root
	property string icon: ""
	property string text: ""
	property bool fill: false
	property color color: Look.text
	property bool there: true              // something to show just now
	property bool dot: false               // a small mark: something is new
	readonly property var screen: QsWindow.window?.screen ?? null
	function home(page) { Ui.show("Home", page ?? "", screen) }

	implicitWidth: text === "" ? implicitHeight + 2 : Math.ceil(words.implicitWidth) + (icon ? 38 : 16)
	implicitHeight: 24
	round: 999
	give: 1
	activeFocusOnTab: false
	Accessible.name: tip || text
	Icon { visible: root.icon !== ""; x: root.text === "" ? (root.width - width) / 2 : 8; height: parent.height; name: root.icon; size: 17; fill: root.fill; color: root.color }
	Label { id: words; visible: root.text !== ""; x: root.icon ? 30 : 8; height: parent.height; text: root.text; even: true; font.pixelSize: Look.small; color: root.color }
	Rectangle { visible: root.dot; x: root.width / 2 + 4; y: 3; width: 6; height: 6; radius: Look.round === 0 ? 0 : 3; color: Look.accentText }
}
