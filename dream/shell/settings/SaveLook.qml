// Keeps the look as it is now, with everything you changed on it, under a name.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	property bool open: false
	property bool done: false
	readonly property string name: Papers.clean(field.text)
	readonly property bool taken: Look.shipped[name] !== undefined
	readonly property bool again: Look.mine[name] !== undefined
	implicitHeight: 16 + head.height + (open ? 12 + field.height + (hint.visible ? hint.height + 8 : 0) : 0) + 8

	// the field opens below the edge of the window: scroll to it, and to what it has to say
	onImplicitHeightChanged: if (open) Way.revealSoon(root)

	function save() {
		if (name === "" || taken || OwnLooks.typo) { field.wrong = true; return }
		OwnLooks.saveNow(name)
		open = false; done = true
		button.forceActiveFocus()
	}

	Head {
		id: head
		x: 16; y: 12
		width: parent.width - 32
		text: "Save as a look of my own"
		about: root.done ? "Saved as “" + Settings.look.name + "”" : "Keeps these colours, this picture and these shapes under a name"
		Button {
			id: button
			visible: !root.open
			text: "Save…"
			onTapped: { root.open = true; root.done = false; field.text = Look.mine[Settings.look.name] ? Settings.look.name : ""; field.forceActiveFocus() }
		}
	}
	Field {
		id: field
		visible: root.open
		x: 16; y: head.y + head.height + 12
		width: Math.min(300, parent.width - 32 - ways.width - 8)
		height: Look.target
		hint: "Its name"
		onAccepted: root.save()
		Keys.onEscapePressed: { root.open = false; button.forceActiveFocus() }
	}
	Row {
		id: ways
		visible: root.open
		anchors { left: field.right; leftMargin: 8; top: field.top }
		spacing: 8
		Button { text: root.again ? "Replace" : "Save"; main: true; enabled: root.name !== "" && !root.taken; onTapped: root.save() }
		Button { text: "Cancel"; onTapped: { root.open = false; button.forceActiveFocus() } }
	}
	Label {
		id: hint
		visible: root.open && text !== ""
		x: 16; y: field.y + field.height + 8
		width: parent.width - 32
		wrapMode: Text.WordWrap
		font.pixelSize: Look.small
		color: root.taken || OwnLooks.typo ? Look.bad : Look.text2
		text: OwnLooks.typo ? "Your looks.json has a mistake in it, so nothing can be saved there yet" : root.taken ? "This one came with the desktop, choose another name" : root.again ? "You have one by that name, it will be replaced" : ""
	}
}
