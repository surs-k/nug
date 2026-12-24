// The one strong colour: the look's own, eight that suit it, or any you type.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	// lighter for a dark look and deeper for a light one; the one closest to the look's own is left out
	readonly property var nine: [["Blue", "#96bbfe", "#4367ab"], ["Sky", "#6fc7f2", "#1e7296"], ["Teal", "#49d1d8", "#07787d"], ["Green", "#7fd096", "#287b46"], ["Olive", "#b8c36a", "#677008"],
		["Amber", "#e3b160", "#8a6004"], ["Coral", "#faa084", "#9f4e35"], ["Rose", "#f89bb5", "#9d4964"], ["Violet", "#cca8f6", "#78569e"]]
	readonly property var some: {
		const own = Qt.color(Look.l.accent), all = nine.map(s => ({ name: s[0], colour: s[Look.dark ? 1 : 2] }))
		const far = s => { const c = Qt.color(s.colour); return Math.hypot(c.r - own.r, c.g - own.g, c.b - own.b) }
		const near = all.reduce((a, b) => far(b) < far(a) ? b : a)
		return all.filter(s => s !== near)
	}
	readonly property string now: Settings.look.accent
	readonly property bool typed: now !== "" && !some.some(s => s.colour === now)
	implicitHeight: 12 + head.height + 4 + row.height + (why.visible ? why.height + 4 : 0) + 14

	Head { id: head; x: 16; y: 8; width: parent.width - 32; text: "Accent colour"; changed: root.now !== ""; was: "the look's own"; onReset: Settings.reset("look.accent") }
	Label { id: why; visible: field.wrong; x: 16; y: row.y + row.height + 4; width: parent.width - 32; text: "A colour is six numbers and letters from a to f, such as #8fb4ff"; font.pixelSize: Look.small; color: Look.bad; wrapMode: Text.WordWrap }
	Flow {
		id: row
		x: 11; y: head.y + head.height + 4
		width: parent.width - 22
		spacing: 0
		Repeater {
			model: [{ name: "The look's own", colour: "" }].concat(root.some)
			Tap {
				id: spot
				required property var modelData
				readonly property color colour: modelData.colour || Look.l.accent
				readonly property bool chosen: root.now === modelData.colour
				width: 40; height: 40
				round: Look.round === 0 ? 0 : 20
				tip: modelData.name
				Accessible.name: modelData.name + (chosen ? ", in use" : "")
				onTapped: Settings.set("look.accent", modelData.colour)
				Rectangle {
					anchors.centerIn: parent
					width: 28; height: 28
					radius: Look.round === 0 ? 0 : 14
					color: spot.colour
					Icon { anchors.centerIn: parent; visible: spot.chosen || spot.modelData.colour === ""; name: spot.chosen ? "check" : "palette"; size: 18; color: Look.ink(spot.colour) }
				}
				Rectangle {
					anchors { fill: parent; margins: 2 }
					visible: spot.chosen
					radius: Look.round === 0 ? 0 : 18
					color: "transparent"
					border { width: 2; color: Look.accentText }
				}
			}
		}
		Item {
			width: 146; height: 40
			Rectangle { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; radius: Look.round === 0 ? 0 : 10; color: Look.accent; visible: root.typed }
			Field {
				id: field
				x: root.typed ? 40 : 12
				width: parent.width - x; height: Look.target
				anchors.verticalCenter: parent.verticalCenter
				hint: "#8fb4ff"
				input { maximumLength: 7; font.family: Look.mono; onEditingFinished: field.take() }
				function take() {
					const m = /^#?([0-9a-f]{6})$/i.exec(text.trim())
					if (m) { text = "#" + m[1].toLowerCase(); if (text !== shown.toLowerCase()) Settings.set("look.accent", text) } else wrong = text.trim() !== ""
				}
				Keys.onEscapePressed: e => { if (text === shown) e.accepted = false; else { text = shown; wrong = false } }
				readonly property string shown: root.now || Look.l.accent
				onShownChanged: if (!input.activeFocus) text = shown
				Component.onCompleted: text = shown
				Accessible.name: "Any colour, such as #8fb4ff"
			}
		}
	}
}
