// A list in pages. One line is chosen: the wheel, the arrow keys and the pointer
// move it, and after the last line comes the next page. The dots are the pages.

import QtQuick
import qs.core

Item {
	id: root
	property var items: []                 // see FindRow
	property int rows: 7
	property int tall: 48
	property int lead: 32
	property bool more: false              // the chosen line has a button for its extra actions
	property int dots: 12                  // with more pages than this it says "3 of 15"
	property var hint: []                  // what another key does: ["Delete", "removes it"]
	property int index: 0
	readonly property int page: Math.floor(index / rows)
	readonly property int pages: Math.ceil(items.length / rows)
	readonly property var chosen: items[index] ?? null
	signal picked(var item)
	signal asked(var item)                 // right button, or the menu key

	implicitHeight: rows * tall + 32
	onItemsChanged: if (index >= items.length) index = Math.max(0, items.length - 1)

	function go(to) { index = Math.max(0, Math.min(items.length - 1, to)) }
	function move(n) { go(index + n) }
	function flip(n) { if (page + n >= 0 && page + n < pages) go(index + n * rows) }
	function first() { still = true; index = 0; still = false }        // for new words: at once, nothing slides
	property bool still: false

	// the new page comes in from its side
	property int was: 0
	onPageChanged: { if (!still && Look.pace > 0) { slide.from = page > was ? 32 : -32; slide.restart(); show.restart() } was = page }
	NumberAnimation { id: slide; target: sheet; property: "x"; to: 0; duration: 120 * Look.pace; easing.type: Easing.OutCubic }
	NumberAnimation { id: show; target: sheet; property: "opacity"; from: 0.2; to: 1; duration: 120 * Look.pace }

	Item {
		id: sheet
		width: parent.width
		height: root.rows * root.tall

		Rectangle {
			visible: root.chosen !== null
			y: (root.index - root.page * root.rows) * root.tall
			width: parent.width
			height: root.tall
			radius: Look.round
			color: Look.accentSoft
			border { width: 1; color: Look.accentText }
		}
		Repeater {
			model: root.rows
			FindRow {
				required property int index
				y: index * root.tall
				width: sheet.width
				height: root.tall
				find: root.items[root.page * root.rows + index] ?? null
				visible: find !== null
				lead: root.lead
				chosen: root.page * root.rows + index === root.index
				spare: chosen && root.more && find?.app ? 32 : 0
			}
		}
		MouseArea {
			id: area
			anchors.fill: parent
			hoverEnabled: true
			cursorShape: under(mouseY) ? Qt.PointingHandCursor : Qt.ArrowCursor
			acceptedButtons: Qt.LeftButton | Qt.RightButton
			property point last: Qt.point(-1, -1)
			property int turned: 0
			function at(y) { return root.page * root.rows + Math.max(0, Math.min(root.rows - 1, Math.floor(y / root.tall))) }
			function under(y) { return root.items[at(y)] ?? null }
			// only a pointer that really moves chooses, not a list that moves under it
			onEntered: last = mapToItem(null, mouseX, mouseY)
			onPositionChanged: e => { const p = mapToItem(null, e.x, e.y); if (Math.abs(p.x - last.x) + Math.abs(p.y - last.y) < 2) return; last = p; if (under(e.y)) root.index = at(e.y) }
			onClicked: e => { const i = under(e.y); if (!i) return; root.index = at(e.y); if (e.button === Qt.RightButton) root.asked(i); else root.picked(i) }
			onWheel: e => { turned += e.angleDelta.y || e.angleDelta.x; const n = Math.trunc(turned / 120); if (n) { turned -= n * 120; root.move(-n) } }
		}
		IconButton {
			visible: root.more && !!root.chosen?.app
			x: parent.width - width - 8
			y: (root.index - root.page * root.rows) * root.tall + (root.tall - height) / 2
			width: 32; height: 32
			icon: "more_horiz"
			color: Look.text2
			tip: "More"; tipKey: "Menu"
			activeFocusOnTab: false
			onTapped: root.asked(root.chosen)
		}
	}
	Row {
		anchors.horizontalCenter: parent.horizontalCenter
		y: root.rows * root.tall + 4
		visible: root.pages > 1
		Repeater {
			model: root.pages <= root.dots ? root.pages : 0
			Tap {
				required property int index
				readonly property bool here: index === root.page
				width: 28; height: 28
				round: 14
				activeFocusOnTab: false
				tip: "Page " + (index + 1)
				onTapped: root.go(index * root.rows)
				Rectangle { anchors.centerIn: parent; width: parent.parent.here ? 18 : 8; height: 8; radius: Look.round === 0 ? 0 : 4; color: parent.parent.here ? Look.accentText : Look.edge }
			}
		}
		IconButton { visible: root.pages > root.dots; width: 28; height: 28; icon: "chevron_left"; tip: "Page before"; tipKey: "Page Up"; activeFocusOnTab: false; onTapped: root.flip(-1) }
		Label { visible: root.pages > root.dots; width: 88; height: 28; horizontalAlignment: Text.AlignHCenter; text: root.page + 1 + " of " + root.pages; font.pixelSize: Look.small; color: Look.text2; even: true }
		IconButton { visible: root.pages > root.dots; width: 28; height: 28; icon: "chevron_right"; tip: "Next page"; tipKey: "Page Down"; activeFocusOnTab: false; onTapped: root.flip(1) }
	}
	Row {
		anchors { right: parent.right; rightMargin: 4 }
		y: root.rows * root.tall + 7
		spacing: 4
		Repeater { model: root.hint.slice(0, -1); Cap { required property string modelData; text: modelData } }
		Label { leftPadding: 4; height: 22; text: root.hint[root.hint.length - 1] ?? ""; font.pixelSize: Look.small; color: Look.text2 }
	}
}
