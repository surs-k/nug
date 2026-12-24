pragma Singleton

// Locking, sleeping and leaving. Programs can ask to wait, such as an update
// that is running; then the Power view names them before anything happens.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root
	readonly property bool stage: Quickshell.env("DREAM_STAGE") !== null && Quickshell.env("DREAM_STAGE") !== ""

	function lock() { go(["dream", "lock"]) }
	function sleep() { go(["systemctl", "suspend"]) }
	function logout() { go(["dream", "logout"]) }
	function restart() { go(["systemctl", "reboot"]) }
	function off() { go(["systemctl", "poweroff"]) }
	// in a test stage it only says what it would do
	function go(command) { Ui.close(); if (stage) console.log("would run:", command.join(" ")); else Quickshell.execDetached(command) }

	// who asks to wait: [{ who, why }]. Ask again with look() when you open something that needs it.
	property var waiting: []
	readonly property bool updating: waiting.some(w => w.updates)      // the system is being changed right now
	property bool known: false             // the answer is there
	function look() { known = false; ask.running = true }
	Process {
		id: ask
		// pacman keeps its lock file while it installs. One left over from a crash looks the
		// same, so the words say how sure it is. In a test stage it is a file of the stage.
		command: ["sh", "-c", 'systemd-inhibit --list --json=short; echo; [ -e "$1" ] && { pgrep -x "pacman|yay|paru|pamac.*|packagekitd" > /dev/null && echo busy || echo maybe; }', "dream", root.stage ? Settings.state + "/db.lck" : "/var/lib/pacman/db.lck"]
		stdout: StdioCollector {
			onStreamFinished: {
				const [list, busy] = text.split("\n\n"), out = []
				if (busy) out.push({ who: "Updates", why: /busy/.test(busy) ? "The system is being updated. Stopping now can break it." : "An update began and has not said it is done.", updates: true })
				try { for (const i of JSON.parse(list || "[]")) if (i.mode === "block" && /shutdown/.test(i.what)) out.push({ who: i.who, why: i.why, updates: false }) } catch (e) {}
				root.waiting = out
				root.known = true
			}
		}
	}
}
