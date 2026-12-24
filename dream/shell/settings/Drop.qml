// The list under a "Choose". Typing finds something in a long one; a click
// beside it, or Escape, leaves everything as it was.

import QtQuick
import QtQuick.Effects
import qs.core
import qs.parts

FocusScope {
	id: root
	required property Item from            // what it hangs from
	property var options: []
	property var value
	readonly property bool finds: options.length > 10
	readonly property string asked: Apps.clean(field.text.trim())
	readonly property var shown: asked === "" ? options : options.map(o => [Math.max(Apps.fit(o.text, asked), Apps.clean(o.text).includes(asked) ? 50 : 0), o]).filter(x => x[0] > 0).sort((a, b) => b[0] - a[0]).map(x => x[1])
	signal picked(var value)
	signal gone()

	Component.onCompleted: {
		const p = from.mapToItem(root, 0, 0), tall = card.want
		const words = Math.max(0, ...Array.from(widest.children).map(c => c.implicitWidth)), marks = options.some(o => o.icon || o.picture)
		const wide = Math.max(from.width, finds ? 240 : 0, Math.min(340, words + (marks ? 38 : 10) + 42 + 8))
		card.at = p.y
		card.width = Math.round(Math.min(wide, width - 16))
		card.x = Math.round(Math.max(8, Math.min(width - card.width - 8, p.x + from.width / 2 < width / 2 ? p.x : p.x + from.width - card.width)))
		const below = height - p.y - from.height - 12, above = p.y - 12
		card.down = tall <= below || below >= above
		card.most = card.down ? below : above
		list.currentIndex = Math.max(0, options.findIndex(o => o.value === value))
		list.positionViewAtIndex(list.currentIndex, ListView.Center)
		if (finds) field.forceActiveFocus(); else list.forceActiveFocus()
	}
	onWidthChanged: if (card.width > 0) gone()
	onAskedChanged: { list.currentIndex = 0; list.positionViewAtBeginning() }

	function pick(i) { const o = shown[i]; if (o) picked(o.value) }
	Keys.onPressed: e => {
		const n = list.count, c = list.currentIndex
		const move = to => { Ui.keyboard = true; list.currentIndex = Math.max(0, Math.min(n - 1, to)); list.positionViewAtIndex(list.currentIndex, ListView.Contain) }
		e.accepted = true
		if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) move(c >= n - 1 ? 0 : c + 1)
		else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) move(c <= 0 ? n - 1 : c - 1)
		else if (e.key === Qt.Key_PageDown) move(c + 7)
		else if (e.key === Qt.Key_PageUp) move(c - 7)
		else if (e.key === Qt.Key_Home && !finds) move(0)
		else if (e.key === Qt.Key_End && !finds) move(n - 1)
		else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || (e.key === Qt.Key_Space && !finds)) pick(c)
		else if (e.key === Qt.Key_Escape) gone()
		else if (e.text && !finds) { const i = shown.findIndex((o, at) => at > c && Apps.clean(o.text).startsWith(Apps.clean(e.text))), j = shown.findIndex(o => Apps.clean(o.text).startsWith(Apps.clean(e.text))); if (i >= 0 || j >= 0) move(i >= 0 ? i : j) }
		else e.accepted = false
	}

	MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onPressed: root.gone(); onWheel: e => e.accepted = true }
	Item { id: widest; visible: false; Repeater { model: root.options.length < 60 ? root.options : []; Label { required property var modelData; text: modelData.text } } }

	RectangularShadow { anchors.fill: card; radius: card.radius; blur: 24; offset.y: 6; color: Look.shadow }
	Rectangle {
		id: card
		property bool down: true
		property real at: 0
		property real most: 0
		readonly property real want: 8 + (root.finds ? 44 : 0) + 36 * Math.min(8, Math.max(1, root.shown.length)) + (root.shown.length > 8 ? 18 : 0)
		width: 0
		height: Math.min(want, most)
		y: Math.round(down ? at + root.from.height + 4 : at - 4 - height)
		radius: Look.roundCard
		color: Look.mix(Look.base, Look.text, Look.dark ? 0.07 : 0)
		border { width: 1; color: Look.line }
		clip: true
		MouseArea { anchors.fill: parent }

		Field { id: field; input.activeFocusOnTab: false; visible: root.finds; x: 6; y: 6; width: parent.width - 12; height: Look.target; icon: "search"; hint: "Type to find" }
		ListView {
			id: list
			anchors { fill: parent; margins: 4; topMargin: root.finds ? 48 : 4 }
			clip: true
			boundsBehavior: Flickable.StopAtBounds
			model: root.shown
			ScrollMark { view: list }
			delegate: Item {
				id: entry
				required property var modelData
				required property int index
				readonly property bool chosen: modelData.value === root.value
				width: list.width
				height: 36
				Rectangle { anchors.fill: parent; radius: Math.max(0, Look.roundCard - 4); color: Look.accentSoft; visible: list.currentIndex === entry.index }
				AppIcon { id: pic; visible: !!entry.modelData.picture; x: 8; anchors.verticalCenter: parent.verticalCenter; size: 20; icon: entry.modelData.picture ?? ""; name: entry.modelData.text }
				Icon { id: glyph; visible: !entry.modelData.picture && !!entry.modelData.icon; x: 8; anchors.verticalCenter: parent.verticalCenter; name: entry.modelData.icon ?? ""; color: Look.text2 }
				Label { anchors { left: parent.left; leftMargin: entry.modelData.picture || entry.modelData.icon ? 38 : 10; right: tick.left; rightMargin: 6; verticalCenter: parent.verticalCenter } text: entry.modelData.text }
				Icon { id: tick; visible: entry.chosen; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } name: "check"; size: 18; color: Look.accentText }
				MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPositionChanged: list.currentIndex = entry.index; onClicked: { Ui.keyboard = false; root.pick(entry.index) } }
			}
			Label { anchors.centerIn: parent; visible: list.count === 0; text: root.options.length ? "Nothing by that name" : "Nothing here"; color: Look.text2 }
		}
	}
}
