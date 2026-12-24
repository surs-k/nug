// A small card with what can be done with a thing, lying on the thing itself. It is gone
// as soon as you turn away.
//   Choices { id: card; home: view }      card.show([{ icon, text, does }, …])
// Instead of "does" a line may have
//   more: () => [ … ]          a next step, with its own lines
//   ask: { text, does: t => } a place to type
//   sure: "Take it away"       asks once more, with these words

import QtQuick
import qs.core

FocusScope {
	id: root
	property Item home: null               // gets the keyboard back
	property real wide: 240
	property real most: 200
	property var steps: []                 // the lines of each step, the last one is shown
	readonly property var now: steps[steps.length - 1] ?? shown
	property var shown: ({ lines: [] })    // stays while it fades away
	readonly property bool open: steps.length > 0
	readonly property var lines: now.lines ?? []
	readonly property bool types: now.ask !== undefined

	function show(lines) { step({ lines: lines }, true) }
	function step(next, first) {
		shown = next
		steps = first ? [next] : steps.concat([next])
		if (next.ask) { field.text = next.ask.text ?? ""; field.wrong = false; field.forceActiveFocus(); field.input.selectAll() }
		else { list.currentIndex = 0; list.forceActiveFocus() }
	}
	function close() { if (!open) return; steps = []; home?.forceActiveFocus() }
	function back() {
		if (!open) return false
		if (steps.length === 1) { close(); return true }
		steps = steps.slice(0, -1); shown = now
		list.currentIndex = 0; list.forceActiveFocus()
		return true
	}
	function take(line) {
		if (!line) return
		if (line.more) step({ lines: line.more(), head: line.text })
		else if (line.ask) step({ ask: line.ask, head: line.text })
		else if (line.sure) step({ lines: [{ icon: line.icon, text: line.sure, danger: true, does: line.does }, { icon: "arrow_back", text: "Leave it", does: () => {} }] })
		else { close(); line.does() }
	}
	function said() { const t = field.text.trim(), does = now.ask?.does; if (t === "") { field.wrong = true; return } close(); does(t) }

	width: wide
	height: Math.round(tall.value)
	readonly property real wanted: 12 + (types ? 40 : Math.min(most - 12, list.contentHeight))
	Glide { id: tall; goal: root.wanted; time: 0.22; bounce: 0.05 }
	visible: opacity > 0
	enabled: open
	opacity: open ? 1 : 0
	scale: 0.96 + 0.04 * opacity
	Behavior on opacity { NumberAnimation { duration: Look.quick } }
	onOpenChanged: if (open) tall.jump()
	Keys.onPressed: e => {
		if (e.key === Qt.Key_Left && !types) back()
		else if (types && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Up, Qt.Key_Down, Qt.Key_Left, Qt.Key_Home, Qt.Key_End].includes(e.key)) {}      // a line to type in lets these through
		else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab || e.key === Qt.Key_Right || e.key === Qt.Key_Menu) {}
		else return
		e.accepted = true
	}

	Rectangle {
		anchors.fill: parent
		radius: Look.roundCard
		color: Look.mix(Look.base, Look.text, 0.05)
		border { width: 1; color: Look.line }
		clip: true
		MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onWheel: e => e.accepted = true }
		ListView {
			id: list
			anchors { fill: parent; margins: 6 }
			visible: !root.types
			model: root.lines
			interactive: contentHeight > height
			boundsBehavior: Flickable.StopAtBounds
			keyNavigationEnabled: true
			keyNavigationWraps: true
			highlightMoveDuration: 0
			highlight: Rectangle { radius: Math.max(0, Look.roundCard - 6); color: Look.hover; visible: Ui.keyboard }
			Keys.onReturnPressed: root.take(root.lines[currentIndex])
			Keys.onEnterPressed: root.take(root.lines[currentIndex])
			Keys.onSpacePressed: root.take(root.lines[currentIndex])
			Keys.priority: Keys.BeforeItem
			Keys.onPressed: e => { if (e.key === Qt.Key_Down || e.key === Qt.Key_Up) Ui.keyboard = true; e.accepted = false }
			ScrollMark { view: list }
			delegate: Item {                   // the keyboard stays with the list, so no ring besides the highlight
				id: line
				required property var modelData
				required property int index
				width: ListView.view.width
				height: 36
				Tap {
					anchors.fill: parent
					round: Math.max(0, Look.roundCard - 6)
					activeFocusOnTab: false
					Accessible.name: line.modelData.text
					onTapped: root.take(line.modelData)
					Icon { visible: line.modelData.icon !== undefined; x: 10; anchors.verticalCenter: parent.verticalCenter; name: line.modelData.icon ?? ""; size: 18; color: line.modelData.danger ? Look.bad : Look.text2 }
					Rectangle {                    // a theme shows itself by its colours
						visible: line.modelData.colours !== undefined
						x: 10; anchors.verticalCenter: parent.verticalCenter
						width: 18; height: 18; radius: Look.round === 0 ? 0 : 9
						color: line.modelData.colours?.[0] ?? "transparent"
						border { width: 1; color: Look.edge }
						Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: Look.round === 0 ? 0 : 4; color: line.modelData.colours?.[1] ?? "transparent" }
					}
					Label { anchors { left: parent.left; leftMargin: 38; right: next.left; verticalCenter: parent.verticalCenter } text: line.modelData.text; color: line.modelData.danger ? Look.bad : Look.text }
					Icon { id: next; visible: line.modelData.more !== undefined; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } width: visible ? 18 : 0; name: "chevron_right"; size: 18; color: Look.text2 }
				}
			}
		}
		Field {
			id: field
			visible: root.types
			x: 6; y: 6
			width: parent.width - 12 - 40; height: 40
			hint: "Its name"
			onAccepted: root.said()
		}
		IconButton { visible: root.types; anchors { left: field.right; leftMargin: 4; verticalCenter: field.verticalCenter } icon: "check"; tip: "Keep this name"; onTapped: root.said() }
	}
}
