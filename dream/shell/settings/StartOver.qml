// Everything as it came. Asks once more, and keeps a copy of what you had.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	property bool asks: false
	property bool done: false
	readonly property bool any: Object.keys(Settings.mine).length > 0
	implicitHeight: 16 + head.height + (asks ? 12 + ways.height : 0) + 8

	Head {
		id: head
		x: 16; y: 12
		width: parent.width - 32
		text: root.asks ? "Put everything back as it came?" : "Put everything back as it came"
		about: root.asks ? "Your settings and keys start again. A copy of them stays in your folder, your own looks, tiles and views stay too."
			: root.done && Files.kept ? "Done. What you had is in “" + Files.kept + "”." : root.any ? "" : "Nothing is changed"
		Button { id: first; visible: !root.asks; text: "Put back…"; enabled: root.any; onTapped: { root.asks = true; root.done = false; no.forceActiveFocus() } }
	}
	Row {
		id: ways
		visible: root.asks
		anchors { right: parent.right; rightMargin: 16; top: head.bottom; topMargin: 12 }
		spacing: 8
		Button { id: no; text: "Leave it"; onTapped: { root.asks = false; first.forceActiveFocus() } }
		Button { text: "Put everything back"; danger: true; onTapped: { root.asks = false; root.done = true; Files.fresh() } }
	}
	Keys.onEscapePressed: e => { if (asks) { asks = false; first.forceActiveFocus() } else e.accepted = false }
}
