pragma Singleton

// The files behind your settings: opening them, and starting again with a copy kept.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core

Singleton {
	id: root
	readonly property string mine: Settings.dir + "/settings.json"
	property string kept: ""               // the name of the copy made last

	// in the editor you chose; else in the one this computer has for text
	function open(path) { ask.path = path; if (Settings.apps.editor) start(Settings.apps.editor, path); else ask.running = true }
	function start(line, path) { beside.restart(); Apps.run(["sh", "-c", line + ' "$1"', "sh", path], "editor") }
	// this window floats, so it would lie on the text: once the editor is there the two stand side by side
	Timer { id: beside; interval: 6000 }
	Connections {
		target: Hyprland
		enabled: beside.running
		function onRawEvent(e) { if (e.name === "openwindow") { beside.stop(); Hypr.run('hl.dsp.window.float({ action = "disable", window = "title:^Settings$" })') } }
	}
	readonly property bool known: Programs.all.length > 0     // the list is read when somebody first asks for it
	onKnownChanged: if (known && ask.path) ask.running = true
	Process {
		id: ask
		property string path
		command: ["xdg-mime", "query", "default", "text/plain"]
		stdout: StdioCollector {
			onStreamFinished: {
				if (!root.known) return
				const id = text.trim().replace(/\.desktop$/, "")
				const it = Programs.all.find(a => a.id === id) ?? Programs.all.find(a => [...a.categories].includes("TextEditor"))
				if (it) root.start(Programs.line(it), ask.path)
				else Ui.tell("Word", { icon: "edit_off", text: "No program for text is installed" }, 3000)
				ask.path = ""
			}
		}
	}
	function folder() {
		const own = 'command -v "${2%% *}" >/dev/null && exec sh -c "$2 \"\$1\"" sh "$1"; exec xdg-open "$1"'
		Apps.run(["sh", "-c", own, "sh", Settings.dir, Settings.apps.files], "files")
	}

	// everything as it came; the file you had stays beside it under another name
	function fresh() {
		kept = "settings before " + Qt.formatDateTime(new Date(), "yyyy-MM-dd HH.mm.ss") + ".json"
		copy.exec(["cp", "--", mine, Settings.dir + "/" + kept])
	}
	Process {
		id: copy
		onExited: code => {
			// no copy, as on a full disk: then nothing is thrown away either
			if (code !== 0 && (Settings.typo || Object.keys(Settings.mine).length)) { root.kept = ""; Ui.tell("Word", { icon: "error", text: "Your settings could not be copied", more: "Nothing was changed", tone: "bad" }, 5000); return }
			Settings.typo = false
			Settings.mine = {}
			Settings.reset("look.name")        // saves
		}
	}
}
