// The wallpapers of the look you wear, and a way to add one. A new one is sorted into the
// look it fits, and brings it with it. All of them at once are in the island's Wallpapers.

import QtQuick
import Quickshell
import qs.core
import qs.parts

Item {
	id: root
	readonly property var some: Papers.list.filter(p => p.look === Settings.look.name || p.path === Papers.now?.path)
	readonly property int count: Math.max(2, Math.floor((width - 32 + 8) / 140))
	readonly property real wide: Math.floor((width - 32 - (count - 1) * 8) / count)
	implicitHeight: less.y + less.height + 16
	Component.onCompleted: Papers.refresh()

	Head { id: head; x: 16; y: 8; width: parent.width - 32; text: "Wallpaper"; changed: Settings.look.wallpaper !== ""; was: "the look's own"; onReset: Settings.reset("look.wallpaper")
		Button { text: "See all"; onTapped: Ui.show("Wallpapers") }
	}
	Flow {
		id: grid
		x: 16; y: head.y + head.height + 8
		width: parent.width - 32
		spacing: 8
		Repeater {
			id: cells
			model: ScriptModel { values: root.some; objectProp: "path" }
			Tap {
				id: cell
				required property var modelData
				required property int index
				readonly property bool chosen: Papers.now?.path === modelData.path
				width: root.wide
				height: Math.round(width * 0.625)
				tip: modelData.name
				Accessible.name: modelData.name + (chosen ? ", in use" : "")
				onTapped: Papers.choose(modelData.value)
				Keys.onDownPressed: e => root.go(index + root.count, e)
				Keys.onUpPressed: e => root.go(index - root.count, e)
				Paper { id: pic; anchors { fill: parent; margins: cell.chosen ? 4 : 0 } radius: Math.max(0, Look.round - (cell.chosen ? 4 : 0)); paper: cell.modelData }
				Rectangle { anchors.fill: parent; visible: cell.chosen; radius: Look.round; color: "transparent"; border { width: 2; color: Look.accentText } }
				Rectangle {
					visible: cell.chosen
					anchors { right: parent.right; bottom: parent.bottom; margins: 10 }
					width: 22; height: 22; radius: Look.round === 0 ? 0 : 11
					color: Look.accent
					Icon { anchors.centerIn: parent; name: "check"; size: 16; color: Look.accentInk }
				}
				IconButton {
					id: gone
					visible: (cell.hovered || hovered || cell.ringed || activeFocus)
					anchors { right: parent.right; top: parent.top; margins: 6 }
					width: 30; height: 30; size: 18
					rest: Look.mix(Look.base, Look.text, 0.08)
					icon: "delete"
					tip: cell.modelData.own ? "Into the wastebasket" : "Remove"
					onTapped: { Way.leave(gone); Papers.remove(cell.modelData) }
				}
			}
		}
		Tap {
			id: more
			width: root.wide
			height: Math.round(width * 0.625)
			rest: Look.hover
			Accessible.name: "Choose a file"
			onTapped: finder.active = true
			Keys.onUpPressed: e => root.go(cells.count - root.count, e)
			Column {
				anchors.centerIn: parent
				spacing: 4
				Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "add_photo_alternate"; size: 24; color: Look.text2 }
				Label { text: "Choose a file"; font.pixelSize: Look.small }
			}
		}
	}
	// what came with the desktop and was removed
	Item {
		id: less
		x: 16; y: grid.y + grid.implicitHeight + (visible ? 8 : 0)
		width: parent.width - 32
		height: visible ? back.height : 0
		visible: Papers.away > 0
		Label { height: parent.height; text: Papers.away + " removed"; color: Look.text2; font.pixelSize: Look.small }
		Button { id: back; anchors.right: parent.right; text: "Bring back"; onTapped: { Way.leave(back); Papers.bringBack() } }
	}
	function go(i, e) { const c = i < cells.count ? cells.itemAt(i) : i < cells.count + count ? more : null; if (c && i >= 0) { Ui.keyboard = true; c.forceActiveFocus(Qt.TabFocusReason) } else e.accepted = false }

	// a picture dropped on the window works too
	DropArea {
		anchors.fill: parent
		keys: ["text/uri-list"]
		onDropped: d => { const some = Papers.dropped(d); if (some.length) Papers.add(some) }
		Rectangle { anchors.fill: parent; visible: parent.containsDrag; radius: Look.roundCard; color: Look.accentSoft; border { width: 2; color: Look.accentText } }
	}
	Loader {
		id: finder
		active: false
		parent: root.Window.contentItem
		anchors.fill: parent
		z: 800
		sourceComponent: PictureFinder { onPicked: path => { finder.active = false; more.forceActiveFocus(); Papers.add([path]) } onGone: { finder.active = false; more.forceActiveFocus() } }
	}
}
