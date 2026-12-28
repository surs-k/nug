// A key of your own: what it does, its words, and the keys.

import QtQuick
import qs.core
import qs.parts

Sheet {
	id: root
	property int at: -1                    // which of yours, -1 for a new one
	readonly property var was: at >= 0 ? KeyList.own()[at] ?? null : null
	property string kind: "run"
	property string program: ""
	property string view: ""
	property string sent: ""               // the keys it sends
	property var keys: []
	property string auto: ""               // the words we suggested, until you write your own
	readonly property string does: kind === "run" ? (program ? "run " + program : "") : kind === "sh" ? (line.text.trim() ? "sh " + line.text.trim() : "") : kind === "keys" ? (sent ? "keys " + sent : "") : view ? "open " + view : ""
	readonly property bool whole: does !== "" && words.text.trim() !== "" && keys.length > 0
	readonly property var views: KeyList.all.filter(k => !k.own && k.does.startsWith("open ")).map(k => ({ value: k.does.slice(5), text: k.name }))
		.concat(Settings.own.filter(f => f.startsWith("island/")).map(f => ({ value: f.slice(7), text: f.slice(7) + ", your own" })))

	title: at < 0 ? "A key of your own" : "Your key"
	wide: 480
	Component.onCompleted: {
		pick.forceActiveFocus()
		if (!was) return
		const m = /^(\S+)\s*(.*)$/.exec(was.do ?? "") ?? ["", "sh", ""]
		kind = ["run", "open", "keys"].includes(m[1]) ? m[1] : "sh"
		if (kind === "run") program = m[2]; else if (kind === "open") view = m[2]; else if (kind === "keys") sent = m[2]; else line.text = m[2]
		words.text = was.name; keys = was.keys ?? []
	}
	readonly property var usual: ({ "CTRL + C": "Copy", "CTRL + V": "Paste", "CTRL + X": "Cut", "CTRL + Z": "Undo", "CTRL + S": "Save", "CTRL + A": "Select all", "CTRL + W": "Close the tab", "CTRL + T": "New tab", "CTRL + TAB": "Next tab" })
	function suggest(t) { if (words.text === "" || words.text === auto) { auto = t; words.text = t } }
	function done() {
		if (!whole) return
		const w = { name: words.text.trim(), do: does, keys: keys }
		if (at < 0) KeyList.add(w.name, w.do, w.keys); else KeyList.change(at, w)
		gone()
	}

	Column {
		width: parent.width
		spacing: 16
		bottomPadding: 20

		Segmented { options: [{ value: "run", text: "A program" }, { value: "keys", text: "Other keys" }, { value: "open", text: "A view" }, { value: "sh", text: "A command" }]; value: root.kind; onPicked: v => root.kind = v }
		Choose { id: pick; visible: root.kind === "run"; width: parent.width; options: Programs.choices; value: root.program; none: "Which program?"; onPicked: v => { root.program = v; root.suggest(Programs.choices.find(c => c.value === v)?.text ?? "") } }
		Choose { visible: root.kind === "open"; width: parent.width; options: root.views; value: root.view; none: "Which view?"; onPicked: v => { root.view = v; root.suggest(root.views.find(c => c.value === v)?.text ?? "") } }
		Field { id: line; visible: root.kind === "sh"; width: parent.width; hint: "The command, as you would type it in a terminal"; input.font.family: Look.mono; onAccepted: words.forceActiveFocus() }

		Column {
			visible: root.kind === "keys"
			width: parent.width
			spacing: 6
			Label { text: "It sends"; color: Look.text2; font.pixelSize: Look.small }
			Tap {
				id: sentChip
				visible: !sender.active
				width: parent.width; height: 40
				rest: Look.card
				Accessible.name: root.sent ? "It sends " + KeyList.pretty(root.sent, "").join(" ") : "Press to choose what it sends"
				onTapped: sender.active = true
				KeyCaps { visible: root.sent !== ""; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } words: root.sent ? KeyList.pretty(root.sent, "") : [] }
				Label { visible: root.sent === ""; anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter } text: "Click here, then press them, like Ctrl C"; color: Look.text2 }
			}
			Loader {
				id: sender
				active: false
				visible: active
				width: parent.width
				sourceComponent: KeyTake {
					sends: true
					Component.onCompleted: start()
					onTook: combo => { root.sent = combo; root.suggest(root.usual[KeyList.normal(combo)] ?? KeyList.pretty(combo, "").join(" ")); sender.active = false; chip.forceActiveFocus() }
					onGone: { sender.active = false; sentChip.forceActiveFocus() }
				}
			}
		}
		Column {
			width: parent.width
			spacing: 6
			Label { text: "Its words"; color: Look.text2; font.pixelSize: Look.small }
			Field { id: words; width: parent.width; hint: "What the list of keys calls it"; onAccepted: if (root.whole) root.done(); else take.active = true }
		}
		Column {
			width: parent.width
			spacing: 6
			Label { text: "Its keys, or a button of the mouse"; color: Look.text2; font.pixelSize: Look.small }
			Tap {
				id: chip
				visible: !take.active
				width: parent.width; height: 40
				rest: Look.card
				Accessible.name: root.keys.length ? KeyList.pretty(root.keys[0], "").join(" ") : "Press to give it keys"
				onTapped: take.active = true
				KeyCaps { visible: root.keys.length > 0; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } words: root.keys.length ? KeyList.pretty(root.keys[0], "") : [] }
				Label { visible: root.keys.length === 0; anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter } text: "Click here, then press them, or the mouse button"; color: Look.text2 }
			}
			Loader {
				id: take
				active: false
				visible: active
				width: parent.width
				sourceComponent: KeyTake {
					entry: root.at >= 0 ? "own" + (root.at + 1) : ""
					Component.onCompleted: start()
					onTook: combo => { root.keys = [combo].concat(root.keys.slice(1)); take.active = false; ok.forceActiveFocus() }
					onGone: { take.active = false; chip.forceActiveFocus() }
				}
			}
		}
		Item {
			width: parent.width; height: Look.target
			Button { visible: root.at >= 0; text: "Take it away"; danger: true; onTapped: { KeyList.remove(root.at); root.gone() } }
			Row {
				anchors.right: parent.right
				spacing: 8
				Button { text: "Cancel"; onTapped: root.gone() }
				Button { id: ok; text: root.at < 0 ? "Add" : "Done"; main: true; enabled: root.whole; onTapped: root.done() }
			}
		}
	}
}
