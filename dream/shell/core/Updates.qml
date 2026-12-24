pragma Singleton

// How many updates wait. It looks once a day: at 4 in the morning, or 5 minutes
// after you log in if the computer was off then. It never installs anything by
// itself; "Update now" opens a terminal, so you see what happens and can say no.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	property var list: []                  // [{ kind: "system" | "aur" | "app", id, name, from, to }]
	readonly property int count: list.length
	property real looked: 0                // when it last looked, in ms; 0 is never
	readonly property bool busy: ask.running
	property string problem: ""            // why it could not look, in words
	property bool settled: false           // you are logged in for 5 minutes
	property int tries: 0

	readonly property bool core: list.some(u => /^(linux(-lts|-zen|-hardened)?|nvidia.*|systemd|glibc|hyprland)$/.test(u.id))          // these want a restart
	function look() { if (!busy) { problem = ""; ask.running = true } }
	function when() {                      // "just now", "at 4:00", "yesterday"
		const at = new Date(looked), now = new Date(), m = (now - at) / 60000, day = d => Qt.formatDate(d, "yyyyMMdd")
		return m < 1 ? "just now" : m < 60 ? Math.round(m) + " min ago" : day(at) === day(now) ? "at " + Notices.clocked(at)
			: day(at) === day(new Date(now - 864e5)) ? "yesterday" : Qt.formatDate(at, "ddd d MMM")
	}

	// ---- once a day --------------------------------------------------------------
	function four() {                      // the last 4 in the morning
		const d = new Date(), at = new Date(d.getFullYear(), d.getMonth(), d.getDate(), 4)
		return at <= d ? at.getTime() : at.getTime() - 864e5
	}
	function maybe() {
		if (!settled || Settings.updates.check === false || busy || looked >= four()) return
		if (Net.online && tries < 3) { tries++; look() }          // it waits for a network, and tries again in an hour if it failed
	}
	Connections { target: Net; function onOnlineChanged() { root.maybe() } }
	Timer { interval: 300000; running: true; onTriggered: { root.settled = true; root.maybe() } }
	SystemClock { precision: SystemClock.Hours; onHoursChanged: { if (hours === 4) root.tries = 0; root.maybe() } }

	Process {
		id: ask
		command: ["sh", "-c", `export LC_ALL=C.UTF-8
			command -v checkupdates > /dev/null || { echo "#none"; exit; }
			echo "#system"; timeout 180 checkupdates --nocolor 2> /dev/null; case $? in 0 | 2) ;; *) echo "#failed"; exit ;; esac
			h=$(command -v yay || command -v paru) && { echo "#aur"; timeout 60 "$h" -Qua --color never 2> /dev/null; }
			command -v flatpak > /dev/null && { echo "#have"; flatpak list --columns=application,version,active 2> /dev/null
				echo "#app"; timeout 120 flatpak remote-ls --updates --columns=application,name,version 2> /dev/null; }`]
		stdout: StdioCollector { onStreamFinished: root.take(text) }
	}
	function take(text) {
		if (text.includes("#none")) { problem = "This needs the package pacman-contrib."; return }
		if (text.includes("#failed")) { problem = Net.online ? "The update server did not answer. Try again later." : "There is no internet connection."; return }
		const out = [], have = {}
		let kind = ""
		for (const l of text.split("\n")) {
			if (l.startsWith("#")) { kind = l.slice(1); continue }
			if (kind === "have") { const p = l.split("\t"); have[p[0]] = p }
			else if (kind === "app") { const p = l.split("\t"); if (p[0]) out.push({ kind: kind, id: p[0], name: p[1] || p[0], from: have[p[0]]?.[1] ?? "", to: p[2] ?? "", was: have[p[0]]?.[2] ?? "" }) }
			else { const p = l.match(/^\s*(\S+) (\S+) -> (\S+)/); if (p) out.push({ kind: kind, id: p[1], name: p[1], from: p[2], to: p[3], was: p[2] }) }
		}
		list = out
		looked = Date.now()
		keep()
	}
	function keep() { store.setText(JSON.stringify({ looked: looked, list: list }) + "\n") }
	FileView {
		id: store
		path: Settings.state + "/updates.json"
		blockLoading: true
		printErrors: false
		onLoaded: { try { const v = JSON.parse(text() || "{}"); root.looked = v.looked ?? 0; root.list = v.list ?? [] } catch (e) {} }
	}

	// ---- after an update the number falls by itself, without asking online -----------
	FileView { path: "/var/log/pacman.log"; preload: false; watchChanges: true; printErrors: false; onFileChanged: recount.restart() }
	FileView { path: "/var/lib/flatpak/.changed"; preload: false; watchChanges: true; printErrors: false; onFileChanged: recount.restart() }
	Timer { id: recount; interval: 4000; onTriggered: if (root.count > 0) now.running = true }
	Process {
		id: now
		command: ["sh", "-c", "pacman -Q; command -v flatpak > /dev/null && flatpak list --columns=application,active | tr '\\t' ' '"]
		stdout: StdioCollector {
			onStreamFinished: {
				const has = {}
				for (const l of text.split("\n")) { const p = l.split(" "); has[p[0]] = p[1] }
				const next = root.list.filter(u => has[u.id] === u.was)
				if (text !== "" && next.length < root.count) { root.list = next; root.keep() }
			}
		}
	}

	// ---- update now ----------------------------------------------------------------
	function update() {
		Ui.close()
		const own = Settings.updates.command || ""
		Apps.run([...Settings.apps.terminal.split(" "), "sh", "-c", `
			say() { printf '\\n\\033[1m%s\\033[0m\\n\\n' "$1"; }
			if [ -n "$1" ]; then sh -c "$1"; else
				say "The system"
				if sudo pacman -Syu; then
					h=$(command -v yay || command -v paru) && [ -n "$("$h" -Qua 2> /dev/null)" ] && { say "Programs from the AUR"; "$h" -Sua; }
				fi
				command -v flatpak > /dev/null && { say "Apps from Flathub"; flatpak update; }
			fi
			say "Done. Press Enter to close this window."; read -r _`, "dream-update", own], "update")
	}
}
