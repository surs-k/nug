pragma Singleton

// The small modes you switch in Home: night light, stay awake, game mode, quiet.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	// ---- quiet: notifications wait in the list ------------------------------
	readonly property bool quiet: Settings.notifications.quiet
	function setQuiet(on) { Settings.set("notifications.quiet", on) }

	// ---- night light: warmer colours, by hand or between two times ----------
	readonly property bool night: Settings.night.on || (Settings.night.auto && isNight)
	readonly property bool isNight: {
		const m = t => { const p = String(t).split(":"); return Number(p[0]) * 60 + Number(p[1] ?? 0) }
		const now = clock.hours * 60 + clock.minutes, a = m(Settings.night.from), b = m(Settings.night.to)
		return a <= b ? now >= a && now < b : now >= a || now < b
	}
	function setNight(on) { if (Settings.night.auto && !on) Settings.set("night.auto", false); Settings.set("night.on", on) }
	SystemClock { id: clock; enabled: Settings.night.auto; precision: SystemClock.Minutes }
	Process { running: root.night; command: ["hyprsunset", "-t", String(Settings.night.warmth)] }

	// ---- stay awake: no lock and no dark screen while it is on ---------------
	property bool awake: false
	Process { running: root.awake; command: ["systemd-inhibit", "--what=idle", "--who=Dream", "--why=You asked to stay awake", "--mode=block", "sleep", "infinity"] }

	// hypridle reads the minutes only when it starts, so a change starts it again
	readonly property string away: JSON.stringify(Settings.away)
	property string told: ""
	Connections { target: Settings; function onSaved() { if (root.told === root.away) return; root.told = root.away; if (!Session.stage) Quickshell.execDetached(["systemctl", "--user", "try-restart", "dream-idle.service"]) } }

	// ---- game mode: no motion, no blur, nothing pops up -----------------------
	property bool game: false
	Component.onCompleted: { told = away; Hypr.run("function() if dream then dream.play(false) end end") }
	function setGame(on) { game = on; Hypr.look(on); Ui.tell("Word", { icon: "sports_esports", text: on ? "Game mode on" : "Game mode off" }) }
}
