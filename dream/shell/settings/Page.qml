// One page: its title, and its rows in groups, in a column that is never wider
// than is good to read.

import QtQuick
import qs.core
import qs.parts

Flickable {
	id: root
	required property var page
	readonly property real side: width < 560 ? 16 : 24
	contentWidth: width
	contentHeight: col.y + col.implicitHeight + 32
	boundsBehavior: Flickable.StopAtBounds
	clip: true

	function enter() { const first = col.nextItemInFocusChain(true); if (first) first.forceActiveFocus(Qt.TabFocusReason) }

	Column {
		id: col
		x: Math.round((parent.width - width) / 2)
		y: 20
		width: Math.min(600, root.width - 2 * root.side)
		spacing: 24

		Label { width: parent.width; height: 28; text: root.page.name; strong: true; font.pixelSize: Look.title }

		Repeater {
			model: root.page.groups
			Column {
				id: group
				required property var modelData
				readonly property bool bare: modelData.bare ?? false
				visible: modelData.when?.() ?? true
				width: col.width
				spacing: 8
				Label { visible: text !== ""; width: parent.width; text: group.modelData.name ?? ""; font.weight: Font.Medium; color: Look.text2 }
				Rectangle {
					width: parent.width
					height: rows.implicitHeight
					radius: Look.roundCard
					color: group.bare ? "transparent" : Look.card
					Column {
						id: rows
						width: parent.width
						Repeater {
							model: group.modelData.rows
							Line { id: line; required property var modelData; row: modelData; width: rows.width; bare: group.bare; onReached: item => root.reveal(item) }
						}
					}
				}
				Label { visible: text !== ""; width: parent.width; text: group.modelData.foot ?? ""; wrapMode: Text.WordWrap; font.pixelSize: Look.small; color: Look.text2; lineHeight: 1.2 }
			}
		}
	}
	ScrollMark { view: root; anchors.rightMargin: 4 }

	// brings something into sight, with a little air around it
	function reveal(item, middle) {
		const y = item.mapToItem(contentItem, 0, 0).y, end = Math.max(0, contentHeight - height)
		if (middle) contentY = Math.max(0, Math.min(end, y - (height - item.height) / 2))
		else if (y < contentY + 24) contentY = Math.max(0, y - 24)
		else if (y + item.height > contentY + height - 24) contentY = Math.min(end, y + Math.min(item.height, height - 48) - height + 24)
	}
	readonly property Item on: Window.activeFocusItem
	onOnChanged: {
		if (!on || !Ui.keyboard) return
		let p = on; while (p && p !== col) p = p.parent
		if (p) reveal(on)
	}
}
