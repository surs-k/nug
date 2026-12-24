// One program on its way out. First its windows are closed, as if you did it, so it
// can still save or ask. One that stays without a window is asked to end. What does
// not react is said, and only you decide to end that by force.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Scope {
	id: root
	required property var line             // as Running knows it
	property string step: "closing"        // closing, ending, asking, stuck, forcing
	readonly property string words: ({ closing: "Closing…", ending: "Ending…", forcing: "Ending…", asking: "Still open. It may be asking you something.", stuck: "Does not react. What is not saved in it is lost." })[step] ?? ""
	property int age: 0                    // of this step, in ms
	property int bare: 0                   // how long it has had no window
	property var heard: []                 // how it slept lately
	readonly property var first: line.wins.map(w => w.address)
	signal over(bool gone)

	function to(s) { step = s; age = 0; heard = [] }
	function windows() { return [...Hyprland.toplevels.values].filter(w => first.includes(w.address) || line.pids.includes(w.lastIpcObject?.pid)) }
	function close() { for (const w of line.wins) w.wayland?.close() }
	function send(how) { hand.exec(["gawk", "-f", Quickshell.shellDir + "/computer/end.awk", how, line.pid, line.born, line.others.join(",")]) }
	function end() { send("term"); to("ending") }
	function force() { send("kill"); to("forcing") }

	Component.onCompleted: if (line.wins.length) close(); else end()

	Process { id: hand }
	Process {
		running: true
		command: ["gawk", "-f", Quickshell.shellDir + "/computer/end.awk", "watch", root.line.pid, root.line.born]
		stdout: SplitParser { onRead: w => { root.heard = [...root.heard, w].slice(-10) } }
		onExited: code => root.over(code === 0)
	}
	Timer {
		interval: 250; running: true; repeat: true
		onTriggered: {
			root.age += 250
			if (root.age % 500 === 0) Hyprland.refreshToplevels()
			const w = root.windows(), s = root.step, idle = root.heard.length > 7 && root.heard.filter(h => h === "idle").length >= root.heard.length * 0.7
			root.bare = w.length ? 0 : root.bare + 250
			const asks = w.some(x => !root.first.includes(x.address))                    // it opened a window of its own: a question
			if (s === "closing" || s === "asking" || s === "stuck") {
				if (root.line.wins.length && root.bare >= 1200) return root.end()
				if (s === "closing" && (asks && root.age >= 500 || idle && root.age >= 2500)) return root.to("asking")
				if (s === "closing" && root.age >= 5000) return root.to("stuck")
				if (s === "asking" && !asks && root.asked || s === "asking" && root.age > 30000) return root.over(false)      // you answered, and it stays
				if (s === "asking") root.asked = asks
			} else if (root.age >= (s === "ending" ? 5000 : 3000)) root.to("stuck")
		}
	}
	property bool asked: false
}
