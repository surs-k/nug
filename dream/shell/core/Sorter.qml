pragma Singleton

// Puts new pictures into the folder of the theme they fit, and makes a theme of its
// own for one that fits none. They come loose into ~/.config/dream/wallpapers, from the
// file manager, the desktop or a download; the folder is watched, nothing asks again
// and again. The island says once what became of them.

import QtQuick
import Quickshell
import Qt.labs.folderlistmodel

Singleton {
	id: root
	property var fresh: ({})               // path: { size, time, looks }   still being written, perhaps
	property var queue: []                 // { path, anyway }              ready to be looked at
	property var done: []                  // { value, look, made }         what became of them
	property var failed: []                // names of those that did not work, and why
	property var passed: ({})              // those that did not work are not tried again and again
	property bool mine: false              // you added them here just now, so the last one is put on
	property bool working: false

	// ---- new ones: the list was read, these lie loose -------------------------------------
	function came(files, start) {
		const next = {}
		let wait = false
		for (const f of files) {
			const key = f.path + f.size + f.time, was = fresh[f.path]
			if (passed[key] || queue.some(q => q.path === f.path)) continue
			// a file that is still being copied grows: only one that stayed the same is taken
			if (was && was.size === f.size && was.time === f.time) { passed[key] = true; queue = queue.concat([{ path: f.path, old: was.old }]) }
			else { next[f.path] = { size: f.size, time: f.time, old: was?.old ?? start }; wait = true }
		}
		fresh = next
		if (wait) again.restart()
		work()
	}
	Timer { id: again; interval: 500; onTriggered: Papers.refresh() }
	FolderListModel {
		id: watch
		folder: Papers.ready ? Papers.url(Papers.folder) : ""
		nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.gif", "*.bmp", "*.webp", "*.avif", "*.jxl", "*.heif", "*.heic"]
		caseSensitive: false
		showDirs: false
		property int seen: 0
		onCountChanged: if (count > 0) look.restart()
		onRowsInserted: look.restart()
		onDataChanged: if (count > 0) look.restart()
	}
	Timer { id: look; interval: 120; onTriggered: Papers.refresh() }

	// you chose these: they are copied in, and then take the same way
	function take(paths) {
		mine = true
		const sky = Look.sky ? Settings.look.name : ""
		let left = paths.length
		for (const p of paths) Papers.bring(p, Papers.folder, "", "copy", (how, path) => {
			if (path) queue = queue.concat([{ path: path, copy: true, sky: sky }])
			else failed = failed.concat([{ name: p.split("/").pop(), why: how }])
			if (--left === 0) work()
		})
	}
	// pictures whose theme is gone: to the nearest one, however far
	function settle(papers) { queue = queue.concat(papers.map(p => ({ path: p.path, anyway: true, quiet: true }))); work() }

	// ---- one at a time ------------------------------------------------------------------------
	function work() {
		if (working) return
		if (!queue.length) { if (done.length || failed.length) Papers.refresh(tell); return }
		working = true
		const it = queue[0]
		Papers.run(["sh", "-c", writing, "sh", it.path], text => {
			if (text === "busy" && (it.tries ?? 0) < 60) { it.tries = (it.tries ?? 0) + 1; working = false; later.restart(); return }
			Hues.look(it.path, p => p ? sort(it, p) : over(it, null, "unreadable"))
		})
	}
	Timer { id: later; interval: 700; onTriggered: root.work() }
	function sort(it, p) {
		// one you add while you are under a sky stays there when it is dark as a night
		let look = it.sky && p.seen < 0.25 ? it.sky : Hues.home(p, it.anyway || OwnLooks.typo), made = null
		if (look === "") { made = Hues.make(p); look = made.name }
		Papers.bring(it.path, Papers.folderOf(look), "", it.copy ? "mine" : "", (how, path) => {
			if (!path) return over(it, null, how)
			const value = Papers.short(path)
			if (made) OwnLooks.save(look, Object.assign({ about: "made from " + Papers.nameOf(path.split("/").pop()), wallpaper: value }, made.look))
			Papers.moved(it.path, value)
			over(it, { value: value, look: look, made: !!made, same: how === "same" })
		})
	}
	function over(it, result, why) {
		if (result && !it.quiet) done = done.concat([result])
		if (!result && !it.old) failed = failed.concat([{ name: it.path.split("/").pop(), why: why }])
		queue = queue.filter(q => q !== it)
		working = false
		Qt.callLater(work)
	}
	// is somebody still writing into it?
	readonly property string writing: [
		'for p in /proc/[0-9]*/fd/*; do [ "$p" -ef "$1" ] || continue',
		'	while read -r k v; do [ "$k" = flags: ] || continue; case $v in *[12]) printf busy; exit ;; esac; done < "${p%/fd/*}/fdinfo/${p##*/}"',
		'done 2> /dev/null; printf free'
	].join("\n")

	// ---- what became of them, once for all ------------------------------------------------------
	signal landed(var all, var bad)
	property var news: null                // waits until the island is free
	function tell() {
		if (queue.length || working) return
		const all = done.map(d => Object.assign({ paper: Papers.find(d.value) }, d)).filter(d => d.paper), bad = failed, open = Ui.open === "Wallpapers", here = mine && (open || Ui.settings)
		done = []; failed = []; mine = false
		if (open) { landed(all, bad); return }                             // the view shows it itself
		if (all.length && here) Papers.hang(all[all.length - 1].paper)
		if (bad.length || !here) news = { all: all, bad: bad }
		say()
	}
	function say() { if (!news || Ui.open !== "") return; if (news.all.length || news.bad.length) Ui.tell("Added", news, 8000); news = null }
	Connections { target: Ui; function onOpenChanged() { if (root.news) soon.restart() } }
	Timer { id: soon; interval: 400; onTriggered: root.say() }
}
