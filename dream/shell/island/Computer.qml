// How is my computer doing, and what runs on it: two areas, one at a time.
// Its parts are in shell/computer/. It reads and measures only while it is open.
//   dream open Computer              tiles: processor, graphics, memory, network, disks
//   dream open Computer.programs     the programs, to quit or force quit one
//   dream open Computer.net          with one tile open: cpu, gpu, mem, net, disks

import QtQuick
import qs.core
import qs.parts
import qs.computer

FocusScope {
	id: root
	required property var island
	readonly property bool time: true
	focus: true
	property string area: "performance"
	readonly property bool list: area === "programs"
	readonly property int head: island.restTall + 10
	readonly property real room: island.tallest - head - Look.pad
	implicitWidth: Math.min(island.most, Math.round(640 * Math.max(1, Look.k * 0.92)))
	implicitHeight: head + Math.min(room, (list ? second.item?.implicitHeight : first.item?.implicitHeight) ?? 288) + Look.pad

	Component.onCompleted: { Load.on = true; turn() }
	Component.onDestruction: Load.on = false
	Connections { target: Ui; function onPageChanged() { if (Ui.open === "Computer") root.turn() } }
	property string first0: ""             // the tile to open, once the tiles are there
	function turn() {
		area = Ui.page === "programs" ? "programs" : "performance"
		if (!list) { first0 = Ui.page; if (first.item && first0) first.item.open = first0 }
		focusIt()
	}
	function focusIt() { Qt.callLater(() => (list ? second : first).forceActiveFocus()) }
	function go(to) { area = to; focusIt() }
	function back() { return list ? search.fold() || (second.item?.back() ?? false) : first.item?.back() ?? false }
	Keys.onPressed: e => {
		if (e.modifiers & Qt.ControlModifier && (e.key === Qt.Key_Tab || e.key === Qt.Key_PageDown || e.key === Qt.Key_PageUp)) { go(list ? "performance" : "programs"); e.accepted = true }
		else if (list) search.take(e)
	}

	// ---- the switch, beside the time -----------------------------------------------------
	Item {
		id: tabs
		x: 10; y: Math.round((root.island.restTall - 28) / 2) + 1
		width: row.width; height: 28
		Follow { of: areas; at: root.list ? 1 : 0; color: Look.card; radius: Look.round === 0 ? 0 : 14 }
		Row {
			id: row
			Repeater {
				id: areas
				model: [{ to: "performance", text: "Performance" }, { to: "programs", text: "Programs" }]
				Tap {
					required property var modelData
					width: word.implicitWidth + 24
					height: 28
					round: 14
					ringGap: 0
					Accessible.role: Accessible.PageTab
					Accessible.name: modelData.text
					onTapped: root.go(modelData.to)
					Label { id: word; anchors.centerIn: parent; text: parent.parent.modelData.text; color: root.area === parent.parent.modelData.to ? Look.text : Look.text2 }
				}
			}
		}
	}
	Search {
		id: search
		anchors { right: parent.right; rightMargin: 10 }
		y: tabs.y - 2
		wide: 210
		home: second
		visible: root.list
		onAccepted: { second.forceActiveFocus() }
	}

	component Area: Loader {
		id: a
		property bool on: false
		x: Look.pad; y: root.head
		width: parent.width - 2 * Look.pad
		active: on || opacity > 0
		enabled: on
		focus: on
		opacity: on ? 1 : 0
		Behavior on opacity { NumberAnimation { duration: Look.quick } }
	}
	Area {
		id: first
		on: !root.list
		sourceComponent: Flickable {
			id: view
			property alias open: tiles.open
			function back() { return tiles.back() }
			implicitHeight: tiles.implicitHeight
			height: Math.min(root.room, implicitHeight)
			contentHeight: tiles.implicitHeight
			interactive: contentHeight > root.room
			boundsBehavior: Flickable.StopAtBounds
			clip: interactive
			Performance { id: tiles; width: view.width; focus: true; open: root.first0; onProgram: key => { root.wanted = key; root.go("programs") } }
			ScrollMark { view: view }
		}
	}
	property string wanted: ""
	Area {
		id: second
		on: root.list
		sourceComponent: Programs { tallest: Math.min(root.room, 572); find: search.text; go: root.wanted; focus: true; Component.onCompleted: root.wanted = "" }
	}
	onListChanged: if (!list) search.text = ""
}
