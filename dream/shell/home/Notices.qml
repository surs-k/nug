// What programs told you, newest first. A click opens one, the cross or the
// middle button removes it. The arrow shows all of it: the whole text, what you
// can do, older ones from the same program, and how much that program may say.
// Keys: Enter opens, Delete removes, right and left unfold and fold.

import QtQuick
import Quickshell
import qs.core
import qs.parts

Column {
	id: root
	spacing: 8
	readonly property real room: (Window.height || 700) - 42 - 20 - 44 - 64          // what the list may take, below the title and the switch
	property var sets: ({})                // by key: the notices that share a card
	property var keys: []
	property string open: ""               // the card that is unfolded

	Component.onCompleted: { sort(); Notices.seen(); Qt.callLater(() => (cards.itemAt(0) ?? quiet).forceActiveFocus()) }
	// the first arrow key only shows where you are: on the newest one
	Keys.priority: Keys.BeforeItem
	Keys.onDownPressed: e => { if (Ui.keyboard) e.accepted = false; else Ui.keyboard = true }
	Connections { target: Notices; function onListChanged() { root.sort() } }
	function sort() {                      // more than two from one program share a card
		const by = {}, sets = {}, keys = []
		for (const n of Notices.list) (by["-" + n.name] = by["-" + n.name] ?? []).push(n)
		for (const n of Notices.list) {
			const all = by["-" + n.name], key = all.length > 2 ? "-" + n.name : String(n.number)
			if (!sets[key]) { sets[key] = all.length > 2 ? all : [n]; keys.push(key) }
		}
		root.sets = sets
		root.keys = keys
		Qt.callLater(stay)
	}
	property int at: 0                     // the card the keyboard was on last: when it goes, the next one takes over
	function stay() {
		let on = Window.activeFocusItem
		while (on && on !== root) on = on.parent
		if (!on && Ui.keyboard && enabled) (cards.itemAt(Math.min(at, cards.count - 1)) ?? quiet).forceActiveFocus()
	}

	PageHead {
		title: "Notifications"
		onBack: Ui.page = ""
		Button { visible: Notices.count > 0; height: 32; text: "Clear all"; onTapped: Notices.clear() }
	}
	ListRow {
		icon: Modes.quiet ? "do_not_disturb_on" : "notifications"
		title: "Quiet"
		about: Modes.quiet ? "Only important ones show" : "New ones show for " + Settings.notifications.seconds + " seconds"
		activeFocusOnTab: false
		onTapped: Modes.setQuiet(!Modes.quiet)
		Switch { id: quiet; on: Modes.quiet; onFlipped: to => Modes.setQuiet(to) }
	}

	Column {                               // nothing here
		visible: Notices.count === 0
		width: parent.width
		topPadding: 20
		bottomPadding: 28
		spacing: 4
		Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "inbox"; size: 32; color: Look.text3; bottomPadding: 4 }
		Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Nothing waits for you" }
		Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: "What programs tell you stays here until you clear it."; color: Look.text2; font.pixelSize: Look.small }
	}
	Scroll {
		visible: Notices.count > 0
		width: parent.width
		most: root.room
		spacing: 8
		Repeater { id: cards; model: ScriptModel { values: root.keys } Card {} }
	}

	// ---- one card -----------------------------------------------------------------
	component Card: Tap {
		id: card
		required property string modelData
		required property int index
		property var notes: []
		readonly property var note: notes[0] ?? null
		readonly property bool unfolded: root.open === modelData
		readonly property bool more: notes.length > 1 || text.truncated || title.truncated || (note?.actions.length ?? 0) > 0
		Component.onCompleted: take()
		Connections { target: root; function onSetsChanged() { card.take() } }
		function take() { const s = root.sets[modelData]; if (s) notes = s }
		function fold(to) { root.open = to ? modelData : "" }
		function remove() { if (notes.length > 1) Notices.clear(note.name); else Notices.close(note) }
		readonly property bool within: { let on = Window.activeFocusItem; while (on && on !== card) on = on.parent; return on === card }
		onWithinChanged: if (within) root.at = index

		width: parent?.width ?? 384
		implicitHeight: Math.max(all.implicitHeight + 20, face.visible ? face.y + face.height + 12 : 0)
		round: Look.roundCard
		rest: Look.card
		Accessible.name: (note?.name ?? "") + ", " + (note?.title ?? "")
		onTapped: Notices.open(note)
		onMiddle: remove()
		onMenu: fold(!unfolded)
		Keys.onDeletePressed: remove()
		Keys.onRightPressed: e => { if (!unfolded) fold(true); else e.accepted = false }
		Keys.onLeftPressed: e => { if (unfolded) fold(false); else e.accepted = false }

		NoteIcon { x: 12; y: 12; size: 28; note: card.note }
		Column {
			id: all
			x: 52; y: 10
			width: parent.width - x - 12
			Item {
				width: parent.width
				height: who.implicitHeight + 1
				Label { id: who; width: Math.min(implicitWidth, parent.width - when.implicitWidth - ends.width); text: card.note?.name ?? ""; color: Look.text2; font.pixelSize: Look.small }
				Label { id: when; anchors.left: who.right; text: "  ·  " + (card.note ? Notices.ago(card.note.at) : ""); color: Look.text3; font.pixelSize: Look.small; even: true }
			}
			Label { id: title; width: parent.width - (card.note?.picture ? 52 : 0); text: card.note?.title ?? ""; strong: true; wrapMode: Text.Wrap; maximumLineCount: card.unfolded ? 8 : 1 }
			Label { id: text; visible: text !== ""; width: title.width; topPadding: 1; text: card.note?.text ?? ""; color: Look.text2; wrapMode: Text.Wrap; maximumLineCount: card.unfolded ? 200 : 3 }
			Flow {
				visible: card.unfolded && (card.note?.actions.length ?? 0) > 0
				width: parent.width
				topPadding: 10
				spacing: 8
				Repeater {
					model: card.unfolded ? card.note?.actions ?? [] : []
					Button { required property var modelData; height: 32; width: Math.min(implicitWidth, all.width); text: modelData.text; onTapped: Notices.act(card.note, modelData) }
				}
			}
			Item { visible: card.unfolded && card.notes.length > 1; width: 1; height: 6 }
			Repeater { model: card.unfolded ? card.notes.slice(1) : []; Older {} }
			Column {                         // how much this program may say
				visible: card.unfolded && card.note?.from !== null
				width: parent.width
				topPadding: 14
				bottomPadding: 2
				spacing: 6
				Label { width: parent.width; text: "Messages from " + (card.note?.name ?? "") + " are"; color: Look.text2; font.pixelSize: Look.small }
				Segmented {
					id: level
					options: [{ value: "important", text: "Important" }, { value: "normal", text: "Normal" }, { value: "silent", text: "Silent" }]
					value: card.note ? Notices.levelOf(card.note.name) : ""
					onPicked: v => Notices.setLevel(card.note.name, v)
				}
				Label { width: parent.width; text: Notices.meaning[level.value] ?? ""; color: Look.text2; font.pixelSize: Look.small; wrapMode: Text.Wrap }
			}
		}
		Thumb { id: face; visible: (card.note?.picture ?? "") !== ""; anchors { right: parent.right; rightMargin: 12 } y: 34; width: 40; height: 40; source: card.note?.picture ?? "" }
		Row {
			id: ends
			anchors { right: parent.right; rightMargin: 6 }
			y: 4
			Tap {
				visible: card.more || card.unfolded
				activeFocusOnTab: false
				width: Math.max(28, count.implicitWidth + (count.visible ? 36 : 0)); height: 28
				round: Look.round === 0 ? 0 : 999
				Accessible.name: card.unfolded ? "Less" : "More"
				onTapped: card.fold(!card.unfolded)
				Label { id: count; visible: card.notes.length > 1 && !card.unfolded; x: 10; height: parent.height; text: card.notes.length - 1 + " more"; font.pixelSize: Look.small; font.weight: Font.Medium; even: true }
				Icon { anchors { right: parent.right; rightMargin: 5 } height: parent.height; size: 18; name: card.unfolded ? "expand_less" : "expand_more"; color: Look.text2 }
			}
			IconButton { activeFocusOnTab: false; width: 28; height: 28; size: 16; icon: "close"; color: card.hovered || hovered ? Look.text : Look.text3; tip: card.notes.length > 1 ? "Remove all " + card.notes.length : ""; Accessible.name: "Remove"; onTapped: card.remove() }
		}
	}

	// an older one from the same program, inside its card
	component Older: Tap {
		id: old
		required property var modelData
		x: -8
		width: (parent?.width ?? 300) + 8
		implicitHeight: lines.implicitHeight + 12
		Accessible.name: modelData.title
		onTapped: Notices.open(modelData)
		onMiddle: Notices.close(modelData)
		Keys.onDeletePressed: Notices.close(modelData)
		Column {
			id: lines
			x: 8; y: 6
			width: parent.width - 44
			Label { width: parent.width; text: old.modelData.title; font.weight: Font.Medium }
			Label { width: parent.width; visible: text !== ""; text: Notices.ago(old.modelData.at) + (old.modelData.text ? "  ·  " + old.modelData.text.replace(/\n+/g, " ") : ""); color: Look.text2; font.pixelSize: Look.small; wrapMode: Text.Wrap; maximumLineCount: 2 }
		}
		IconButton { anchors { right: parent.right; rightMargin: -6 } y: 2; activeFocusOnTab: false; width: 28; height: 28; size: 16; icon: "close"; color: old.hovered || hovered ? Look.text : Look.text3; Accessible.name: "Remove"; onTapped: Notices.close(old.modelData) }
	}
}
