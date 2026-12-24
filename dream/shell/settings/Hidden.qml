// The programs the launcher leaves out, and a way to leave out another one.

import QtQuick
import Quickshell
import qs.core
import qs.parts

Column {
	id: root
	readonly property var ids: Settings.launcher.hidden ?? []
	readonly property var gone: ids.map(id => Programs.choices.find(c => c.id === id) ?? { id: id, text: id, picture: "none" })
	function keep(list) { Settings.set("launcher.hidden", list) }

	Repeater {
		model: ScriptModel { values: root.gone; objectProp: "id" }
		Strip {
			required property var modelData
			title: modelData.text
			picture: modelData.picture
			Button { id: back; text: "Show again"; onTapped: { Way.leave(back); root.keep(root.ids.filter(i => i !== parent.parent.modelData.id)) } }
		}
	}
	Strip {
		title: root.gone.length ? "Hide another one" : "Nothing is hidden"
		about: root.gone.length ? "" : "A program you hide is not in the launcher any more. It stays installed."
		Choose {
			words: "Hide a program"
			options: Programs.choices.filter(c => !root.ids.includes(c.id)).map(c => ({ value: c.id, text: c.text, picture: c.picture }))
			onPicked: id => root.keep(root.ids.concat([id]))
		}
	}
}
