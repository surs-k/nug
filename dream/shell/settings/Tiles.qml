// Which tiles Home shows, and in what order. Drag one by its handle, or go to
// the handle with the keyboard and press the up and down arrows.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.parts

Item {
	id: root
	readonly property int tall: 48
	property var shipped: []
	readonly property var names: shipped.concat(Settings.own.filter(f => f.startsWith("tiles/")).map(f => f.slice(6)))
	readonly property var on: (Settings.home.tiles ?? []).filter(n => names.includes(n))
	readonly property var kept: on.concat(names.filter(n => !on.includes(n)))
	property var order: kept               // as it stands now, also while you drag
	onKeptChanged: if (!held) order = kept
	property string held: ""
	property bool ready: false
	Timer { interval: 200; running: root.names.length > 0; onTriggered: root.ready = true }

	implicitHeight: 4 + names.length * tall + 4

	function keep(list) { Settings.set("home.tiles", list) }
	function flip(name, to) { keep(to ? on.concat([name]) : on.filter(n => n !== name)) }
	function shift(name, to) {
		const list = order.filter(n => n !== name)
		to = Math.max(0, Math.min(on.length - 1, to))
		list.splice(to, 0, name)
		order = list
	}
	function nudge(name, way) { Ui.dropTip(null); shift(name, order.indexOf(name) + way); keep(order.slice(0, on.length)) }

	Process {
		running: true
		command: ["ls", Quickshell.shellDir + "/tiles"]
		stdout: StdioCollector { onStreamFinished: root.shipped = text.split("\n").filter(f => /^[A-Z]\w*\.qml$/.test(f)).map(f => f.charAt(0).toLowerCase() + f.slice(1, -4)) }
	}

	Head {
		z: 3
		visible: Settings.changed("home.tiles")
		anchors { right: parent.right; bottom: parent.top; bottomMargin: 2 }
		width: 40
		changed: true
		was: "as it came"
		onReset: Settings.reset("home.tiles")
	}

	Repeater {
		model: ScriptModel { values: [...root.order] }     // in the order you see, so Tab goes through them that way
		Item {
			id: line
			required property string modelData
			readonly property int at: root.order.indexOf(modelData)
			readonly property bool shows: root.on.includes(modelData)
			readonly property bool up: root.held === modelData
			readonly property bool there: real.item?.there ?? true
			property real dragY: 0
			width: root.width
			height: root.tall
			y: 4 + (up ? dragY : at * root.tall)
			z: up ? 5 : 1
			Behavior on y { enabled: root.ready && !line.up; NumberAnimation { duration: Look.quick * 1.5; easing.type: Easing.OutCubic } }

			// the tile itself says its name and its icon
			Loader {
				id: real
				visible: false
				source: Settings.ownTile(line.modelData) ? "file://" + Settings.dir + "/tiles/" + line.modelData + ".qml"
					: Qt.resolvedUrl("../tiles/" + line.modelData.charAt(0).toUpperCase() + line.modelData.slice(1) + ".qml")
			}
			Rectangle {
				anchors { fill: parent; leftMargin: 4; rightMargin: 4 }
				radius: Math.max(0, Look.roundCard - 4)
				color: line.up ? Look.mix(Look.base, Look.text, 0.18) : "transparent"
			}
			Tap {
				id: grip
				visible: line.shows
				x: 8; anchors.verticalCenter: parent.verticalCenter
				width: 28; height: 36
				tip: "Drag, or press ↑ ↓"
				Accessible.name: "Move " + title.text
				Icon { anchors.centerIn: parent; name: "drag_indicator"; color: Look.text2 }
				Keys.onUpPressed: { Ui.keyboard = true; root.nudge(line.modelData, -1) }
				Keys.onDownPressed: { Ui.keyboard = true; root.nudge(line.modelData, 1) }
				MouseArea {
					parent: grip                 // over the one it has
					z: 2
					anchors.fill: parent
					cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
					preventStealing: true
					property real from: 0
					onPressed: e => { Ui.keyboard = false; Ui.dropTip(null); from = mapToItem(line, 0, e.y).y; line.dragY = line.y - 4; root.held = line.modelData }
					onPositionChanged: e => {
						if (!pressed) return
						line.dragY = Math.max(0, Math.min((root.on.length - 1) * root.tall, mapToItem(root, 0, e.y).y - from - 4))
						const to = Math.round(line.dragY / root.tall)
						if (to !== line.at) root.shift(line.modelData, to)
						Way.reveal(line)
					}
					onReleased: { root.held = ""; root.keep(root.order.slice(0, root.on.length)) }
					onCanceled: { root.held = ""; root.order = root.kept }
				}
			}
			Icon { id: pic; x: 44; anchors.verticalCenter: parent.verticalCenter; name: real.item?.icon ?? "extension"; color: line.shows ? Look.text : Look.text2 }
			Label {
				id: title
				anchors { left: pic.right; leftMargin: 12; right: flip.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
				text: (real.item?.name ?? line.modelData) + (line.there ? "" : "  (not on this computer)")
				color: line.shows ? Look.text : Look.text2
			}
			Switch { id: flip; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } on: line.shows; onFlipped: to => root.flip(line.modelData, to); Accessible.name: title.text }
		}
	}
}
