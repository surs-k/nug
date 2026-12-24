// Emoji or symbols, ten in a row. Those you use most stand first. The row of signs
// at the bottom jumps to a kind; the name of the chosen one stands above it.

import QtQuick
import qs.core

Item {
	id: root
	property string kind: "emoji"
	property string text: ""
	property int rows: 6
	property int at: 0
	readonly property var groups: Glyphs.book(kind).groups
	readonly property var often: Glyphs.often(kind, 20)
	readonly property var signs: text.trim() !== "" ? Glyphs.find(kind, text) : often.concat(Glyphs.book(kind).signs)
	readonly property var chosen: signs[at] ?? null
	readonly property int tall: 48
	// which kind the chosen one is of; -1 are the ones you use most
	readonly property int group: { if (text.trim() !== "") return -2; const i = at - often.length; let g = -1; groups.forEach((x, n) => { if (i >= x.from) g = n }); return g }
	signal picked(string sign)

	implicitHeight: rows * tall + 36 + 40
	onTextChanged: { at = 0; grid.contentY = 0 }

	function go(to) { at = Math.max(0, Math.min(signs.length - 1, to)); grid.positionViewAtIndex(at, GridView.Contain) }
	function move(n) { if (Math.abs(n) === 10 && (at + n < 0 || Math.floor((at + n) / 10) > Math.floor((signs.length - 1) / 10))) return; go(at + n) }
	function flip(n) { go(at + n * rows * 10) }
	function jump(g) { const to = g < 0 ? 0 : often.length + groups[g].from; at = to; grid.positionViewAtIndex(to, GridView.Beginning) }

	GridView {
		id: grid
		width: parent.width
		height: root.rows * root.tall
		cellWidth: width / 10
		cellHeight: root.tall
		clip: true
		interactive: false
		reuseItems: true
		cacheBuffer: root.tall * 2
		model: root.signs.length
		delegate: Item {
			id: cell
			required property int index
			width: grid.cellWidth
			height: root.tall
			Rectangle {
				anchors { fill: parent; margins: 2 }
				visible: cell.index === root.at
				radius: Look.round
				color: Look.accentSoft
				border { width: 1; color: Look.accentText }
			}
			Text {
				anchors.centerIn: parent
				text: root.signs[cell.index]?.[0] ?? ""
				textFormat: Text.PlainText
				color: Look.text
				font { family: root.kind === "emoji" ? "Noto Color Emoji" : Look.font; pixelSize: root.kind === "emoji" ? 26 : 22 }
			}
		}
		MouseArea {
			parent: grid
			anchors.fill: parent
			hoverEnabled: true
			cursorShape: under(mouseX, mouseY) >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
			property point last: Qt.point(-1, -1)
			property int turned: 0
			function under(x, y) { const i = grid.indexAt(x, y + grid.contentY); return i < root.signs.length ? i : -1 }
			onEntered: last = mapToItem(null, mouseX, mouseY)
			onPositionChanged: e => { const p = mapToItem(null, e.x, e.y); if (Math.abs(p.x - last.x) + Math.abs(p.y - last.y) < 2) return; last = p; const i = under(e.x, e.y); if (i >= 0) root.at = i }
			onClicked: e => { const i = under(e.x, e.y); if (i >= 0) { root.at = i; root.picked(root.signs[i][0]) } }
			onWheel: e => { turned += e.angleDelta.y; const n = Math.trunc(turned / 120); if (n) { turned -= n * 120; root.move(-n * 10) } }
		}
	}
	ScrollMark { view: grid }
	Label {
		visible: root.signs.length === 0
		anchors.horizontalCenter: parent.horizontalCenter
		y: root.tall * 2
		text: "Nothing by that name"
		color: Look.text2
	}
	Label {
		y: grid.height + 4
		width: parent.width
		height: 32
		horizontalAlignment: Text.AlignHCenter
		text: root.chosen?.[1] ?? ""
	}
	Row {
		id: bar
		anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
		spacing: 4
		IconButton { visible: root.often.length > 0; icon: "history"; tip: "The ones you use"; on: root.group === -1; activeFocusOnTab: false; onTapped: root.jump(-1) }
		Repeater {
			model: root.groups
			IconButton {
				required property var modelData
				required property int index
				icon: modelData.icon
				tip: modelData.name
				on: root.group === index
				activeFocusOnTab: false
				onTapped: root.jump(index)
			}
		}
	}
}
