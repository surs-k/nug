pragma Singleton

// The pictures behind everything. Each theme has a folder of its own:
//   wallpapers/Forest dusk/…                        what came with the desktop
//   ~/.config/dream/wallpapers/Forest dusk/…        yours; change it in the file manager as you like
// A picture put loose into ~/.config/dream/wallpapers finds its folder by itself, see
// Sorter.qml. A small copy of each is kept in ~/.cache/dream, for showing them.
// Any of them can go. One that came with the desktop is deleted from the disk, and
// "wallpapers.gone" in your settings keeps its name, so an update leaves it away.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	readonly property string folder: Settings.dir + "/wallpapers"
	readonly property string cache: (Quickshell.env("XDG_CACHE_HOME") || Settings.user + "/.cache") + "/dream/papers"
	readonly property string shipped: Quickshell.shellDir + "/../wallpapers"
	property var list: []                  // { value, path, name, look, own, small, about }; value is what settings.json keeps
	property var made: ({})                // the small copies that are there
	property bool ready: false

	readonly property var now: find(Settings.look.wallpaper || Look.l.wallpaper)      // the one you see

	function whole(v) { return v.startsWith("~") ? Settings.user + v.slice(1) : v }
	function short(path) { return path.startsWith(Settings.user + "/") ? "~" + path.slice(Settings.user.length) : path }
	function url(path) { return "file://" + path.split("/").map(encodeURIComponent).join("/") }
	function find(value) { const v = whole(value ?? ""); return list.find(p => whole(p.value) === v) ?? null }
	function of(look) { const its = Look.looks[look]?.wallpaper; return list.filter(p => p.value === its).concat(list.filter(p => p.look === look && p.value !== its)) }
	function nameOf(file) { const n = file.replace(/\.[^.]*$/, "").replace(/([^\s_-])[-_]+(?=[^\s_-])/g, "$1 ").replace(/_+/g, " ").trim(); return n.charAt(0).toUpperCase() + n.slice(1) }
	// what a theme or a picture is called on the disk: no signs that mean something to other programs
	function clean(name) { return name.replace(/[\/\\#$%\x00-\x1f]+/g, " ").replace(/\s+/g, " ").replace(/^[\s.-]+/, "").trim().slice(0, 80) }

	// ---- choosing ------------------------------------------------------------------
	// Each theme keeps what you changed on it, so trying another loses nothing.
	readonly property var parts: ["accent", "wallpaper", "glass", "round"]
	readonly property var look: {
		const own = Settings.mine.look, kept = {}
		if (!Settings.plain(own)) return {}
		const out = Object.assign(sane(own), typeof own.name === "string" ? { name: own.name } : {})
		if (Settings.plain(own.kept)) for (const n in own.kept) if (Settings.plain(own.kept[n])) kept[n] = sane(own.kept[n])
		if (Object.keys(kept).length) out.kept = kept
		for (const k in own) if (!parts.includes(k) && k !== "name" && k !== "kept") out[k] = own[k]
		return out
	}
	// your file may hold anything: only what is of the right kind goes on
	function sane(o) { const out = {}; for (const p of parts) if (typeof o[p] === (p === "accent" || p === "wallpaper" ? "string" : "number")) out[p] = o[p]; return out }
	// what "look" in your settings becomes with this theme on, and this picture if one is given
	function dressed(look, name, picture) {
		const next = Object.assign({}, look), kept = Object.assign({}, look.kept), was = look.name ?? Settings.original("look.name"), own = {}
		if (name !== was) {
			for (const p of parts) if (look[p] !== undefined) own[p] = look[p]
			if (Object.keys(own).length) kept[was] = own; else delete kept[was]
			const back = kept[name] ?? {}
			for (const p of parts) if (back[p] !== undefined) next[p] = back[p]; else delete next[p]
			delete kept[name]
			next.name = name
			next.kept = kept
		}
		// a theme brings a picture of its own; choosing that one is no change
		if (picture !== undefined) { if (whole(picture) === whole(Look.looks[name]?.wallpaper ?? "")) delete next.wallpaper; else next.wallpaper = picture }
		return next
	}
	// all of "look" at once, so the desktop changes in one go. "lightly" is only for looking:
	// nothing is written, and the rest of the computer (terminals, windows' edges) waits
	function put(look, lightly) {
		const all = JSON.parse(JSON.stringify(Settings.mine))
		all.look = JSON.parse(JSON.stringify(look))
		Settings.mine = all
		if (lightly) return
		Settings.set("look.name", look.name)          // tidies up and saves
	}
	function wear(name, picture) { if (Look.looks[name]) put(dressed(look, name, picture)) }
	function choose(value) { put(dressed(look, Settings.look.name, value)) }
	// a picture brings its theme with it, so the colours always fit; "keep" leaves them as they are.
	// "from" is where to start from, for looking at one after the other without a trace
	function hung(paper, keep, from) {
		const start = from ?? look, on = start.name ?? Settings.original("look.name")
		return dressed(start, keep || !Look.looks[paper.look] || paper.value === Look.looks[on]?.wallpaper ? on : paper.look, paper.value)
	}
	function hang(paper) { put(hung(paper)) }
	// a theme as you would get it, with what you changed on it
	function seen(name) {
		const l = Object.assign({}, Look.looks[name]), own = name === Settings.look.name ? look : Settings.plain(look.kept?.[name]) ? look.kept[name] : {}
		if (Look.colour(own.accent)) l.accent = own.accent
		if (typeof own.wallpaper === "string" && own.wallpaper !== "") l.wallpaper = own.wallpaper
		l.glass = Look.number(own.glass, 0.3, 1) ?? l.glass
		l.round = Look.number(own.round, 0, 32) ?? l.round
		return l
	}
	// theme by theme, the one you wear first
	function next(way) {
		if (!ready) { wish = way; refresh(); return }
		const some = of(Settings.look.name), at = some.indexOf(now)
		if (!some.length) return
		const to = some[(Math.max(at, way > 0 ? -1 : 0) + way + some.length) % some.length]
		choose(to.value)
		Ui.tell("Word", { icon: "wallpaper", text: to.name })
	}
	property int wish: 0

	// a picture has another place now: whoever knew the old one learns the new one ("" when it is gone)
	signal replaced(string from, string to)
	function swap(o, from, to, own) {
		for (const k in o) if (Settings.plain(o[k])) swap(o[k], from, to, own); else if (k === "wallpaper" && typeof o[k] === "string" && whole(o[k]) === whole(from)) { if (to === "" && !own) delete o[k]; else o[k] = to }
		return o
	}
	function moved(from, to) {
		// for one that came with the desktop "wallpapers.gone" says what stands in for it, everywhere
		const yours = whole(from).startsWith("/"), text = JSON.stringify(Settings.mine.look ?? {}), look = swap(JSON.parse(text), from, to, false), all = yours ? OwnLooks.all() : null
		if (yours) for (const k in Look.gone) if (whole(Look.gone[k]) === whole(from)) { Settings.set("wallpapers.gone", Object.assign({}, Look.gone, { [k]: to })); break }
		if (JSON.stringify(look) !== text) put(Object.assign({ name: Settings.look.name }, look))
		if (all && JSON.stringify(all) !== JSON.stringify(swap(JSON.parse(JSON.stringify(all)), from, to, true))) OwnLooks.write(swap(all, from, to, true))
		replaced(from, to)
	}

	// ---- the files, one thing after the other ---------------------------------------
	property var jobs: []                  // { run: [...], then(text) }
	property bool busy: false
	function run(command, then) { jobs = jobs.concat([{ run: command, then: then }]); if (!busy) go() }
	function go() { busy = jobs.length > 0; if (busy) disk.exec(jobs[0].run) }
	Process {
		id: disk
		stdout: StdioCollector {
			onStreamFinished: { const it = root.jobs[0]; root.jobs = root.jobs.slice(1); it?.then?.(text); Qt.callLater(root.go) }
		}
	}

	// puts a file into a theme's folder and answers "ok PATH", "same PATH" when the picture is there already, "gone" or "full"
	readonly property string place: [
		'f=$1; d=$2; n=$3; b=${f##*/}; e=; case $b in *.*) e=.${b##*.}; b=${b%.*} ;; esac; [ -n "$n" ] && b=$n',
		'[ -f "$f" ] || { printf gone; exit; }',
		'mkdir -p -- "$d" || { printf full; exit; }',
		'[ "$4" = name ] || find "$d" -maxdepth 1 -type f ! -name ".*" ! -samefile "$f" -size "$(stat -Lc %s -- "$f")c" -print0 | while IFS= read -r -d "" t; do cmp -s -- "$f" "$t" && { printf "same %s" "$t"; exit 9; }; done; [ ${PIPESTATUS[1]} = 9 ] && { case $4 in mine) rm -f -- "$f" ;; copy) ;; *) gio trash -- "$f" 2> /dev/null ;; esac; exit; }',
		'i=; while t=$d/$b$i$e; [ -e "$t" ] && ! [ "$t" -ef "$f" ]; do i=" $((${i:-1} + 1))"; done',
		'[ "$t" = "$f" ] && { printf "ok %s" "$t"; exit; }',
		'if [ "$4" = copy ]; then cp --reflink=auto -- "$f" "$d/.new$$" && mv -- "$d/.new$$" "$t"',
		'elif [ -L "$f" ]; then ln -s -- "$(realpath -- "$f")" "$t" && rm -- "$f"; else mv -n -- "$f" "$t"; fi 2> /dev/null && [ -e "$t" ] && printf "ok %s" "$t" || { rm -f -- "$d/.new$$"; printf full; }'
	].join("\n")
	function bring(path, where, name, how, then) {
		run(["bash", "-c", place, "dream", path, where, name, how], text => { const m = /^(\w+) ?([^]*)$/.exec(text); then(m?.[1] ?? "full", m?.[2] ?? "") })
	}
	function folderOf(look) { return folder + "/" + clean(look) }

	// pictures you chose are copied, so they stay when the first file goes; Sorter.qml does the rest
	function add(paths) { Sorter.take(paths) }
	// the pictures among what was dropped somewhere; the plain list helps where Qt finds no files in it
	function dropped(drop) {
		let all = [...drop.urls].map(String)
		if (!all.length) all = drop.getDataAsString("text/uri-list").split(/\r?\n/)
		return all.map(u => { try { return decodeURIComponent(u.trim()) } catch (e) { return "" } }).filter(p => p.startsWith("file:///") && /\.(jpe?g|png|gif|bmp|webp|avif|jxl|heic|heif)$/i.test(p)).map(p => p.slice(7))
	}
	function move(paper, look, then) {
		bring(paper.path, folderOf(look), "", "", (how, path) => { if (path) moved(paper.path, short(path)); refresh(() => then?.(find(short(path)))) })
	}
	function rename(paper, name, then) {
		const to = clean(name)
		if (to === "" || to === paper.name) { then?.(paper); return }
		bring(paper.path, paper.path.slice(0, paper.path.lastIndexOf("/")), to, "name", (how, path) => { if (path) moved(paper.path, short(path)); refresh(() => then?.(find(short(path)))) })
	}
	// yours go into the wastebasket, one that came with the desktop is deleted; its theme
	// goes on with another picture of its own, or with its plain colour
	function remove(paper, then) {
		const other = of(paper.look).find(p => p !== paper)
		if (!paper.own) {
			// run from a copy of the project it stays on the disk, and only the list forgets it
			run(["sh", "-c", '[ -e "$1/../../.git" ] || rm -f -- "$2"; [ -e "$1/../../.git" ] || [ ! -e "$2" ] && printf ok', "sh", shipped, paper.path], text => {
				if (text !== "ok") { Ui.tell("Word", { icon: "delete", text: "This one can’t be removed", tone: "warn" }, 3000); return }
				moved(paper.value, "")
				Settings.set("wallpapers.gone", Object.assign({}, Look.gone, { [paper.value]: other?.value ?? "" }))
				refresh(then)
			})
			return
		}
		run(["sh", "-c", 'gio trash -- "$1" 2> /dev/null && printf ok', "sh", paper.path], text => {
			if (text === "ok") { moved(paper.path, Look.looks[paper.look]?.wallpaper === paper.value ? other?.value ?? "" : ""); refresh(then) }
			else Ui.tell("Word", { icon: "delete", text: "The wastebasket did not take it", tone: "warn" }, 3000)
		})
	}

	// all that came with the desktop and that you removed, from the project's folder.
	// Without that folder they come with the next update
	readonly property int away: Object.keys(Look.gone).length
	function bringBack(then) {
		const names = Object.keys(Look.gone).filter(v => !v.startsWith("/") && !v.split("/").includes(".."))
		run(["sh", "-c", 'to=$1; from=$(cat "$to/../from" 2> /dev/null)/wallpapers; shift; for v; do [ -e "$to/$v" ] && continue; [ -f "$from/$v" ] && mkdir -p "$to/${v%/*}" && cp --reflink=auto -- "$from/$v" "$to/$v" || echo "$v"; done', "sh", shipped, ...names], text => {
			const late = text.split("\n").filter(v => v).length
			Settings.reset("wallpapers.gone")
			if (late) Ui.tell("Word", { icon: "wallpaper", text: late === 1 ? "One comes with the next update" : late + " come with the next update" }, 3000)
			refresh(then)
		})
	}

	// ---- the list ---------------------------------------------------------------------
	property var after: []
	function refresh(then) { if (then) after = after.concat([then]); if (!reads) { reads = true; run(["sh", "-c", seek, "sh", shipped, folder, cache], heard) } }
	property bool reads: false
	Timer { interval: 3000; running: true; onTriggered: root.refresh() }        // once, when the desktop is up: some may have come meanwhile
	// only the kinds Qt can show here; hidden files and half loaded ones are none
	readonly property string seek: [
		'k="jpg|jpeg|png|gif|bmp"; p=/usr/lib/qt6/plugins/imageformats; for t in webp avif jxl heif; do [ -e $p/libq$t.so ] || [ -e $p/kimg_$t.so ] && k="$k|$t"; done; case $k in *heif) k="$k|heic" ;; esac',
		'mkdir -p "$2" "$3"',
		'find -L "$1" "$2" -mindepth 1 -maxdepth 2 -name ".*" -prune -o -type f -size +0 -regextype posix-extended -iregex ".*\\.($k)" -printf "%T@ %s %p\\0"',
		'printf "\\n\\0"; ls "$3"'
	].join("\n")
	function heard(text) {
		reads = false
		const [files, small] = text.split("\n\0"), there = {}, out = [], loose = [], homes = {}, named = {}
		for (const f of (small ?? "").split("\n")) if (f) there[f] = true
		for (const n of Look.names) homes[clean(n)] = n
		for (const n of Look.names) if (!named[Look.looks[n].wallpaper]) named[Look.looks[n].wallpaper] = n
		for (const line of files.split("\0")) {
			const m = /^(\S+) (\d+) ([^]*)$/.exec(line)
			if (!m) continue
			const path = m[3], own = path.startsWith(folder + "/"), inside = path.slice((own ? folder : shipped).length + 1), up = inside.lastIndexOf("/")
			if (own && up < 0) { loose.push({ path: path, size: m[2], time: m[1] }); continue }
			const value = own ? short(path) : inside, file = inside.slice(up + 1), at = inside.slice(0, Math.max(0, up))
			if (!own && Look.gone[value] !== undefined) continue
			out.push({ value: value, path: path, name: nameOf(file), look: homes[at] ?? (own ? "" : named[value] ?? ""), at: at, own: own, small: Qt.md5(m[1] + " " + m[2]) + ".jpg" })
		}
		made = there
		// theme by theme, each with its own picture first
		const turn = p => { const n = Look.names.indexOf(p.look); return n < 0 ? 999 : n }, first = p => Look.looks[p.look]?.wallpaper === p.value ? 0 : p.own ? 2 : 1
		list = out.sort((a, b) => turn(a) - turn(b) || a.at.localeCompare(b.at) || first(a) - first(b) || a.name.localeCompare(b.name))
		const start = !ready
		ready = true
		mend()
		if (start) tidy()
		Sorter.came(loose, start)
		const then = after; after = []
		for (const f of then) f()
		if (wish) { const w = wish; wish = 0; next(w) }
	}

	// pictures you moved or renamed by hand are found again
	function mend() {
		const lost = v => typeof v === "string" && whole(v).startsWith(folder + "/") && whole(v).slice(folder.length + 1).includes("/") && !find(v)
		const again = v => list.find(p => p.own && p.path.split("/").pop() === v.split("/").pop())
		for (const n in Look.mine) {
			const v = Look.mine[n].wallpaper, to = lost(v) ? again(v) : null
			if (!lost(v)) continue
			// the whole folder has another name: so has the theme
			if (to && to.look === "" && !list.some(p => p.look === n && p.own) && !Look.looks[to.at]) { OwnLooks.rename(n, to.at, true); return refresh() }
			moved(v, to?.value ?? of(n)[0]?.value ?? "")
		}
		const v = Settings.look.wallpaper
		if (lost(v)) moved(v, again(v)?.value ?? "")
	}
	// small copies of pictures that are gone
	function tidy() {
		const used = {}; for (const p of list) used[p.small] = true
		const old = Object.keys(made).filter(f => !used[f] && f.endsWith(".jpg"))
		if (old.length) run(["sh", "-c", 'cd "$1" && shift && rm -f -- "$@"', "sh", cache, ...old])
	}

	// ---- words to look for them with ------------------------------------------------------
	property var told: ({})                // small: "blue dark night"
	function learn(paper, words) { told = Object.assign({ [paper.small]: words }, told); keep.restart() }
	function learnAll() {
		for (const p of list) if (told[p.small] === undefined && !asked[p.small]) {
			asked[p.small] = true
			Hues.look(made[p.small] ? cache + "/" + p.small : p.path, c => learn(p, c ? Hues.words(c) : ""))
		}
	}
	property var asked: ({})
	FileView { id: words; path: root.cache + "/words.json"; blockLoading: true; printErrors: false; Component.onCompleted: { try { root.told = JSON.parse(text()) } catch (e) {} } }
	Timer { id: keep; interval: 1500; onTriggered: { const out = {}; for (const p of root.list) if (root.told[p.small]) out[p.small] = root.told[p.small]; words.setText(JSON.stringify(out)) } }
}
