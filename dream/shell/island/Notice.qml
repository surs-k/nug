// A notification in the island: who it is from, what it says, what you can do.
// A click opens it, the cross or the middle button throws it away. Rest on the
// words to read all of them; while the pointer is here it does not go away.
// It never takes the keyboard. Super+N opens the list, which works with keys.

import QtQuick
import Quickshell.Widgets
import qs.core
import qs.parts

Item {
	id: root
	required property var island
	readonly property bool time: true
	property var note: null                // stays the old one while it fades out
	property bool whole: false             // all the words, not only the first lines
	readonly property bool loud: note?.critical ?? false
	readonly property var acts: (note?.actions ?? []).slice(0, 3)

	implicitWidth: Math.min(460, island.most)
	implicitHeight: island.restTall + 4 + body.implicitHeight + Look.pad

	// ---- from one to the next ---------------------------------------------------
	Component.onCompleted: note = Notices.now
	Component.onDestruction: Notices.held = false
	Connections {
		target: Notices
		function onNowChanged() { if (Notices.now && Notices.now !== root.note) swap.restart() }
	}
	SequentialAnimation {
		id: swap
		NumberAnimation { target: body; property: "opacity"; to: 0; duration: Look.quick * 0.8 }
		ScriptAction { script: { root.whole = false; root.note = Notices.now ?? root.note; fresh.restart() } }
		NumberAnimation { target: body; property: "opacity"; to: 1; duration: Look.quick * 1.4 }
	}

	// ---- the pointer --------------------------------------------------------------
	// one that comes out under a pointer that just lies there does not wait for it
	HoverHandler {
		id: over
		property bool used: false
		property point was
		onHoveredChanged: { was = point.scenePosition; if (!hovered) used = false; if (hovered) shrink.stop(); else shrink.restart() }
		onPointChanged: { const p = point.scenePosition; if (hovered && !used && Math.abs(p.x - was.x) + Math.abs(p.y - was.y) > 3) used = true }
		onUsedChanged: Notices.held = used
	}
	Timer { id: shrink; interval: 300; onTriggered: root.whole = false }
	Timer { running: reading.containsMouse && over.used && !root.whole && (title.truncated || text.truncated); interval: 450; onTriggered: root.whole = true }
	MouseArea { width: parent.width; height: root.island.restTall; onClicked: Ui.show("Home", "", root.island.modelData) }          // the time, as always
	MouseArea {
		id: reading
		y: root.island.restTall
		width: parent.width
		height: (acts.visible ? body.y + acts.y - 4 : parent.height) - y
		hoverEnabled: true
		cursorShape: Qt.PointingHandCursor
		acceptedButtons: Qt.LeftButton | Qt.MiddleButton
		onClicked: e => { if (e.button === Qt.MiddleButton) Notices.close(root.note); else Notices.open(root.note) }
	}

	IconButton {
		anchors { right: parent.right; rightMargin: 6 }
		y: Math.round((root.island.restTall - height) / 2) + 2
		width: 28; height: 28; size: 18
		icon: "close"
		color: Look.text2
		opacity: over.hovered || (root.note?.stays ?? false) ? 1 : 0
		Behavior on opacity { NumberAnimation { duration: Look.quick } }
		onTapped: Notices.close(root.note)
		Accessible.name: "Close"
	}

	Item {
		id: body
		x: Look.pad + 4
		y: root.island.restTall + 4
		width: parent.width - 2 * x
		implicitHeight: Math.max(40, words.implicitHeight, picture.visible ? picture.y + picture.height : 0)

		NoteIcon { id: face; note: root.note; size: 36 }

		Column {
			id: words
			anchors { left: face.right; leftMargin: 12; right: picture.visible ? picture.left : parent.right; rightMargin: picture.visible ? 12 : 0 }
			Item {
				width: parent.width
				height: who.implicitHeight + 1
				Label { id: who; width: Math.min(implicitWidth, parent.width - when.implicitWidth - (more.visible ? more.width : 0) - 8); text: root.note?.name ?? ""; color: Look.text2; font.pixelSize: Look.small }
				Label { id: when; anchors.left: who.right; text: (root.loud ? "  ·  Urgent" : "") + "  ·  " + (root.note ? Notices.ago(root.note.at) : ""); color: Look.text3; font.pixelSize: Look.small; even: true }
			}
			Label { id: title; width: parent.width; text: root.note?.title ?? ""; strong: true; wrapMode: Text.Wrap; maximumLineCount: root.whole ? 12 : 2 }
			Scroll {
				visible: text.text !== ""
				width: parent.width
				most: Math.max(120, root.island.tallest - 160)
				Label { id: text; width: parent.width; topPadding: 1; text: root.note?.text ?? ""; color: Look.text2; wrapMode: Text.Wrap; maximumLineCount: root.whole ? 500 : 4 }
			}
			Item {
				visible: (root.note?.part ?? -1) >= 0
				width: parent.width
				height: 16
				Rectangle {
					y: 8; width: parent.width; height: 4; radius: Look.round === 0 ? 0 : 2; color: Look.track
					Rectangle { width: Math.max(parent.height, parent.width * (root.note?.part ?? 0)); height: parent.height; radius: parent.radius; color: Look.accent }
				}
			}
			Flow {                            // long words get a line of their own
				id: acts
				visible: root.acts.length > 0
				width: parent.width
				topPadding: 10
				spacing: 8
				Repeater {
					model: root.acts
					Button {
						required property var modelData
						height: 32
						width: Math.min(implicitWidth, words.width)
						text: modelData.text
						onTapped: Notices.act(root.note, modelData)
					}
				}
			}
		}

		Thumb { id: picture; visible: (root.note?.picture ?? "") !== ""; anchors.right: parent.right; y: 2; width: 56; height: 56; source: root.note?.picture ?? "" }

		Tap {
			id: more
			visible: Notices.more > 0
			anchors { right: words.right; rightMargin: -8 }
			y: Math.round((who.implicitHeight - height) / 2)
			width: count.implicitWidth + 30
			height: 28
			round: Look.round === 0 ? 0 : 999
			onTapped: Ui.show("Home", "notices", root.island.modelData)
			Accessible.name: count.text
			Label { id: count; x: 10; height: parent.height; text: Notices.more + " more"; font.pixelSize: Look.small; font.weight: Font.Medium; even: true }
			Icon { anchors { right: parent.right; rightMargin: 4 } height: parent.height; name: "chevron_right"; size: 16; color: Look.text2 }
		}
	}

	// what appears under your pointer by itself must not be pressed by accident
	Timer { id: fresh; running: true; interval: 350 }
	MouseArea { anchors.fill: parent; z: 9; visible: fresh.running; acceptedButtons: Qt.AllButtons }
}
