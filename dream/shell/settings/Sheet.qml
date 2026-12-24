// A card in the middle of the window for one thing at a time. A click beside
// it, or Escape, leaves everything as it was.

import QtQuick
import QtQuick.Effects
import qs.core
import qs.parts

FocusScope {
	id: root
	property string title
	property string about: ""
	property real wide: 440
	property real tall: body.y + body.implicitHeight
	default property alias content: body.data
	property alias room: body.height       // for something that fills the card
	signal gone()

	Component.onCompleted: { forceActiveFocus(); card.opacity = 1 }
	Keys.onEscapePressed: gone()

	// the keyboard stays on the card: past its end it comes in again at the other one
	readonly property Item on: Window.activeFocusItem
	property Item last: null
	function holds(item) { let p = item; while (p && p !== root) p = p.parent; return !!p }
	function ends() {
		const first = root.nextItemInFocusChain(true)
		let end = first
		for (let i = 0, to = first; i < 200 && to && holds(to); i++) { end = to; to = to.nextItemInFocusChain(true); if (to === first) break }
		return [first, end]
	}
	function comeBack() {
		if (!on || holds(on)) { last = on; return }
		if (!last) return
		const [first, end] = ends();
		(last === end ? first : end)?.forceActiveFocus(Qt.TabFocusReason)
	}
	onOnChanged: Qt.callLater(comeBack)
	Keys.onPressed: e => {
		const way = { [Qt.Key_Down]: 1, [Qt.Key_Right]: 1, [Qt.Key_Tab]: 1, [Qt.Key_Up]: -1, [Qt.Key_Left]: -1, [Qt.Key_Backtab]: -1 }[e.key]
		if (!way) return
		Ui.keyboard = true
		e.accepted = true
		const to = (on ?? root).nextItemInFocusChain(way > 0), [first, end] = ends();
		(to && holds(to) ? to : way > 0 ? first : end)?.forceActiveFocus(way > 0 ? Qt.TabFocusReason : Qt.BacktabFocusReason)
	}

	Rectangle { anchors.fill: parent; color: Look.veil; opacity: card.opacity }
	MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onPressed: root.gone(); onWheel: e => e.accepted = true }
	RectangularShadow { anchors.fill: card; radius: card.radius; blur: 28; offset.y: 6; color: Look.shadow; opacity: card.opacity }
	Rectangle {
		id: card
		anchors.centerIn: parent
		width: Math.round(Math.min(root.wide, parent.width - 32) / 2) * 2
		height: Math.round(Math.min(root.tall, parent.height - 32) / 2) * 2
		radius: Look.roundPanel
		color: Look.mix(Look.base, Look.text, Look.dark ? 0.05 : 0)
		border { width: 1; color: Look.line }
		opacity: 0
		Behavior on opacity { NumberAnimation { duration: Look.quick } }
		MouseArea { anchors.fill: parent }
		Label { id: head; x: 20; y: 14; width: parent.width - 76; height: 32; text: root.title; strong: true; font.pixelSize: Look.big }
		Label { id: words; visible: root.about !== ""; x: 20; y: 48; width: parent.width - 40; text: root.about; color: Look.text2; wrapMode: Text.WordWrap }
		Item { id: body; x: 20; y: words.visible ? 48 + words.implicitHeight + 8 : 56; width: parent.width - 40; implicitHeight: childrenRect.height }
		IconButton { anchors { right: parent.right; rightMargin: 12; top: parent.top; topMargin: 12 } icon: "close"; color: Look.text2; tip: "Close"; tipKey: "Esc"; onTapped: root.gone() }
	}
	Tip { within: root }
}
