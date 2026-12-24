pragma Singleton

// Finds files by name in your home folder, the newest first. Hidden folders are
// left out. With no words it lists what changed lately.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	property var list: []                  // { name, path, folder, when, dir, picture, glyph }
	property string asked: ""              // the words the list is for
	property bool busy: false
	signal done()

	function look(text) {
		// signs with a meaning for the shell's patterns are no part of a word
		want.words = text.trim().replace(/[*?\[\]\\]/g, " ").split(/\s+/).filter(w => w)
		want.text = text
		busy = true
		if (text === "") want.go(); else want.restart()
	}
	function stop() { want.stop(); busy = false; find.running = false; list = [] }
	Timer {
		id: want
		property var words: []
		property string text: ""
		interval: 70                         // a word typed in one go is one search
		onTriggered: go()
		function go() { find.text = text; find.exec(["sh", "-c", root.how, "dream", Settings.user, ...words]) }
	}

	// find is quick, as most of a home folder is hidden. In a very big one it stops
	// after two seconds, and plocate's list of yesterday helps out if there is one.
	readonly property string how: [
		'home=$1; shift; all=$#; form="%T@\\t%y\\t%p\\0"; new=',
		'for w; do set -- "$@" -iname "*$w*"; done; shift $all',
		'[ $all = 0 ] && set -- -type f -mtime -60',
		'{ timeout 2 find "$home" -mindepth 1 \\( -name ".*" -o -name node_modules -o -name __pycache__ \\) -prune -o "$@" -printf "$form"',
		'if [ $? = 124 ] && [ $all != 0 ] && command -v plocate > /dev/null; then',
		'	n=; for w; do case $w in -iname) ;; *) w=${w#\\*}; n="$n ${w%\\*}" ;; esac; done',
		'	plocate -i -b -0 -l 5000 -- $n | grep -z "^$home/" | grep -zv "/\\." | xargs -0r stat --printf "%Y\\t%F\\t%n\\0" | sed -z "s/\\tdirectory\\t/\\td\\t/"',
		'fi; } 2> /dev/null | sort -zrn | head -zn 140'
	].join("\n")
	Process {
		id: find
		property string text: ""
		stdout: StdioCollector {
			onStreamFinished: {
				if (find.text !== want.text) return        // you typed on; the next answer comes
				const met = {}, out = []
				for (const l of text.split("\0")) {
					const p = l.split("\t"), path = p.slice(2).join("\t")
					if (!path || met[path]) continue
					met[path] = true
					const at = path.lastIndexOf("/"), name = path.slice(at + 1), end = /\.([^.]+)$/.exec(name)?.[1].toLowerCase() ?? "", kind = root.kinds[end]
					out.push({ name: name, path: path, folder: path.slice(0, at).replace(Settings.user, "~") + "/", when: Number(p[0]) * 1000, dir: p[1] === "d", picture: kind === "image" && end !== "xcf" && end !== "heic", glyph: p[1] === "d" ? "folder" : kind ?? "draft" })
				}
				root.list = out
				root.asked = find.text
				root.busy = false
				root.done()
			}
		}
	}

	readonly property var kinds: {
		const o = {}, put = (sign, ends) => { for (const e of ends.split(" ")) o[e] = sign }
		put("image", "png jpg jpeg webp gif svg avif bmp heic xcf"); put("movie", "mp4 mkv webm mov avi m4v"); put("music_note", "mp3 flac ogg opus wav m4a")
		put("picture_as_pdf", "pdf"); put("description", "txt md doc docx odt rtf epub"); put("table", "csv xls xlsx ods"); put("slideshow", "ppt pptx odp")
		put("folder_zip", "zip tar gz xz zst 7z rar bz2"); put("code", "js ts py sh c h cpp rs go lua qml html css json toml yaml yml xml java"); put("album", "iso img qcow2")
		return o
	}
	function day(ms) {
		const d = new Date(ms), n = new Date(), days = Math.round((new Date(n.getFullYear(), n.getMonth(), n.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 864e5)
		return days === 0 ? Settings.time(d) : days === 1 ? "Yesterday" : days > 1 && days < 7 ? Qt.formatDate(d, "dddd") : Qt.formatDate(d, d.getFullYear() === n.getFullYear() ? "d MMM" : "d MMM yyyy")
	}

	// ---- opening one ----------------------------------------------------------------
	// Dolphin would rather put a folder into a window it has somewhere else, where you do not see it
	readonly property var own: { const w = Settings.apps.files.split(" ").filter(s => s); return w[0] === "dolphin" ? [...w, "--new-window"] : w.length ? w : ["xdg-open"] }
	// xdg-open knows no terminal, so with it a file that belongs to vim would open where
	// nobody sees it. So ask which program it is, and start that one.
	function open(file) {
		Ui.close()
		if (file.dir) return Apps.run([...own, file.path], "files")
		which.file = file
		which.exec(["sh", "-c", `type=$(xdg-mime query filetype "$1"); app=$(xdg-mime query default "$type")
			[ -n "$app" ] || case $type in text/* | application/json | application/xml | application/x-shellscript | inode/x-empty) app=$(xdg-mime query default text/plain) ;; esac
			printf %s "$app"`, "dream", file.path])
	}
	function folder(file) {
		Ui.close()
		const up = file.path.slice(0, file.path.lastIndexOf("/")) || "/"
		Apps.run(own[0] === "dolphin" ? [...own, "--select", file.path] : [...own, up], "files")
	}
	Process {
		id: which
		property var file: null
		stdout: StdioCollector {
			onStreamFinished: {
				const f = which.file, up = f.path.slice(0, f.path.lastIndexOf("/")), app = DesktopEntries.byId(text.trim().replace(/\.desktop$/, ""))
				if (!app) Ui.tell("Word", { icon: "help", text: "No program is set for this kind of file", more: "Open its folder", run: () => root.folder(f) }, 4000)
				else if (app.runInTerminal) Apps.run([...(Settings.apps.terminal || "kitty").split(" "), "-e", ...app.command, f.path], app.id, up)
				else Apps.run(["sh", "-c", 'command -v gtk-launch > /dev/null && exec gtk-launch "$1" "$2"; exec xdg-open "$2"', "dream", text.trim(), f.path], app.id, up)
			}
		}
	}
}
