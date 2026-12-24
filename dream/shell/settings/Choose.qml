// Shows what is chosen; a press opens the list to choose from.
//   options: [{ value, text, about, icon | picture }]

import QtQuick
import qs.core
import qs.parts

Tap {
	id: root
	property var options: []
	property var value
	property string none: "Nothing chosen"
	property string words: ""              // shown instead of what is chosen
	property string icon: ""
	property real most: 280
	property bool open: false
	readonly property var now: options.find(o => o.value === value) ?? null
	readonly property string shown: words || (now ? now.text : value ? stranger(String(value)) : none)
	readonly property string picture: now?.picture ?? ""
	readonly property string glyph: picture ? "" : icon || (now?.icon ?? "")
	readonly property bool marked: picture !== "" || glyph !== ""
	signal picked(var value)

	// something that is not in the list: its short name, never the whole command
	function stranger(v) { const w = v.split(/\s+/), p = w[0] === "flatpak" && w[1] === "run" ? (w[2] ?? "").split(".").pop() : w[0].split("/").pop(); return p.replace(/([a-z])([A-Z])/g, "$1 $2") + ", not found" }

	implicitWidth: Math.min(most, 12 + (marked ? 26 : 0) + name.implicitWidth + 8 + 18 + 10)
	implicitHeight: Look.target
	rest: Look.card
	Accessible.name: shown
	onTapped: open = true
	Keys.onDownPressed: e => { Ui.keyboard = true; e.accepted = false }

	Item {
		visible: root.marked
		x: 12; width: 18; height: parent.height
		AppIcon { visible: root.picture !== ""; anchors.centerIn: parent; size: 18; icon: root.picture; name: root.shown }
		Icon { visible: root.glyph !== ""; anchors.centerIn: parent; size: 18; name: root.glyph; color: Look.text2 }
	}
	Label { id: name; anchors { left: parent.left; leftMargin: root.marked ? 38 : 12; right: arrow.left; rightMargin: 6; verticalCenter: parent.verticalCenter } text: root.shown }
	Icon { id: arrow; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } name: "expand_more"; size: 18; color: Look.text2 }

	Loader {
		active: root.open
		parent: root.Window.contentItem
		anchors.fill: parent
		z: 900
		sourceComponent: Drop {
			from: root
			options: root.options
			value: root.value
			onPicked: v => { root.open = false; root.forceActiveFocus(); root.picked(v) }
			onGone: { root.open = false; root.forceActiveFocus() }
		}
	}
}
