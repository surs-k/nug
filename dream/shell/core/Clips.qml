pragma Singleton

// What you copied before: words and pictures, the newest first. cliphist keeps
// them, "dream clip" feeds it (session/dream-clip.service). They are kept in
// memory only, so they are gone when you log out, and what a password manager
// marks as secret never gets in.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	readonly property string spot: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/dream"
	readonly property string book: spot + "/clips"
	property var list: []                  // { id, text, picture: "png" or "", size: "1920 × 1080" }
	property var seen: ({})                // the pictures that are ready to show: { id: file }
	property bool asked: false             // the list has been read at least once
	property string problem: ""

	function look() { ask.running = true }
	function put(clip) {
		run('cliphist -db-path "$1" decode "$2" | wl-copy ${3:+--type "image/$3"}', clip.id, clip.picture)
		Ui.close()
		Ui.tell("Word", { icon: "content_copy", text: "Copied" })
	}
	function remove(clip) { list = list.filter(c => c.id !== clip.id); run('printf "%s\\t\\n" "$2" | cliphist -db-path "$1" delete', clip.id) }
	function clear() { list = []; run('cliphist -db-path "$1" wipe; rm -rf "$1.d"') }
	function run(what, ...words) { Quickshell.execDetached(["sh", "-c", what, "dream", book, ...words]) }

	Process {
		id: ask
		command: ["sh", "-c", 'command -v cliphist > /dev/null || { echo none; exit; }; [ -e "$1" ] && cliphist -db-path "$1" -preview-width 240 list', "dream", root.book]
		stdout: StdioCollector {
			onStreamFinished: {
				root.problem = text === "none\n" ? "This needs the package cliphist." : ""
				root.list = root.problem ? [] : text.split("\n").filter(l => l.includes("\t")).map(l => {
					const at = l.indexOf("\t"), words = l.slice(at + 1), pic = /^\[\[ binary data .*? (\w+) (\d+)x(\d+) \]\]$/.exec(words)
					return { id: l.slice(0, at), text: pic ? "" : words, picture: pic ? pic[1] : "", size: pic ? pic[2] + " × " + pic[3] : "" }
				})
				root.asked = true
			}
		}
	}

	// ---- small pictures, only for those you look at, and gone when you close it --------
	property var wanted: []
	function show(clip) { if (seen[clip.id] || wanted.includes(clip.id)) return; wanted = wanted.concat([clip.id]); if (!draw.running) next() }
	function next() { if (wanted.length) draw.exec(["sh", "-c", 'umask 077; mkdir -p "$1.d"; cliphist -db-path "$1" decode "$2" > "$1.d/$2" && printf %s "$2"', "dream", book, wanted[0]]) }
	function forget() { wanted = []; seen = {}; Quickshell.execDetached(["rm", "-rf", book + ".d"]) }
	Process {
		id: draw
		stdout: StdioCollector { onStreamFinished: if (text && root.wanted.includes(text)) root.seen = Object.assign({ [text]: root.book + ".d/" + text }, root.seen) }
		onExited: { root.wanted = root.wanted.slice(1); root.next() }
	}
}
