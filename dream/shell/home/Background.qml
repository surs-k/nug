// Programs that sit in the background. A click opens one; a right click or the
// arrow shows its own menu, drawn here in the desktop's own way. Those you never
// need can be hidden from the list.

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.core
import qs.parts

Column {
	id: root
	spacing: 4
	readonly property real room: (Window.height || 700) - 42 - 20 - 44
	property var who: null                 // the program whose menu is open
	property var way: []                   // from its menu into the submenus
	property bool all: false               // the hidden ones too
	readonly property int deep: who ? way.length + 1 : 0
	readonly property var shown: all ? Tray.all : Tray.shown

	// every open level keeps its own reader, or going back would find it closed
	Instantiator {
		id: levels
		model: ScriptModel { values: root.who?.hasMenu ? [root.who.menu, ...root.way] : [] }
		QsMenuOpener { required property var modelData; menu: modelData }
	}
	readonly property var entries: levels.count > 0 && levels.count >= way.length + 1 ? [...(levels.objectAt(way.length)?.children?.values ?? [])] : []
	readonly property var leave: way.length === 0 ? entries.find(e => /^(quit|exit)\b/i.test(e.text) && e.enabled) ?? null : null          // its own Quit goes to the top

	function open(i) { if (i.onlyMenu) enter(i); else { Ui.close(); i.activate() } }
	function enter(i) { way = []; who = i }
	function up() { if (way.length) { from = way[way.length - 1]; way = way.slice(0, -1) } else { from = who; who = null } }
	function press(e) {
		if (e.hasChildren) { way = [...way, e]; return }
		const stays = e.buttonType !== QsMenuButtonType.None
		e.triggered()
		if (!stays) Ui.close()
	}
	Keys.onEscapePressed: e => { if (deep) up(); else e.accepted = false }
	Keys.onPressed: e => Arrows.go(e, root)
	Connections { target: Tray; function onAllChanged() { if (root.who && !Tray.all.includes(root.who)) { root.who = null; root.way = [] } } }

	// the entries come a moment after the menu: then its first line takes the keyboard, once.
	// Going back you stand on the line you came from.
	property bool settled: true
	property var from: null
	onDeepChanged: { settled = false; Qt.callLater(settle) }
	onEntriesChanged: Qt.callLater(settle)
	function settle() {
		if (settled) return
		const all = [], group = deep ? lines : each
		for (let n = 0; n < group.count; n++) { const l = group.itemAt(n); if (l) all.push(deep ? l.line : l) }
		const fit = all.filter(l => l.visible && l.enabled), was = fit.find(l => from && (deep ? l.it : l.modelData) === from), to = was ?? fit[0] ?? (deep && !who.hasMenu ? hide : null)
		if (to) { to.forceActiveFocus(); settled = true; from = null }
	}

	PageHead {
		title: root.deep === 0 ? "Background" : root.way.length ? root.way[root.way.length - 1]?.text ?? "" : Tray.name(root.who)
		onBack: if (root.deep) root.up(); else Ui.page = ""
		Button { visible: root.leave !== null; implicitHeight: 32; anchors.verticalCenter: parent.verticalCenter; text: "Quit"; onTapped: { root.leave.triggered(); root.who = null } }
	}

	// ---- the programs -------------------------------------------------------------
	Scroll {
		visible: root.deep === 0
		width: parent.width
		most: Math.max(200, Math.min(560, root.room))
		spacing: 2
		Repeater {
			id: each
			model: ScriptModel { values: root.shown }
			ListRow {
				id: row
				required property var modelData
				required property int index
				focus: index === 0
				picture: modelData ? Tray.picture(modelData) || " " : ""
				title: modelData ? Tray.name(modelData) : ""
				about: modelData ? (Tray.hidden(modelData) ? "Hidden" : Tray.says(modelData)) : ""
				strong: modelData?.status === Status.NeedsAttention && !Tray.hidden(modelData)
				onTapped: root.open(modelData)
				onMenu: root.enter(modelData)
				onMiddle: modelData.secondaryActivate()
				Icon { visible: row.strong; name: "notifications_active"; fill: true; size: 18; color: Look.accentText; anchors.verticalCenter: parent.verticalCenter }
				IconButton { width: 32; height: 32; icon: "chevron_right"; color: Look.text2; tip: "Its menu"; onTapped: root.enter(row.modelData) }
			}
		}
		Fact { visible: root.shown.length === 0 && Tray.kept.length === 0; icon: "layers"; title: "Nothing in the background"; about: "Chats, sync and other programs that keep running show up here." }
		ListRow {
			visible: Tray.kept.length > 0
			icon: root.all ? "visibility_off" : "visibility"
			title: root.all ? "Show fewer" : Tray.kept.length + " hidden"
			onTapped: root.all = !root.all
		}
	}

	// ---- one program's menu -----------------------------------------------------------
	Scroll {
		id: menu
		visible: root.deep > 0
		width: parent.width
		most: Math.max(200, Math.min(560, root.room))
		Repeater {
			id: lines
			model: ScriptModel { values: root.entries.filter(e => e !== root.leave) }
			Item {
				id: entry
				required property var modelData
				required property int index
				readonly property var e: modelData
				readonly property alias line: line
				readonly property bool radio: e?.buttonType === QsMenuButtonType.RadioButton
				readonly property bool gap: e?.isSeparator ?? false
				readonly property bool set: (e?.checkState ?? Qt.Unchecked) !== Qt.Unchecked
				width: parent.width
				height: !e || gap && (index === 0 || index === root.entries.length - 1 || !!root.leave && index >= root.entries.length - 2) ? 0 : gap ? 9 : line.height
				Rectangle { visible: entry.gap && entry.height > 0; x: 44; y: 4; width: parent.width - 56; height: 1; color: Look.line }
				ListRow {
					id: line
					readonly property var it: entry.e
					visible: !entry.gap
					enabled: entry.e?.enabled ?? false
					title: entry.e?.text ?? ""
					icon: !entry.e || entry.e.buttonType === QsMenuButtonType.None ? " " : entry.radio ? (entry.set ? "radio_button_checked" : "radio_button_unchecked") : entry.set ? "check_box" : "check_box_outline_blank"
					iconColor: entry.set ? Look.accentText : Look.text2
					height: 40
					onTapped: root.press(entry.e)
					Icon { visible: entry.e?.hasChildren ?? false; name: "chevron_right"; width: 32; color: Look.text2; anchors.verticalCenter: parent.verticalCenter }
				}
			}
		}
		Fact { visible: root.who !== null && !root.who.hasMenu; icon: "layers"; title: "It has no menu of its own" }
		Item { width: 1; height: 4; visible: root.way.length === 0 }
		ListRow {
			id: hide
			visible: root.way.length === 0 && root.who !== null
			readonly property bool gone: root.who !== null && Tray.hidden(root.who)
			icon: gone ? "visibility" : "visibility_off"
			title: gone ? "Show in the list again" : "Hide from the list"
			onTapped: { const i = root.who, to = !gone; root.who = null; Tray.hide(i, to) }
		}
	}
}
