// One thing and the keys that do it. Press the keys to change them, the plus
// for a second way to it.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	required property string modelData     // its id
	required property Item table
	readonly property var k: KeyList.find(modelData) ?? { id: modelData, name: "", keys: [], shipped: [], series: "", own: false, changed: false }
	readonly property bool takes: table.takes === modelData
	readonly property bool shifted: k.changed && !k.own
	readonly property bool near: over.hovered || (Ui.keyboard && focusIn())
	function focusIn() { let p = Window.activeFocusItem; while (p && p !== root) p = p.parent; return p === root }

	width: parent?.width ?? 300
	readonly property bool under: !takes && name.implicitWidth + keys.width + 48 > width
	implicitHeight: takes ? 44 + take.height + 14 : under ? name.height + keys.height + 26 : Math.max(48, name.height + 14, keys.height + 12)

	HoverHandler { id: over }
	Rectangle { id: glow; anchors.fill: parent; radius: Look.roundCard; color: Look.accentSoft; opacity: 0; Behavior on opacity { NumberAnimation { duration: Look.ease } } }

	// asked for in the search
	readonly property bool asked: Way.at === "key " + modelData
	onAskedChanged: if (asked) show.restart()
	Connections { target: Way; function onAsked() { if (root.asked) show.restart() } }
	Timer {
		id: show
		interval: 80
		running: root.asked
		onTriggered: {
			Way.reveal(root, true)
			glow.opacity = 1; dim.restart()
			if (Way.grab) { Way.grab = false; Ui.keyboard = true; root.nextItemInFocusChain(true)?.forceActiveFocus(Qt.TabFocusReason) }
		}
	}
	Timer { id: dim; interval: 900; onTriggered: glow.opacity = 0 }

	Label {
		id: name
		x: 16
		y: root.takes ? 12 : root.under ? 12 : Math.round((root.height - height) / 2)
		width: Math.min(implicitWidth, root.width - 32 - (root.under || root.takes ? 0 : keys.width + 12))
		text: root.k.name
		wrapMode: Text.WordWrap
	}
	Row {
		id: keys
		visible: !root.takes
		anchors { right: parent.right; rightMargin: 12 }
		y: root.under ? name.y + name.height + 4 : Math.round((root.height - height) / 2)
		spacing: 2

		IconButton {
			width: 32; height: 32; size: 18
			visible: root.shifted
			icon: "restart_alt"; color: Look.text2
			tip: "Put back: " + (root.k.shipped.length ? root.k.shipped.map(c => KeyList.pretty(c, root.k.series).join(" ")).join(" or ") : "Off")
			onTapped: { const here = activeFocus; Ui.dropTip(null); KeyList.reset(root.modelData); if (here) root.rest() }
		}
		IconButton {
			width: 32; height: 32; size: 18
			icon: "add"; color: Look.text2
			opacity: root.near || activeFocus ? 1 : 0
			tip: root.k.keys.length ? "Other keys for it as well" : "Give it keys"
			onTapped: root.table.begin(root.modelData, root.k.keys.length)
		}
		Repeater {
			model: root.k.keys
			Tap {
				id: chip
				required property string modelData
				required property int index
				width: caps.width + 10
				height: 36
				tip: "Press to change"
				Accessible.name: KeyList.pretty(modelData, root.k.series).join(" ") + ", " + root.k.name
				onTapped: root.table.begin(root.modelData, index)
				onMenu: root.table.drop(root.modelData, index)
				Keys.onDeletePressed: root.table.drop(root.modelData, index)
				KeyCaps { id: caps; anchors.centerIn: parent; words: KeyList.pretty(chip.modelData, root.k.series) }
			}
		}
		Tap {
			visible: root.k.keys.length === 0
			width: off.implicitWidth + 24; height: 36
			tip: "Give it keys"
			Accessible.name: "Off, " + root.k.name
			onTapped: root.table.begin(root.modelData, 0)
			Label { id: off; anchors.centerIn: parent; text: "Off"; color: Look.text2 }
		}
		IconButton {
			visible: root.k.own
			width: 32; height: 32; size: 18
			icon: "edit"; color: Look.text2
			tip: "Change or take away"
			onTapped: root.table.edit(root.k.at)
		}
	}
	Loader {
		id: take
		active: root.takes
		x: 16; y: 44
		width: root.width - 32
		sourceComponent: KeyTake {
			entry: root.modelData
			series: root.k.series
			removable: root.table.slot < root.k.keys.length
			Component.onCompleted: start()
			onTook: combo => root.table.put(root.modelData, combo)
			onGone: root.table.end()
			onRemoved: root.table.drop(root.modelData, root.table.slot)
		}
	}
	function rest() { Qt.callLater(() => { const c = keys.children.filter(i => i.visible && i.activeFocusOnTab && i.opacity > 0); (c[c.length - (k.own ? 2 : 1)] ?? null)?.forceActiveFocus() }) }
}
