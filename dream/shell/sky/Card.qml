// What a figure opens: a small card beside it. Type, or take one from the list.

import QtQuick
import QtQuick.Effects
import qs.core
import qs.parts

FocusScope {
	id: root
	property string which: ""              // the figure, or "draft"
	property var box: null                 // where it stands
	readonly property var who: Sky.all.find(f => f.id === which) ?? null
	signal given(var does)
	signal ended()
	focus: true
	Component.onCompleted: { was = box; field.forceActiveFocus() }
	property var was: null                 // the card stays where it opened
	readonly property bool more: !!who && (who.own || who.changed)

	Rectangle {
		id: card
		readonly property var b: root.was ?? { x: root.width / 2, y: root.height / 2, w: 0, h: 0 }
		readonly property bool toRight: b.x + b.w + 36 + width < root.width - 12
		readonly property bool toLeft: b.x - 36 - width > 12
		width: 316
		height: Look.pad * 2 + 40 + 8 + list.implicitHeight + (root.more ? 40 : 0)
		x: Math.round(toRight ? b.x + b.w + 36 : toLeft ? b.x - 36 - width : Math.max(12, Math.min(root.width - width - 12, b.x + b.w / 2 - width / 2)))
		y: Math.round(toRight || toLeft ? Math.max(12, Math.min(root.height - height - 12, b.y + b.h / 2 - height / 2)) : b.y > root.height / 2 ? b.y - height - 28 : Math.min(root.height - height - 12, b.y + b.h + 52))
		radius: Look.roundPanel
		color: Look.mix(Look.base, Look.text, 0.05)
		border { width: 1; color: Look.line }
		transformOrigin: toRight ? Item.Left : toLeft ? Item.Right : Item.Center
		scale: come.value
		opacity: Math.min(1, (come.value - 0.94) * 25)
		Glide { id: come; goal: 1; time: 0.28; bounce: 0.16; near: 0.001; Component.onCompleted: { value = Look.pace > 0 ? 0.94 : 1; if (value < 1) anim.running = true } }
		RectangularShadow { z: -1; anchors.fill: parent; radius: parent.radius; blur: 28; offset.y: 6; color: Look.shadow }
		MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }

		Field {
			id: field
			x: Look.pad; y: Look.pad
			width: parent.width - 2 * Look.pad
			icon: "search"
			hint: "What should it open?"
			focus: true
			onTextChanged: list.first()
			input.Keys.onPressed: e => {
				if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) list.move(1)
				else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) list.move(-1)
				else if (e.key === Qt.Key_PageDown) list.flip(1)
				else if (e.key === Qt.Key_PageUp) list.flip(-1)
				else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (list.chosen) root.given(list.chosen.does) }
				else if (e.key === Qt.Key_Escape) root.ended()
				else return
				e.accepted = true
			}
		}
		Pages {
			id: list
			x: Look.pad; y: field.y + field.height + 8
			width: parent.width - 2 * Look.pad
			height: implicitHeight
			rows: 6
			tall: 44
			dots: 6
			items: Sky.choices(field.text, root.who?.does ?? "")
			onPicked: i => root.given(i.does)
		}
		Label { visible: list.items.length === 0; anchors.horizontalCenter: parent.horizontalCenter; y: list.y + 16; text: "Nothing by that name"; color: Look.text2 }
		Button {
			visible: root.more
			anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Look.pad }
			height: 32
			rest: "transparent"
			icon: root.who?.own ? "delete" : "undo"
			text: root.who?.own ? "Remove this figure" : "Back to " + Sky.word(root.who?.shape.do ?? "")
			onTapped: { if (root.who.own) { const id = root.which; root.ended(); Sky.remove(id) } else root.given(undefined) }
		}
	}
	Tip { within: root }
}
