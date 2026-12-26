pragma Singleton

// Mullvad: whether it protects you, where it comes out, and choosing another place.
// The program's own command tells us each change; nothing is asked over and over.
// It also reports addresses, servers and settings: those are dropped right here.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	property bool there: false             // Mullvad is installed
	property string state: ""              // connected, connecting, disconnecting, disconnected, error; "" is not running
	property string city: ""
	property string country: ""
	property bool blocked: false           // Mullvad is set to let nothing out while it is off
	property string cause: ""              // why it failed, in Mullvad's word
	property bool signedOut: false
	readonly property bool on: state === "connected"
	readonly property bool busy: state === "connecting" || state === "disconnecting"
	readonly property bool blocks: state === "error" || (blocked && state === "disconnected")          // nothing gets out right now
	readonly property string icon: on ? "shield_lock" : blocks ? "gpp_bad" : "shield"
	readonly property string words: on ? city || "Protected" : state === "connecting" ? "Connecting…" : state === "disconnecting" ? "Disconnecting…"
		: blocks ? "Traffic blocked" : state === "" ? "Not running" : "Off"
	readonly property string why: signedOut || /^auth|account|wireguard_key/.test(cause) ? "Mullvad is not signed in, or its time has run out." : cause === "is_offline" ? "There is no internet to connect over."
		: /relay/.test(cause) ? "Mullvad has no server for the place you chose." : "Mullvad could not connect."

	function start() { signedOut = false; command.exec(["mullvad", "connect"]) }
	function stop() { command.exec(["mullvad", "disconnect"]) }
	function flip() { if (state === "disconnected") start(); else stop() }
	function openApp() { Ui.close(); Apps.run(["mullvad-vpn"], "mullvad-vpn") }

	Process { id: command; stdout: StdioCollector { onStreamFinished: if (/not logged in/i.test(text)) root.signedOut = true } }
	Process {
		id: listen
		running: true
		command: ["sh", "-c", "command -v mullvad >/dev/null || exit 9; exec setpriv --pdeathsig TERM mullvad status -j listen"]      // it ends with the shell
		stdout: SplitParser {
			onRead: line => {
				try {
					if (line.startsWith('{"state"')) root.heard(JSON.parse(line))
					else if (line.startsWith('{"countries"')) { if (root.asked) list.running = true }
					else if (line.startsWith('{"relay_settings"')) root.picked(JSON.parse(line).relay_settings?.normal?.location)
				} catch (e) {}
			}
		}
		onExited: code => { if (code === 9) return; root.there = true; root.state = ""; again.start(); again.interval = Math.min(300000, again.interval * 2) }
	}
	Timer { id: again; interval: 2500; onTriggered: listen.running = true }      // its service is not up yet, or went away

	function heard(m) {
		const was = state, at = m.details?.location
		if (at?.city || m.state === "disconnected") { city = (at?.city ?? "").split(",")[0]; country = at?.country ?? "" }
		blocked = m.details?.locked_down === true
		cause = m.state !== "error" ? "" : typeof m.details?.cause?.details === "string" ? m.details.cause.details : m.details?.cause?.reason ?? ""
		if (m.state === "connected") signedOut = false
		there = true; again.interval = 2500
		state = m.state ?? ""
		// it goes away for a second when you choose another place; only a longer break is news
		if (state === "connected") { gone.stop(); if (was && was !== "connected") Ui.tell("Word", { icon: "shield_lock", text: "VPN on", more: city, tone: "good" }) }
		else if (state === "disconnected") { gone.stop(); if (was && was !== "disconnected") Ui.tell("Word", { icon: icon, text: "VPN off", more: blocks ? "All traffic blocked" : "" }) }
		else if (was === "connected" && state !== "disconnecting") gone.restart()
	}
	Timer { id: gone; interval: 4000; onTriggered: { root.lost(); Ui.tell("Word", { icon: "gpp_bad", text: "The VPN dropped", more: root.words, tone: "bad" }, 5000) } }
	signal lost()                          // it dropped by itself and has not come back

	// ---- how long it is paid for ----------------------------------------------
	// Mullvad's own window, which no longer runs along, warned before the time ran out. Only
	// the day is taken from what its command says: your account's number never gets here
	Process {
		id: paid
		command: ["sh", "-c", "mullvad account get 2> /dev/null | sed -n 's/^Expires at: *//p'"]
		stdout: StdioCollector { onStreamFinished: root.paidUntil(text) }
	}
	Timer { interval: 90000; running: root.on; onTriggered: paid.running = true }
	SystemClock { precision: SystemClock.Hours; enabled: root.there && !root.signedOut; onHoursChanged: if (hours === 10) paid.running = true }
	function paidUntil(text) {
		const m = /^(\d{4}-\d\d-\d\d) (\d\d:\d\d:\d\d)\S* ([+-]\d\d:\d\d|UTC)/.exec(text.trim())
		if (!m) return
		const left = (Date.parse(m[1] + "T" + m[2] + (m[3] === "UTC" ? "Z" : m[3])) - Date.now()) / 864e5
		if (left <= 0 || left > 3) return Notices.gone("vpnTime")
		Notices.say({ key: "vpnTime", name: "Mullvad", glyph: "shield", level: "important", title: "Mullvad ends " + (left < 1 ? "within a day" : left < 2 ? "in a day" : "in " + Math.floor(left) + " days"),
			text: "After that nothing gets out until you add time.", actions: [{ text: "Add time", run: () => root.openApp() }] })
	}

	// ---- places ---------------------------------------------------------------
	property var places: []                // [{ code, name, cities: [{ code, name }] }]
	property bool asking: false
	property bool asked: false             // somebody wanted to see them
	property var place: []                 // the codes of what you chose: a country, or a country and a city
	readonly property string placeName: name(place)

	function name(p) {
		const c = places.find(c => c.code === p[0]), t = c?.cities.find(t => t.code === p[1])
		return !c ? "" : t ? t.name + ", " + c.name : c.name
	}
	function choose(p) { place = p; pick.exec(["mullvad", "relay", "set", "location", ...p]) }
	function load() { asked = true; chosen.running = true; if (places.length === 0) { asking = true; list.running = true } }
	function picked(l) { const p = l?.only?.location; if (p) place = p.country ? [p.country] : (p.city ?? p.hostname ?? []).slice(0, 2) }

	Process { id: pick }
	Process {
		id: chosen
		command: ["mullvad", "relay", "get"]
		stdout: StdioCollector {
			onStreamFinished: { const m = /Location:\s+(?:city (\w+), (\w+)|country (\w+))/.exec(text); root.place = !m ? [] : m[3] ? [m[3]] : [m[2], m[1]] }
		}
	}
	// the lines with servers and their addresses never reach the shell
	Process {
		id: list
		command: ["sh", "-c", "mullvad relay list | grep -v '^\t\t'"]
		stdout: StdioCollector {
			onStreamFinished: {
				const out = []
				for (const l of text.split("\n")) {
					const m = /^(\t?)(.+?) \((\w+)\)(?: @|$)/.exec(l)
					if (m && !m[1]) out.push({ code: m[3], name: m[2], cities: [] })
					else if (m && out.length) out[out.length - 1].cities.push({ code: m[3], name: m[2] })
				}
				root.places = out; root.asking = false
			}
		}
	}
}
