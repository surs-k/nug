// The wallpapers of the theme you wear, and nothing else; the other themes are in Looks.
// A new picture that fits another theme takes you there with it. Search, and the way to
// add a picture, wait behind the magnifier. How it works is in parts/Browse.qml.

import QtQuick
import qs.core
import qs.parts

Browse {
	id: root
	name: "Wallpapers"
	readonly property bool upright: island.modelData.height > island.modelData.width
	wide: upright ? 252 : 400
	tall: upright ? 448 : 250

	property string look: Settings.look.name          // the theme whose pictures these are
	property var order: []                 // stays as it was when you came, so nothing moves away under you
	all: order.map(k => Papers.list.find(p => p.path === k)).filter(p => p)
	key: p => p.path
	title: p => p.name
	group: p => ""
	start: Papers.now?.path ?? ""
	words: p => p.name + " " + (Papers.told[p.small] ?? "")
	wearing: p => Papers.hung(p, p.look !== look, was)
	empty: "No picture like that"
	none: "No pictures in this theme. The magnifier has a plus for yours"

	Component.onCompleted: { sort(); Papers.refresh() }
	function sort() {
		// one from another theme only when you had hung it yourself, or it would be gone from the wall
		const its = Papers.of(look).map(p => p.path)
		const now = Papers.now && !its.includes(Papers.now.path) ? its.concat([Papers.now.path]) : its, here = order.filter(k => now.includes(k))
		if (!order.length) { order = now; return }
		// a new one goes to the end, the others keep their place
		const out = here.concat(now.filter(k => !here.includes(k)))
		if (JSON.stringify(out) !== JSON.stringify(order)) order = out
	}
	Connections { target: Papers; function onListChanged() { root.sort() } }
	Connections {
		target: Papers
		function onReplaced(from, to) { const a = Papers.whole(from), b = Papers.whole(to); if (root.chosen === a && b) root.chosen = b; root.order = root.order.map(k => k === a && b ? b : k) }
	}
	onTyped: if (search.text !== "") Papers.learnAll()

	// ---- what can be done with one -----------------------------------------------------------
	choices: p => {
		const out = []
		out.push({ icon: "drive_file_move", text: p.own ? "Move to another theme" : "Add to another theme", more: () => Hues.places.filter(t => t.name !== p.look).map(t => ({ text: t.name, colours: [t.base, t.accent], does: () => root.shift(p, t.name) })) })
		if (p.own) {
			out.push({ icon: "edit", text: "Rename", ask: { text: p.name, does: t => { root.settle(); Papers.rename(p, t, q => { if (q) root.turnTo(q.path) }) } } })
		}
		out.push({ icon: "delete", text: p.own ? "Into the wastebasket" : "Remove", danger: true, does: () => root.drop(p) })
		return out
	}
	function settle() { Papers.put(Papers.look) }
	function shift(p, look) {
		settle()
		if (p.own) Papers.move(p, look, q => { if (q) root.told(q, "Now in " + look) })
		else Papers.bring(p.path, Papers.folderOf(look), "", "copy", (how, path) => Papers.refresh(() => { const q = Papers.find(Papers.short(path)); if (q) root.told(q, "Added to " + look); else root.say("There is no room left on the disk") }))
	}
	function drop(p) {
		const i = dial.at, next = dial.items[i + 1] ?? dial.items[i - 1]
		settle()
		if (next) turnTo(key(next))
		Papers.remove(p)
	}
	function told(p, words) { if (p.look) look = p.look; chosen = p.path; sort(); fill(); soonShow(); say(words) }
	function soonShow() { turnTo(chosen) }
	function say(words) { note = words; hush.restart() }
	Timer { id: hush; interval: 5000; onTriggered: root.note = "" }

	// ---- adding -------------------------------------------------------------------------------
	function back() {
		if (page) { page = false; search.text = ""; base.forceActiveFocus(); return true }
		return goBack()
	}
	tools: IconButton {
		id: more
		width: 32; height: 32; size: 20
		icon: root.page ? "close" : "add"
		tip: root.page ? "Back to the wallpapers" : "Add a picture of yours"
		onTapped: if (root.page) root.back(); else { root.page = true; root.search.text = ""; root.search.held = false; grid.active = true; grid.item.forceActiveFocus() }
	}
	tool: more
	home: page && grid.item ? grid.item : base
	Connections { target: root.search; function onAccepted() { if (root.page) grid.item.take() } }
	function add(paths) { page = false; search.text = ""; base.forceActiveFocus(); note = "Looking at its colours"; Papers.add(paths) }
	Loader {
		id: grid
		active: false
		x: 12; y: root.island.restTall + 12
		width: parent.width - 24; height: root.implicitHeight - y - 8
		visible: opacity > 0
		opacity: root.page ? 1 : 0
		Behavior on opacity { NumberAnimation { duration: Look.quick } }
		sourceComponent: PictureGrid { text: root.page ? root.search.text : ""; onPicked: path => root.add([path]) }
	}
	Connections {
		target: Sorter
		function onLanded(all, bad) {
			const last = all[all.length - 1]
			if (last) root.told(last.paper, all.length > 1 ? all.length + " pictures added" : last.made ? "New theme: " + last.look : last.same ? "You have this one already" : "Added to " + last.look)
			else if (bad.length) root.say(bad[0].why === "full" ? "There is no room left on the disk" : "This picture can’t be read")
		}
	}
	DropArea {
		anchors.fill: parent
		keys: ["text/uri-list"]
		onDropped: d => { const some = Papers.dropped(d); if (some.length) root.add(some) }
		Rectangle { anchors { fill: parent; margins: 6 } visible: parent.containsDrag; radius: Look.roundPanel - 6; color: Look.accentSoft; border { width: 2; color: Look.accentText } }
	}

	face: Component {
		Item {
			id: one
			property var it
			property int index
			property real near: 0
			Accessible.name: it?.name ?? ""
			Paper { id: pic; width: parent.width; height: root.tall; radius: Look.round === 0 ? 0 : Math.min(Look.roundCard, 14); paper: one.it }
			Rectangle { anchors.fill: pic; radius: pic.radius; color: "transparent"; border { width: 1; color: Look.line } }
			Label { y: root.tall + 7; width: parent.width; height: 24; horizontalAlignment: Text.AlignHCenter; font.pixelSize: Look.bar; color: Look.text2; opacity: Math.max(0, one.near * 2.5 - 1.5); text: root.note !== "" && one.it?.path === root.chosen ? root.note : one.it?.name ?? "" }
		}
	}
}
