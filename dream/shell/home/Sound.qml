// Sound: where it plays, which microphone listens, and how loud each program is
// that plays right now.

import QtQuick
import Quickshell
import qs.core
import qs.parts

Column {
	id: root
	Keys.onPressed: e => Arrows.go(e, root)
	spacing: 4
	readonly property real room: (Window.height || 700) - 42 - 20 - 44
	readonly property var programs: Sound.programs()
	readonly property var listeners: Sound.listeners()

	PageHead { title: "Sound"; onBack: Ui.page = "" }
	Fact { visible: !Sound.there; icon: "volume_off"; title: Sound.outs.length ? "No sound yet" : "No sound"; about: Sound.outs.length ? "Choose where it plays." : "No loudspeaker or headphones found. Plug some in." }
	Scroll {
		id: view
		width: parent.width
		most: Math.max(240, Math.min(620, root.room))

		LevelRow {
			visible: Sound.there
			focus: true
			icon: Sound.icon; value: Sound.level; off: Sound.muted; to: Sound.top; mark: Sound.mark
			tip: Sound.muted ? "Sound on" : "Mute"
			wheels: !view.interactive
			onMoved: v => Sound.set(v)
			onIconTapped: Sound.mute()
		}
		Choice { all: Sound.outs; now: Sound.out }

		Heading { visible: Sound.mics.length > 0; text: "Microphone" + (root.listeners.length ? ", in use by " + root.listeners.map(p => p.name).join(", ") : "") }
		LevelRow {
			visible: Sound.mic?.audio != null
			icon: Sound.micMuted ? "mic_off" : "mic"; value: Sound.micLevel; off: Sound.micMuted
			tip: Sound.micMuted ? "Microphone on" : "Microphone off"
			wheels: !view.interactive
			onMoved: v => Sound.setMic(v)
			onIconTapped: Sound.flipMic()
		}
		Choice { all: Sound.mics; now: Sound.mic }

		Heading { text: "Programs" }
		Repeater {
			model: ScriptModel { values: root.programs.map(p => p.key) }
			LevelRow {
				required property string modelData
				readonly property var p: root.programs.find(p => p.key === modelData) ?? { name: "", icon: "", nodes: [] }
				readonly property bool still: Sound.silent(p)
				picture: p.icon
				name: p.name
				value: Sound.loud(p); off: still; to: value > 1.005 ? 1.5 : 1; mark: to > 1 ? 1 : NaN
				tip: still ? "Sound on" : "Mute"
				wheels: !view.interactive
				onMoved: v => Sound.setLoud(p, v)
				onIconTapped: Sound.hush(p, !still)
			}
		}
		Label { visible: root.programs.length === 0; width: parent.width; height: 36; leftPadding: 12; text: "Nothing plays right now"; color: Look.text2 }
	}

	// which one of several; with one there is nothing to choose, so it only says its name
	component Choice: Column {
		id: choice
		property var all: []
		property var now
		width: parent?.width ?? 300
		Repeater {
			model: ScriptModel { values: choice.all.length > 1 ? choice.all : [] }
			ListRow {
				id: row
				required property var modelData
				icon: modelData ? Sound.glyph(modelData) : ""
				title: Sound.name(modelData)
				strong: modelData === choice.now
				iconColor: strong ? Look.accentText : Look.text2
				onTapped: Sound.choose(modelData)
				Icon { visible: row.strong; width: 32; name: "check"; color: Look.accentText; anchors.verticalCenter: parent.verticalCenter }
			}
		}
		Label { visible: choice.all.length === 1; width: parent.width; leftPadding: 44; bottomPadding: 8; text: Sound.name(choice.all[0]); color: Look.text2; font.pixelSize: Look.small }
	}
}
