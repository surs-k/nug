pragma Singleton

// The light behind a laptop's screen. A computer without one never shows it.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root
	property bool there: false
	property real level: 1
	readonly property string icon: level < 0.34 ? "brightness_low" : level < 0.67 ? "brightness_medium" : "brightness_high"

	function set(v) {
		level = Math.max(0.02, Math.min(1, v))
		if (!write.running) write.exec(["brightnessctl", "-q", "-e4", "-n2", "-c", "backlight", "set", Math.round(level * 100) + "%"])
		else later.restart()
	}
	function step(n) { if (there) { set(Math.round(level * 20 + n) / 20); Ui.tell("Level", { what: "light" }) } }
	Process { id: write }
	Timer { id: later; interval: 40; onTriggered: root.set(root.level) }

	// something else may have changed it: look again each time you open Home
	Connections { target: Ui; function onOpenChanged() { if (Ui.open === "Home" && root.there) read.running = true } }
	Process {
		id: read
		running: true
		command: ["sh", "-c", "command -v brightnessctl >/dev/null && brightnessctl -m -e4 -c backlight 2>/dev/null"]
		stdout: StdioCollector { onStreamFinished: { const p = parseInt(text.split(",")[3]); if (!isNaN(p) && !write.running) { root.level = p / 100; root.there = true } } }
	}
}
