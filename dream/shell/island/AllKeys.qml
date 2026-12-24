// Every key, one below the other. The ones you need most stand open, the rest
// waits in its sections: a click on a heading folds it open or shut, and that is
// remembered. Type to find one; Enter or a click does what the key does.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	required property var island
	readonly property bool time: words.text === ""

	readonly property var first: ["launcher", "files", "browser", "terminal", "close", "space", "spaceTake", "full", "clipboard", "shotPart", "lock"]
	readonly property string most: "Used most"
	readonly property int tall: 36
	readonly property int begin: island.restTall + 8
	readonly property string asked: Apps.clean(words.text.trim())

	implicitWidth: Math.min(island.most, 440 * Math.max(1, Look.k) + 2 * Look.pad)
	// as tall as eleven lines, so folding a section moves the lines and not the island
	implicitHeight: Math.min(island.tallest, begin + 11 * tall + Look.pad)

	// ---- what there is ---------------------------------------------------------
	readonly property var all: KeyList.all.filter(k => k.name !== "" && k.keys.length > 0)
	readonly property var used: first.map(id => all.find(k => k.id === id)).filter(k => k)
	// [{ name, keys }], and one part without a name while you look for something
	readonly property var parts: {
		if (asked !== "") return [{ name: "", keys: all.map(k => [worth(k), k]).filter(f => f[0] > 0).sort((a, b) => b[0] - a[0]).map(f => f[1]) }]
		return [{ name: most, keys: used }].concat(KeyList.groups.map(g => ({ name: g, keys: all.filter(k => k.group === g && !used.includes(k)) }))).filter(p => p.keys.length > 0)
	}
	function worth(k) {
		const caps = k.keys.map(c => Apps.clean(KeyList.pretty(c, k.series).join(" ")))
		return Math.max(Apps.fit(k.name, asked), caps.some(c => c === asked.replace(/\s*\+\s*/g, " ")) ? 95 : asked.length > 1 && caps.some(c => c.includes(asked.replace(/\s*\+\s*/g, " "))) ? 45 : 0, Apps.fit(k.group, asked) * 0.5, asked.length > 2 && (Finder.more[k.id]?.[1] ?? "").split(" ").some(w => w.startsWith(asked)) ? 50 : 0)
	}

	// the sections that stand open
	readonly property var open: Settings.island.keysOpen ?? [most]
	function isOpen(name) { return name === "" || open.includes(name) }
	function fold(name, wanted) {
		if (isOpen(name) === wanted) return
		Settings.set("island.keysOpen", wanted ? open.concat([name]) : open.filter(n => n !== name))
		if (wanted) Qt.callLater(reveal, name)
	}
	// what has just been folded open comes into view, its heading stays in sight
	function reveal(name) {
		const mine = lines.filter(l => l.head === name)
		if (!mine.length) return
		const want = Math.min(mine[0].y, mine[mine.length - 1].y + tall - view.height)
		if (want > view.contentY) { slide.to = want; slide.restart() }
	}

	// ---- the chosen one ----------------------------------------------------------
	// every line you can see now: { id, head } or { id, key }, and where it stands
	readonly property var lines: {
		const out = []; let y = 0
		for (const p of parts) {
			if (p.name !== "") { out.push({ id: "#" + p.name, head: p.name, y: y }); y += tall }
			if (isOpen(p.name)) for (const k of p.keys) { out.push({ id: k.id, key: k, head: p.name, y: y }); y += tall }
		}
		return out
	}
	property string at: ""
	readonly property int place: lines.findIndex(l => l.id === at)
	onAskedChanged: { at = asked === "" ? "" : lines[0]?.id ?? ""; view.contentY = 0 }
	function can(k) { return k && !k.series && !k.mouse }
	function step(n) {
		if (!lines.length) return
		at = lines[place < 0 ? (n > 0 ? 0 : lines.length - 1) : Math.max(0, Math.min(lines.length - 1, place + n))].id
		Qt.callLater(show)
	}
	function show() {
		const l = lines[place], end = lines.length ? lines[lines.length - 1].y + tall : 0
		if (!l) return
		if (l.y < view.contentY) view.contentY = l.y
		else if (l.y + tall > view.contentY + view.height) view.contentY = Math.min(Math.max(0, end - view.height), l.y + tall - view.height)
	}
	function go() {
		const l = lines[place]
		if (!l) return
		if (l.key) { if (can(l.key)) Finder.perform(l.key.does) } else fold(l.head, !isOpen(l.head))
	}
	// Left and Right fold like in any list with sections
	function side(way) {
		const l = lines[place]
		if (!l || l.head === "") return
		if (way > 0) fold(l.head, true)
		else { at = "#" + l.head; fold(l.head, false); Qt.callLater(show) }
	}

	function key(e) {
		if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) step(1)
		else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) step(-1)
		else if (e.key === Qt.Key_Right && words.text === "") side(1)
		else if (e.key === Qt.Key_Left && words.text === "") side(-1)
		else if (e.key === Qt.Key_PageDown) step(9)
		else if (e.key === Qt.Key_PageUp) step(-9)
		else if (e.key === Qt.Key_Home && words.text === "") step(-1e6)
		else if (e.key === Qt.Key_End && words.text === "") step(1e6)
		else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) go()
		else return
		e.accepted = true
	}
	Typed { id: words; island: root.island; onKey: e => root.key(e) }

	Button {
		anchors { right: parent.right; rightMargin: Look.pad }
		y: Math.round((root.island.restTall - height) / 2) + 2
		height: 28
		icon: "edit"
		text: "Change"
		rest: "transparent"
		activeFocusOnTab: false
		onTapped: Ui.openSettings("keys")
	}

	Flickable {
		id: view
		x: Look.pad
		y: root.begin
		width: parent.width - 2 * Look.pad
		height: root.implicitHeight - y - Look.pad
		contentHeight: list.height
		interactive: contentHeight > height
		clip: true
		boundsBehavior: Flickable.StopAtBounds
		// a section that shuts can leave you below the end
		onContentHeightChanged: if (!slide.running && contentY > Math.max(0, contentHeight - height)) contentY = Math.max(0, contentHeight - height)

		// as long as the unfolding, so both move as one
		NumberAnimation { id: slide; target: view; property: "contentY"; duration: Look.ease; easing.type: Easing.OutCubic }
		onMovementStarted: slide.stop()

		Column {
			id: list
			width: parent.width - 14            // the mark that shows how far you are has the rest
			Repeater { model: root.parts; Part {} }
		}
	}
	ScrollMark { view: view }

	component Part: Item {
		id: part
		required property var modelData
		readonly property bool open: root.isOpen(modelData.name)
		readonly property int headed: modelData.name === "" ? 0 : root.tall
		property real unfolded: open ? 1 : 0
		Behavior on unfolded { NumberAnimation { duration: Look.ease; easing.type: Easing.OutCubic } }

		width: list.width
		height: headed + unfolded * modelData.keys.length * root.tall
		clip: unfolded > 0 && unfolded < 1

		Item {
			visible: part.headed > 0
			width: parent.width; height: root.tall
			Mark { on: root.at === "#" + part.modelData.name }
			Tap {
				anchors.fill: parent; activeFocusOnTab: false
				Accessible.name: part.modelData.name + (part.open ? ", open" : ", folded")
				onTapped: { root.at = ""; root.fold(part.modelData.name, !part.open) }
			}
			Icon { x: 6; anchors.verticalCenter: parent.verticalCenter; name: "chevron_right"; size: 18; color: Look.text2; rotation: part.unfolded * 90 }
			Label { x: 32; height: parent.height; text: part.modelData.name; strong: true; verticalAlignment: Text.AlignVCenter }
			Label { anchors { right: parent.right; rightMargin: 12 } height: parent.height; text: part.modelData.keys.length; color: Look.text2; font.pixelSize: Look.small; opacity: 1 - part.unfolded; verticalAlignment: Text.AlignVCenter }
		}
		// the lines are only made when somebody looks at them
		Loader {
			y: part.headed
			width: parent.width
			active: part.unfolded > 0
			opacity: part.unfolded
			sourceComponent: Column { Repeater { model: part.modelData.keys; Line {} } }
		}
	}
	component Mark: Rectangle {
		property bool on: false
		anchors.fill: parent; visible: on; radius: Look.round; color: Look.accentSoft; border { width: 1; color: Look.accentText }
	}
	component Line: Item {
		id: row
		required property var modelData
		width: list.width; height: root.tall
		Mark { on: root.at === row.modelData.id }
		Tap { anchors.fill: parent; visible: root.can(row.modelData); activeFocusOnTab: false; onTapped: Finder.perform(row.modelData.does) }
		Label { x: root.asked === "" ? 32 : 12; height: parent.height; width: parent.width - x - caps.width - 20; text: row.modelData.name; elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter }
		Row {
			id: caps
			anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
			spacing: 4
			Repeater { model: KeyList.pretty(KeyList.first(row.modelData), row.modelData.series); Cap { required property string modelData; text: modelData } }
		}
	}

	Label { visible: root.asked !== "" && root.lines.length === 0; anchors.horizontalCenter: parent.horizontalCenter; y: root.begin + 60; text: "No key by that name"; color: Look.text2 }
}
