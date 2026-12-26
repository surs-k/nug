// Tells Hyprland which of the keys the shell itself answers, and the touchpad's fingers.

import QtQuick
import Quickshell
import Quickshell.Hyprland

Variants {
	id: root
	// a tap on Super alone only reports that you let go, so it has a name of its own
	model: {
		const mine = KeyList.all.filter(k => /^(open|do) /.test(k.does)), lone = /^(SUPER|ALT|CTRL)$/
		return [...new Set(mine.filter(k => k.keys.some(c => !lone.test(c))).map(k => k.does).concat(mine.filter(k => k.keys.some(c => lone.test(c))).map(k => "tap " + k.does)).concat(["do island.down", "do island.up"]))]
	}
	GlobalShortcut {
		required property string modelData
		readonly property bool tap: modelData.startsWith("tap ")
		readonly property string does: tap ? modelData.slice(4) : modelData
		readonly property string what: does.slice(does.indexOf(" ") + 1).trim()
		appid: "dream"
		name: modelData.replace(/ /g, ".")
		onPressed: if (!tap) go()
		onReleased: if (tap) go()
		function go() { if (Sky.takes(does, tap)) return; if (does.startsWith("open ")) { const p = what.split("."); Ui.toggle(p[0], p[1]) } else KeyList.act(what) }
	}
}
