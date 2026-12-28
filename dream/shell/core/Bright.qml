pragma Singleton

// How bright the screens are: a laptop's own through brightnessctl, monitors on a cable
// through ddcutil, which asks the monitor itself. A computer with neither never shows it.
// It can follow the day, bright at noon and dim at night: a monitor is told something a
// few dozen times a day, and in between nothing runs.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Singleton {
	id: root
	property bool panel: false             // a laptop's own screen
	property var cables: []                // the monitors: [{ name: "DP-3", bus: 7, now: 40, most: 100 }]
	readonly property bool there: panel || cables.length > 0
	property real level: 1                 // 0 to 1
	property bool ours: false              // false until it is changed here: what somebody else set stays
	readonly property real least: panel ? 0.02 : 0
	readonly property string icon: level < 0.34 ? "brightness_low" : level < 0.67 ? "brightness_medium" : "brightness_high"
	function within(v) { return Math.max(least, Math.min(1, v)) }

	function set(v) {
		ramp.stop(); back.stop()
		ours = true
		level = within(v)
		if (clocked) { hand = 0; hand = level - due(); when = Date.now() }
	}
	function step(n) { if (there) { set(Math.round(level * 20 + n) / 20); Ui.tell("Level", { what: "light" }) } }

	// ---- it follows the day ----------------------------------------------------------
	readonly property bool clocked: there && (Settings.light.clock ?? !panel)
	readonly property var day: [[0, 0], [7, 0.14], [9, 0.57], [12, 1], [16, 0.71], [19, 0.14], [21, 0], [24, 0]]     // the hour, and how much of a noon it is
	property real hand: 0                  // how far you set it from what the clock says; gone after three hours
	property real when: 0
	function noon(h) { const i = Math.max(1, day.findIndex(d => d[0] >= h)), [a, x] = day[i - 1], [b, y] = day[i]; return x + (y - x) * (h - a) / (b - a) }
	function due() {
		const d = new Date(), s = noon(d.getHours() + d.getMinutes() / 60), l = Settings.light
		return within(night + (l.noon - night) * s + hand * Math.max(0, 1 - (Date.now() - when) / 108e5))
	}
	readonly property real night: Settings.light.night ?? (panel ? 0.35 : 0)          // a laptop's own screen is nearly black long before its zero
	// in small steps, so a monitor that writes each one down has little to write
	function follow() {
		if (!clocked || idle.isIdle || back.running) return
		const to = within(Math.round(due() * 20) / 20)
		if (ours && Math.abs(to - level) < 0.045) return
		ours = true
		if (Math.abs(to - level) < 0.07) { level = to; return }
		ramp.to = to; ramp.restart()
	}
	NumberAnimation { id: ramp; target: root; property: "level"; duration: 1600; easing.type: Easing.InOutQuad }
	onClockedChanged: { hand = 0; follow() }
	SystemClock { enabled: root.clocked; precision: SystemClock.Minutes; onDateChanged: root.follow() }
	IdleMonitor { id: idle; enabled: root.clocked; timeout: 300; respectInhibitors: true; onIsIdleChanged: if (!isIdle) root.follow() }          // a dark screen is left alone
	// the settings for noon and night show themselves for a moment while you move them
	function peek(v) { if (!clocked) return; ramp.stop(); hand = 0; ours = true; level = within(v); back.restart() }
	Timer { id: back; interval: 2500; onTriggered: root.follow() }

	// ---- a laptop's own screen --------------------------------------------------------
	property bool told: false              // the number comes from the screen, so it need not go back there
	onLevelChanged: if (panel && ours && !told) light()
	function light() {
		if (!write.running) write.exec(["brightnessctl", "-q", "-e4", "-n2", "-c", "backlight", "set", Math.round(level * 100) + "%"])
		else later.restart()
	}
	Process { id: write }
	Timer { id: later; interval: 40; onTriggered: root.light() }
	// something else may have changed it: look again each time you open Home
	Connections { target: Ui; function onOpenChanged() { if (Ui.open === "Home" && root.panel) read.running = true } }
	Process {
		id: read
		running: true
		command: ["sh", "-c", "command -v brightnessctl >/dev/null && brightnessctl -m -e4 -c backlight 2>/dev/null"]
		stdout: StdioCollector { onStreamFinished: { const p = parseInt(text.split(",")[3]); if (!isNaN(p) && !write.running && !ramp.running) { root.told = true; root.level = p / 100; root.told = false; root.panel = true } } }
	}

	// ---- monitors on a cable ------------------------------------------------------------
	// Asked who they are once after the start, and again when a screen comes or goes. That
	// list also names each monitor's serial number: only the plug and the wire are let through
	Timer { id: soon; interval: 6000; running: true; onTriggered: if (find.running) restart(); else find.running = true }
	property int tries: 0                  // one that is still waking up says nothing: it keeps its place and is asked again
	// also when not one of them was found: a computer that goes to sleep right then is refused by all
	function silent(names, found) { return names.some(n => !/^(eDP|LVDS|DSI|HEADLESS|SUNSHINE)/.test(n) && !found.some(m => m.name === n)) }
	Connections { target: Quickshell; function onScreensChanged() { root.tries = 0; soon.interval = 6000; soon.restart() } }
	// one that stayed dark all that time is asked once more when somebody comes back to it
	property bool missing: false
	IdleMonitor { enabled: root.missing; timeout: 120; onIsIdleChanged: if (!isIdle && root.missing) { root.tries = 3; soon.interval = 6000; soon.restart() } }
	Process {
		id: find
		command: ["sh", "-c", `command -v ddcutil > /dev/null || exit 0
			timeout 20 ddcutil detect --terse 2> /dev/null | awk '/^[^ ]/ { good = /^Display/; bus = "" } /I2C bus:/ { bus = $NF; sub(/.*-/, "", bus) } /DRM.connector:/ { sub(/^card[0-9]+-/, "", $NF); if (good && bus != "") print $NF, bus }' |
			while read -r name bus; do echo "$name $bus $(timeout 5 ddcutil getvcp 10 --terse --bus "$bus" --skip-ddc-checks 2> /dev/null)"; done`]
		stdout: StdioCollector {
			onStreamFinished: {
				const l = text.split("\n").map(s => /^([\w-]+) (\d+) VCP 10 C (\d+) (\d+)/.exec(s)).filter(m => m && Number(m[4]) > 0).map(m => ({ name: m[1], bus: Number(m[2]), now: Number(m[3]), most: Number(m[4]) }))
				if (l.length && !root.ours && !root.panel) root.level = l[0].now / l[0].most
				const names = Quickshell.screens.map(s => s.name), kept = root.cables.filter(c => names.includes(c.name) && !l.some(m => m.name === c.name))
				root.cables = [...l, ...kept]
				root.missing = root.silent(names, l)
				if (root.missing && root.tries < 4 && !soon.running) { root.tries++; soon.interval = 15000 * root.tries; soon.restart() }
				root.follow()
			}
		}
	}
	Variants {
		model: root.cables
		Scope {
			id: cable
			required property var modelData
			// monitors differ: one can always be a little brighter than the others
			readonly property int want: Math.round(root.within(root.level + (Settings.light.beside[modelData.name] ?? 0)) * modelData.most)
			property int has: modelData.now
			property int sent: 0
			property int failed: 0
			onWantChanged: { failed = 0; go() }
			Component.onCompleted: go()
			function go() {
				if (!root.ours || tell.running || want === has) return
				sent = want
				tell.exec(["ddcutil", "setvcp", "10", String(sent), "--bus", String(modelData.bus), "--noverify", "--skip-ddc-checks"])
			}
			Process {
				id: tell
				// one that just woke up may not answer yet
				onExited: code => { if (code === 0) { cable.has = cable.sent; cable.go() } else if (++cable.failed < 4) again.restart() }
			}
			Timer { id: again; interval: 1500; onTriggered: cable.go() }
			Connections { target: root; function onOursChanged() { cable.go() } }
		}
	}
}
