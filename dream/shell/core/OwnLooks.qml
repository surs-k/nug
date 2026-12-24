pragma Singleton

// The themes of your own, in ~/.config/dream/looks.json. A picture that fits none of
// the others makes one (Sorter.qml), and you can save, rename and take away yours.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root
	readonly property string path: Settings.dir + "/looks.json"
	readonly property bool typo: all() === null          // your file can't be read: nothing is written into it then

	function all() { const t = String(file.text()); if (t.trim() === "") return {}; try { const v = JSON.parse(t); return Settings.plain(v) ? v : null } catch (e) { return null } }
	function has(name) { return Look.mine[name] !== undefined }
	function taken(name) { const n = name.toLowerCase(); return Look.names.some(x => x.toLowerCase() === n) }
	function write(looks) { Look.mine = Look.sound(looks); file.setText(JSON.stringify(looks, null, "\t") + "\n") }

	function save(name, look) { const looks = all(); if (!looks) return false; looks[name] = look; write(looks); return true }

	// what you see now, under a name; it takes a copy of the picture into a folder of its own
	function saveNow(name) {
		const now = Settings.look, l = Look.l, paper = Papers.now
		const look = Object.assign({}, l, { about: "yours", accent: Look.colour(now.accent) ?? l.accent, glass: Look.through, round: Look.round, gap: Settings.windows.gap ?? l.gap })
		const done = picture => {
			if (!save(name, Object.assign(look, { wallpaper: picture }))) return
			// from now on these belong to the theme
			const next = Object.assign({}, Papers.look, { name: name }), kept = Object.assign({}, next.kept)
			for (const p of Papers.parts) delete next[p]
			delete kept[name]
			next.kept = kept
			Settings.reset("windows.gap")
			Papers.put(next)
			Papers.refresh()
		}
		if (paper && !look.sky) Papers.bring(paper.path, Papers.folderOf(name), "", "copy", (how, path) => done(path ? Papers.short(path) : paper.value))
		else done(l.wallpaper)
	}

	// another name: its folder goes with it. "moved": you renamed the folder yourself already
	function rename(name, to, moved) {
		const looks = all(), next = {}
		if (!looks || !looks[name] || !to || to === name) return
		const done = () => {
			const from = Papers.folderOf(name) + "/", there = Papers.folderOf(to) + "/"
			const swap = v => typeof v === "string" && Papers.whole(v).startsWith(from) ? Papers.short(there + Papers.whole(v).slice(from.length)) : v
			for (const n in looks) next[n === name ? to : n] = Settings.plain(looks[n]) ? Object.assign({}, looks[n], { wallpaper: swap(looks[n].wallpaper) }) : looks[n]
			const look = JSON.parse(JSON.stringify(Papers.look)), kept = {}
			for (const n in look.kept ?? {}) { kept[n === name ? to : n] = look.kept[n]; if (look.kept[n]?.wallpaper) look.kept[n].wallpaper = swap(look.kept[n].wallpaper) }
			look.kept = kept
			if (look.wallpaper) look.wallpaper = swap(look.wallpaper)
			if (look.name === name) look.name = to
			write(next)
			Papers.put(look)
			Papers.refresh()
		}
		if (moved) done()
		else Papers.run(["sh", "-c", '[ -d "$1" ] && ! [ -e "$2" ] && mv -- "$1" "$2"; printf ok', "sh", Papers.folderOf(name), Papers.folderOf(to)], done)
	}

	// takes one away; its pictures go to the theme that is nearest to them
	function drop(name) {
		const looks = all()
		if (!looks) return
		const homeless = Papers.list.filter(p => p.own && p.look === name)
		if (Settings.look.name === name) Papers.wear(Hues.near(name) || Object.keys(Look.shipped)[0])
		delete looks[name]
		write(looks)
		const look = JSON.parse(JSON.stringify(Papers.look))
		if (look.kept?.[name]) { delete look.kept[name]; Papers.put(look) }
		if (homeless.length) Sorter.settle(homeless); else Papers.refresh()
	}

	FileView { id: file; path: root.path; blockLoading: true; printErrors: false; watchChanges: true; onFileChanged: reload(); atomicWrites: true }
}
