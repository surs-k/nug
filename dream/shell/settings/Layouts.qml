pragma Singleton

// The keyboard layouts the computer knows, and whether it has a touchpad or a
// drawing tablet.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

Singleton {
	id: root
	property var known: []
	property string computers: ""          // what "from this computer" gives
	property bool touchpad: false
	property bool pen: false
	property bool decoKeys: false          // one with the eight keys of the XP-Pen Deco 01 V3
	readonly property var list: [{ value: "auto", text: "From this computer" + (computers ? ": " + computers : "") }].concat(known)
	readonly property string now: Settings.input.layout === "auto" ? "auto" : Settings.input.layout + (Settings.input.variant && Settings.input.variant !== "auto" ? " " + Settings.input.variant : "")

	function set(v) {
		const p = v.split(" ")
		Settings.set("input.variant", v === "auto" ? "auto" : p[1] ?? "")
		Settings.set("input.layout", p[0])     // both are saved, and used, in one go
	}

	Process {
		running: true
		command: ["cat", "/usr/share/X11/xkb/rules/evdev.lst"]
		stdout: StdioCollector {
			onStreamFinished: {
				let part = ""
				const out = []
				for (const line of text.split("\n")) {
					if (line.startsWith("!")) { part = line.slice(1).trim(); continue }
					const m = /^\s+(\S+)\s+(.*)$/.exec(line)
					if (!m) continue
					if (part === "layout" && m[1] !== "custom") out.push({ value: m[1], text: m[2] })
					else if (part === "variant") { const v = /^(\S+): (.*)$/.exec(m[2]); if (v) out.push({ value: v[1] + " " + m[1], text: v[2] }) }
				}
				root.known = out.sort((a, b) => a.text.localeCompare(b.text))
			}
		}
	}
	Process {
		running: true
		command: ["sh", "-c", 'grep -hE "XkbLayout|XkbVariant" /etc/X11/xorg.conf.d/00-keyboard.conf 2>/dev/null; grep -ciE "^N: Name=.*(touchpad|trackpad)" /proc/bus/input/devices']
		stdout: StdioCollector {
			onStreamFinished: {
				const l = /XkbLayout"\s+"([^"]*)"/.exec(text)?.[1] ?? "us", v = /XkbVariant"\s+"([^"]*)"/.exec(text)?.[1] ?? ""
				root.from = v ? l + " " + v : l
				root.touchpad = parseInt(text.trim().split("\n").pop()) > 0
			}
		}
	}
	// a tablet comes and goes, so it is asked for as long as you look at the page
	Process {
		id: pens
		command: ["hyprctl", "devices", "-j"]
		stdout: StdioCollector { onStreamFinished: { let l = []; try { l = JSON.parse(text).tablets } catch (e) {} root.pen = l.length > 0; root.decoKeys = l.some(t => /^(ugtablet|xppen)-deco-01-v3/.test(t.name)) } }
	}
	Timer { running: Ui.settings && Ui.settingsPage === "input"; interval: 2000; repeat: true; triggeredOnStart: true; onTriggered: pens.running = true }
	property string from: ""
	onKnownChanged: name()
	onFromChanged: name()
	function name() { computers = known.find(k => k.value === from)?.text ?? "" }
}
