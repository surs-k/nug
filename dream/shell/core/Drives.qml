pragma Singleton

// USB sticks and drives: says when one is plugged in, opens it, and tells you
// when it is safe to take it out. Nothing opens or runs by itself.
// The system's own disk service (udisks) does the work and starts when it is
// needed; this only listens for something being plugged in. It asks for a
// label and a size, never for a serial number or an ID.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	property var list: []                  // [{ path, name, kind, size, open: "/run/media/…" or "", part, locked }]
	property var leaving: []               // being ejected right now
	property bool ready: false             // what was plugged in before the start is not news

	Process {
		running: true
		command: ["udevadm", "monitor", "--udev", "--subsystem-match=block"]
		// any line will do: after the empty one that ends its greeting Quickshell loses the next, the first stick
		stdout: SplitParser { onRead: settle.restart() }
	}
	Timer { id: settle; interval: 600; onTriggered: look.running = true }
	Process {
		id: look
		running: true
		// as a tree: without the column NAME the parts would stand beside their disk, not in it
		command: ["lsblk", "-J", "-b", "--tree", "-o", "PATH,TYPE,SIZE,LABEL,FSTYPE,MOUNTPOINTS,RM,HOTPLUG,TRAN"]
		stdout: StdioCollector { onStreamFinished: root.read(text) }
	}

	function read(text) {
		let all = []
		try { all = JSON.parse(text).blockdevices ?? [] } catch (e) { return }
		const flat = d => [d].concat(...(d.children ?? []).map(flat))
		const next = []
		for (const d of all) {
			if (d.type !== "disk" || !(d.size > 0) || !(d.rm || d.tran === "usb" || d.tran === "mmc")) continue
			const parts = flat(d), where = [].concat(...parts.map(p => (p.mountpoints ?? []).filter(m => m)))
			if (where.some(m => m === "/" || m === "/boot" || m === "[SWAP]" || m === "/home")) continue          // this computer runs from it
			const files = parts.filter(p => p.fstype && p.fstype !== "crypto_LUKS").sort((a, b) => (b.label === "bootfs") - (a.label === "bootfs") || b.size - a.size)          // of a Raspberry Pi's card, the part you set up
			const main = files[0] ?? null, lock = parts.find(p => p.fstype === "crypto_LUKS")
			const kind = d.path.startsWith("/dev/mmcblk") ? "card" : d.rm ? "stick" : "drive"
			next.push({
				path: d.path, part: main?.path ?? "", open: (main?.mountpoints ?? []).find(m => m) ?? where[0] ?? "", kind: kind,
				name: main?.label || lock?.label || ({ card: "Memory card", stick: "USB stick", drive: "USB drive" })[kind],
				size: words(d.size), locked: main === null && lock !== undefined
			})
		}
		const was = list
		list = next
		if (!ready) { ready = true; return }
		// new, or its parts were found only now: a slow card shows itself before what is on it
		for (const d of next) if (!was.some(w => w.path === d.path && (w.part || w.locked || !(d.part || d.locked)))) came(d)
		for (const w of was) if (!next.some(d => d.path === w.path)) went(w)
		leaving = leaving.filter(p => next.some(d => d.path === p && d.open))
	}
	function words(bytes) {                // as it is printed on the stick: 32 GB, 1 TB
		const n = bytes / 1e6
		return n < 1000 ? Math.round(n) + " MB" : n < 950000 ? (n < 9500 ? Math.round(n / 100) / 10 : Math.round(n / 1000)) + " GB" : Math.round(n / 100000) / 10 + " TB"
	}

	// ---- what you see ----------------------------------------------------------------
	function tell(d, what) { Notices.say(Object.assign({ key: "drive" + d.path, name: "USB", glyph: ({ card: "sd_card", stick: "usb", drive: "hard_drive" })[d.kind], lasts: true }, what)) }
	function came(d) {
		const eject = { text: "Eject", run: () => root.eject(d.path) }
		tell(d, {
			title: ({ card: "Card", stick: "Stick", drive: "Drive" })[d.kind] + " plugged in",
			text: d.name + ", " + d.size + (d.locked ? ". It is locked with a password; click it in Files to type it." : d.part === "" ? ". There is nothing on it that this computer can read." : ""),
			run: d.part || d.locked ? () => root.open(d.path) : null,
			actions: d.locked || d.part ? [{ text: d.locked ? "Open Files" : "Open", run: () => root.open(d.path) }, eject] : []
		})
	}
	function went(d) {
		Notices.gone("drive" + d.path)
		if (d.open && !leaving.includes(d.path)) tell(d, { key: "early", lasts: false, title: "It was still open", text: "Eject it first next time, so that nothing on it gets lost." })
	}

	// ---- open and eject ----------------------------------------------------------------
	function files(place) { Apps.run(Settings.apps.files.split(" ").concat(place ? [place] : []), "files") }
	function open(path) {
		const d = list.find(d => d.path === path)
		if (!d) return
		if (d.locked) files()
		else if (d.open) files(d.open)
		else { mount.of = path; mount.exec(["udisksctl", "mount", "--no-user-interaction", "-b", d.part]) }
	}
	Process {
		id: mount
		property string of
		stdout: StdioCollector { id: where }
		onExited: code => {
			const at = where.text.trim().match(/ at (\/.*?)\.?$/)?.[1]
			if (code === 0 && at) { root.files(at); settle.restart(); return }
			const d = root.list.find(d => d.path === mount.of)
			if (d) root.tell(d, { title: "It would not open", text: d.name + " may be damaged, or in a format this computer can't read.", stays: true, actions: [{ text: "Eject", run: () => root.eject(d.path) }] })
		}
	}
	function eject(path) {
		const d = list.find(d => d.path === path)
		if (!d || leaving.includes(path)) return
		leaving = leaving.concat([path])
		const wait = Notices.find("drive" + path)
		if (wait) { wait.busy = true; wait.stays = true; wait.title = "One moment"; wait.text = "What was being written is finished first. Leave it in."; wait.actions = [] }
		out.createObject(root, { of: d })
	}
	Component {
		id: out
		Process {
			id: go
			property var of
			running: true
			// everything on it is closed first; a program that still uses it is named
			command: ["sh", "-c", `
				lsblk -nrpo PATH,MOUNTPOINTS "$1" | while read -r dev at; do
					[ -z "$at" ] || udisksctl unmount --no-user-interaction -b "$dev" > /dev/null 2>&1 || {
						at=$(lsblk -nro MOUNTPOINTS "$dev" | head -n 1); at=$(printf '%b' "$at")
						for p in $(fuser -m "$at" 2> /dev/null); do cat "/proc/$p/comm" 2> /dev/null; done | sort -u | head -n 1
						exit 1
					}
				done || exit 1
				lsblk -nrpo PATH,FSTYPE "$1" | while read -r dev is; do [ "$is" != crypto_LUKS ] || udisksctl lock --no-user-interaction -b "$dev" > /dev/null 2>&1; done
				udisksctl power-off --no-user-interaction -b "$1" > /dev/null 2>&1 || true`, "sh", of.path]
			stdout: StdioCollector { id: who }
			onExited: code => {
				if (code === 0) {
					Notices.gone("drive" + of.path)
					Notices.say({ key: "out", name: "USB", glyph: "eject", title: "You can take it out", text: of.name + ", " + of.size, brief: true })
					settle.restart()
				} else {
					root.leaving = root.leaving.filter(p => p !== of.path)
					const c = who.text.trim(), by = /^(zsh|bash|sh|fish|kitty)$/.test(c) ? "A terminal" : c.charAt(0).toUpperCase() + c.slice(1)
					root.tell(of, { title: "Still in use", text: by ? by + " uses it. Close that, then try again." : "Close what uses it, then try again.", stays: true, actions: [{ text: "Try again", run: () => root.eject(go.of.path) }] })
				}
				go.destroy()
			}
		}
	}
}
