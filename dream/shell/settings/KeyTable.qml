// Every key, in groups. Find one by its words or by the keys themselves.

import QtQuick
import Quickshell
import qs.core
import qs.parts

Column {
	id: root
	spacing: 24
	property string takes: ""              // the one that waits for new keys
	property int slot: 0                   // which of its keys; one more than it has is a new one
	readonly property string asked: Apps.clean(field.text.trim())
	readonly property var found: KeyList.all.filter(k => asked === "" || k.name !== "" && (Apps.fit(k.name, asked) >= 50 || k.keys.some(c => Apps.clean(KeyList.pretty(c, k.series).join(" ")).includes(asked.replace(/\s*\+\s*/g, " ")))))

	function begin(id, at) { takes = ""; slot = at; takes = id }
	function end() { const id = takes; takes = ""; lineOf(id)?.rest() }
	function save(id, keys) { const k = KeyList.find(id); if (k.own) KeyList.change(k.at, { keys: keys }); else KeyList.keysOf(id, keys) }
	// a button of the mouse comes beside the keys, and new keys leave the button: each takes only the place of its own kind
	function put(id, combo) {
		const was = [...KeyList.find(id).keys], keys = was.filter((c, i) => i === slot || KeyList.normal(c) !== KeyList.normal(combo))
		const beside = slot < was.length && KeyList.button(was[slot]) !== KeyList.button(combo)
		keys[beside ? keys.length : Math.min(slot, keys.length)] = combo
		end(); save(id, beside ? keys.filter((c, i) => i === keys.length - 1 || KeyList.normal(c) !== KeyList.normal(combo)) : keys)
	}
	function drop(id, at) { end(); save(id, KeyList.find(id).keys.filter((c, i) => i !== at)) }
	function edit(at) { form.at = at; form.active = true }
	function lineOf(id) { for (let i = 0; i < groups.count; i++) { const l = groups.itemAt(i)?.line(id); if (l) return l } return null }

	Flow {
		width: parent.width
		spacing: 8
		Field { id: field; width: Math.max(200, parent.width - more.width - 8 - (all.visible ? all.width + 8 : 0)); height: Look.target; icon: "search"; hint: "Find a key, such as “close” or “Super Q”"; Keys.onEscapePressed: e => { if (text) text = ""; else e.accepted = false } }
		Button { id: all; visible: Settings.changed("keys"); text: "Put all back"; onTapped: { Way.leave(all); KeyList.resetAll() } }
		Button { id: more; icon: "add"; text: "A key of your own"; onTapped: root.edit(-1) }
	}
	Repeater {
		id: groups
		model: ScriptModel { values: [...KeyList.groups] }
		Column {
			id: group
			required property string modelData
			readonly property var ids: root.found.filter(k => k.group === modelData).map(k => k.id)
			function line(id) { for (let i = 0; i < lines.count; i++) if (lines.itemAt(i)?.modelData === id) return lines.itemAt(i); return null }
			visible: ids.length > 0
			width: root.width
			spacing: 8
			Label { width: parent.width; text: group.modelData; font.weight: Font.Medium; color: Look.text2 }
			Rectangle {
				width: parent.width
				height: rows.implicitHeight
				radius: Look.roundCard
				color: Look.card
				Column {
					id: rows
					width: parent.width
					Repeater { id: lines; model: ScriptModel { values: group.ids } KeyLine { table: root } }
				}
			}
		}
	}
	Label { visible: root.found.length === 0; width: parent.width; text: "No key by that name"; color: Look.text2 }

	Loader {
		id: form
		property int at: -1
		active: false
		parent: root.Window.contentItem
		anchors.fill: parent
		z: 800
		sourceComponent: KeyForm { at: form.at; onGone: { form.active = false; more.forceActiveFocus() } }
	}
}
