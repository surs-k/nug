// How the desktop looks, one choice at a time, on the desktop itself: what you pick is
// there at once, and what you leave is what you keep. The choices are in core/Trying.qml.
//   1 2 3, left, right   pick        Enter, down   the next        up   the one before

import QtQuick
import qs.core
import qs.parts

FocusScope {
	id: root
	required property var island
	readonly property bool time: true
	readonly property bool firm: true      // you may want to look at something else meanwhile
	readonly property var it: Trying.now
	readonly property int at: it.at()
	readonly property bool last: Trying.step >= Trying.all.length - 1
	readonly property int cell: Math.min(Math.round(204 * Look.k), Math.floor((island.most - 32 - 16) / 3))
	readonly property bool pictures: it.options.some(o => o.paper)
	implicitWidth: 3 * cell + 16 + 32
	implicitHeight: island.restTall + 4 + 32 + 8 + cards.height + 12 + 36 + 14
	focus: true
	Component.onCompleted: if (!Papers.ready) Papers.refresh()

	function next(by) { if (by > 0 && last) Ui.close(); else Trying.go(by) }
	function pick(i) { if (i >= 0 && i < it.options.length) it.put(i) }
	Keys.onPressed: e => {
		const n = e.key - Qt.Key_1
		if (n >= 0 && n < it.options.length) pick(n)
		else if (e.key === Qt.Key_Left) pick(Math.max(0, at - 1))
		else if (e.key === Qt.Key_Right) pick(Math.min(it.options.length - 1, at + 1))
		else if (e.key === Qt.Key_Down || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) next(1)
		else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backspace) next(-1)
		else return
		e.accepted = true
	}

	Item {
		id: head
		x: 16; y: root.island.restTall + 4
		width: parent.width - 32
		height: 32
		Label { height: parent.height; width: parent.width - 120; text: root.it.name; strong: true; font.pixelSize: Look.big; elide: Text.ElideRight }
		// how far you are: a mark for each choice
		Row {
			anchors { right: parent.right; verticalCenter: parent.verticalCenter }
			spacing: 5
			Repeater {
				model: Trying.all.length
				Rectangle {
					required property int index
					readonly property bool here: index === Trying.step
					width: here ? 14 : 5; height: 5; radius: Look.round === 0 ? 0 : 2.5
					color: here ? Look.accent : Look.fade(Look.text, index < Trying.step ? 0.5 : 0.22)
					Behavior on width { NumberAnimation { duration: Look.ease; easing.type: Easing.OutCubic } }
				}
			}
		}
	}

	Row {
		id: cards
		x: 16
		anchors.top: head.bottom
		anchors.topMargin: 8
		spacing: 8
		height: (root.pictures ? Math.round((root.cell - 12) * 0.5) + 6 : 0) + Math.round(66 * Look.k)
		Repeater {
			model: root.it.options
			Tap {
				id: card
				required property var modelData
				required property int index
				readonly property bool mine: root.at === index
				width: root.cell
				height: cards.height
				round: Look.roundCard
				rest: mine ? Look.accentSoft : Look.card
				Accessible.name: modelData.name + (modelData.about ? ", " + modelData.about : "")
				Accessible.checked: mine
				onTapped: root.pick(index)
				Rectangle { anchors.fill: parent; radius: card.round; color: "transparent"; border { width: card.mine ? 2 : 0; color: Look.accent } }
				Paper { id: view; visible: !!card.modelData.paper; x: 6; y: 6; width: parent.width - 12; height: Math.round(width * 0.5); radius: Math.max(0, Look.roundCard - 4); paper: card.modelData.paper ?? null }
				Column {
					x: 14; width: parent.width - 28
					y: (view.visible ? view.y + view.height + 2 : 0) + Math.round(((view.visible ? parent.height - view.y - view.height - 2 : parent.height) - height) / 2)
					Label { width: parent.width; text: card.modelData.name; font.weight: Font.DemiBold; elide: Text.ElideRight }
					Label { width: parent.width; visible: text !== ""; text: card.modelData.about; color: Look.text2; font.pixelSize: Look.small; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; topPadding: 2 }
				}
			}
		}
	}

	Item {
		x: 16
		anchors.top: cards.bottom
		anchors.topMargin: 12
		width: parent.width - 32
		height: 36
		IconButton { id: before; width: 36; height: 36; icon: "arrow_back"; tip: "The one before"; tipKey: "Up"; enabled: Trying.step > 0; opacity: enabled ? 1 : 0.35; onTapped: root.next(-1) }
		Label { x: 48; height: parent.height; width: (look.visible ? look.x : on.x) - x - 12; text: root.it.more ?? ""; color: Look.text2; font.pixelSize: Look.small; elide: Text.ElideRight }
		Button { id: look; visible: !!root.it.show; anchors { right: on.left; rightMargin: 8 } text: root.it.show?.text ?? ""; icon: "visibility"; onTapped: Trying.show(root.it.show) }
		Button { id: on; anchors.right: parent.right; main: true; text: root.last ? "Done" : "Next"; onTapped: root.next(1) }
	}
}
