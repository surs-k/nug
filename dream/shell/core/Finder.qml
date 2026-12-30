pragma Singleton

// What the launcher finds while you type: programs, open windows, things the
// desktop can do, settings, sums, a timer, and at the end your files and the web.
// A find is { name, about, icon or glyph, keys, app, run }.

import QtQuick
import Quickshell
import qs.settings

Singleton {
	id: root

	// ---- things to do ------------------------------------------------------------
	// main: these come first when their name fits, before a program called alike
	function things() {
		const flip = (on, what, glyph, words, act) => ({ name: what + (on ? " off" : " on"), glyph: glyph, words: words, run: () => { Ui.close(); KeyList.act(act) } })
		const page = (name, glyph, words, where) => ({ name: name, glyph: glyph, words: words, main: true, run: () => Ui.show("Home", where) })
		return [
			{ name: "Settings", glyph: "tune", words: "options preferences change", id: "settings", main: true, run: () => Ui.openSettings() },
			page("Network", "wifi", "wifi wi-fi wireless internet ethernet connection", "network"),
			page("Bluetooth", "bluetooth", "headphones wireless devices pair", "bluetooth"),
			page("Sound", "volume_up", "volume speaker headphones microphone output audio", "sound"),
			page("Calendar", "calendar_month", "date day month week today", "calendar"),
			...(Vpn.there ? [page("VPN", "shield_lock", "mullvad private protected country", "vpn")] : []),
			{ name: "Lock", glyph: "lock", words: "screen away", id: "lock", main: true, run: () => Session.lock() },
			{ name: "Sleep", glyph: "bedtime", words: "suspend standby", main: true, run: () => Session.sleep() },
			{ name: "Log out", glyph: "logout", words: "leave sign out quit", main: true, run: () => Ui.show("Power", "logout") },
			{ name: "Restart", glyph: "restart_alt", words: "reboot again", main: true, run: () => Ui.show("Power", "restart") },
			{ name: "Shut down", glyph: "power_settings_new", words: "shutdown power off turn poweroff", id: "power", main: true, run: () => Ui.show("Power", "off") },
			flip(Modes.night, "Night light", "nightlight", "warm colours red blue eyes evening", "night"),
			flip(Modes.quiet, "Quiet", "notifications_off", "do not disturb silent notifications", "quiet"),
			flip(Modes.awake, "Stay awake", "coffee", "caffeine sleep lock idle", "awake"),
			flip(Modes.game, "Game mode", "sports_esports", "gaming play", "game"),
			{ name: "Next look", glyph: "palette", words: "theme style colours", run: () => { Ui.close(); KeyList.act("look.next") } },
			{ name: "Update the computer", glyph: "system_update_alt", words: "updates upgrade pacman flatpak", about: Updates.count > 0 ? Updates.count + (Updates.count === 1 ? " update waits" : " updates wait") : "", run: () => Updates.update() }
		]
	}
	// for what is in the key list: a sign, more words, and what you would call it in one word
	readonly property var more: ({
		home: ["home", "control centre switches", "Home"], notices: ["notifications", "messages alerts", "Notifications"], clipboard: ["content_paste", "paste history", "Clipboard"],
		find: ["search", "documents folder", "Search files"], looks: ["palette", "theme style", "Look"], wallpapers: ["wallpaper", "background picture", "Wallpaper"], try: ["style", "looks theme options glass corners icons lock", "Try the looks"],
		keys: ["keyboard", "shortcuts help", "Keys"], computer: ["monitoring", "processes btop memory processor force quit internet speed busy slow end", "Task manager"], full: ["fullscreen", "maximise", "Fullscreen"], pin: ["keep", "always on top"], float: ["picture_in_picture", "floating"],
		close: ["close", "quit"], kill: ["dangerous", "force quit stuck frozen"], split: ["splitscreen", "layout"], group: ["tab_group", "tabs"], see: ["opacity", "see-through transparent opacity blur"], muteWindow: ["volume_off", "silent"],
		aside: ["move_down", "hide minimise away"], asideShow: ["move_up", "minimised hidden"], spaceEmpty: ["add_box", "new workspace"], pc: ["computer", "remote stream moonlight laptop switch"], spaceNext: ["arrow_forward"], spaceBack: ["arrow_back"],
		shotPart: ["screenshot_region", "snip capture", "Screenshot"], shotScreen: ["screenshot_monitor", "screenshot capture"], shotAll: ["screenshot_monitor", "screenshot capture all"], shotWords: ["document_scanner", "ocr text read"],
		record: ["videocam", "film video capture", "Record"], colour: ["colorize", "color picker eyedropper", "Colour"], zoom: ["zoom_in", "bigger magnify"], wallNext: ["wallpaper", "background"], wallBack: ["wallpaper", "background"],
		brighter: ["brightness_high", "brightness screen light"], darker: ["brightness_low", "brightness screen dim"], louder: ["volume_up", "volume"], softer: ["volume_down", "volume"], mute: ["volume_off", "silent", "Mute"],
		mic: ["mic_off", "mute microphone"], play: ["play_pause", "music"], next: ["skip_next", "music song"], previous: ["skip_previous", "music song"]
	})
	readonly property var listed: {
		const not = ["launcher", "spaceWheel", "spaceWheelBack", "settings", "lock", "power", "logout", "game"]
		return KeyList.all.filter(k => k.name !== "" && !k.series && !k.mouse && !not.includes(k.id) && !(k.does.startsWith("app ")) && !(k.group === "Programs" && Apps.every.some(a => Apps.starts(a, k.does.replace(/^\S+ /, "")))))
			.map(k => ({ id: k.id, name: k.group === "Windows" ? "Window: " + k.name.charAt(0).toLowerCase() + k.name.slice(1) : k.name, glyph: more[k.id]?.[0] ?? "bolt", words: more[k.id]?.[1] ?? "", short: more[k.id]?.[2] ?? "", group: k.group, run: () => root.perform(k.does) }))
	}
	function caps(id) { const k = KeyList.find(id); return k?.keys.length ? KeyList.pretty(k.keys[0], k.series) : [] }

	// does what a line of the key list says, see hypr/parts/keys.lua
	function perform(does) {
		const m = /^(\S+)\s*(.*)$/.exec(does) ?? ["", "", ""], rest = m[2]
		if (m[1] === "open") { const p = rest.split("."); return Ui.show(p[0], p[1]) }
		Ui.close()
		if (m[1] === "do") KeyList.act(rest)
		else if (m[1] === "app" && Settings.apps[rest]) Apps.shell("exec " + Settings.apps[rest], rest)
		else if (m[1] === "run") Apps.shell("exec " + rest, rest.split(" ").pop())
		else if (m[1] === "sh") Quickshell.execDetached(["env", "-u", "QT_QPA_PLATFORM", "QT_QPA_PLATFORMTHEME=gtk3", "sh", "-c", rest])
		else if (m[1] === "lua") { after.code = rest; after.restart() }
	}
	Timer { id: after; property string code; interval: 80; onTriggered: Hypr.run(code) }      // the window in use has the keyboard again

	// ---- finding ---------------------------------------------------------------------
	function fit(name, words, q) {
		const s = Apps.fit(name, q)
		return s >= 60 || q.length < 2 ? s : Math.max(s, ...words.split(" ").map(w => w === q ? 62 : w.startsWith(q) ? 56 : 0))
	}
	function find(text, most) {
		const said = text.trim(), q = Apps.clean(said)
		if (q === "") return []
		const first = [], out = [], last = []
		const n = Sums.work(said)
		if (n) first.push({ name: n.text, glyph: "calculate", about: "Enter copies it", run: () => copy(n.value) })
		first.push(...timer(q))
		if (/^(https?:\/\/)?([\w-]+\.)+[a-z]{2,}(:\d+)?(\/\S*)?$/i.test(said) && !Apps.every.some(a => Apps.clean(a.name) === q))
			last.push({ name: "Open " + said, glyph: "public", about: "Web address", run: () => web(/^https?:/i.test(said) ? said : "https://" + said) })

		for (const [s, a, what] of Apps.rank(said)) out.push([s, { name: a.name, icon: a.icon || "none", about: what, app: a, run: () => { Ui.close(); Apps.start(a) } }])
		for (const w of Wins.recent) {
			const s = Math.max(Apps.fit(Wins.title(w), q) * 0.92, Apps.fit(Wins.name(w), q) * 0.86)
			if (s > 30) out.push([s, { name: Wins.title(w), icon: Wins.icon(w), about: Wins.aside(w) ? "Go to, put aside" : "Go to, workspace " + w.workspace.name, run: () => Wins.go(w) }])
		}
		for (const t of things()) {
			const s = fit(t.name, t.words, q) * (t.main ? 1 : 0.86)
			if (s > 0) out.push([s, { name: t.name, glyph: t.glyph, about: t.about ?? "", keys: t.id ? caps(t.id) : [], run: t.run }])
		}
		for (const t of listed) {
			const s = Math.max(fit(t.name, t.words, q) * 0.84, Apps.fit(t.short, q) * 0.95)
			if (s > 0) out.push([s, { name: t.name, glyph: t.glyph, about: t.group, keys: caps(t.id), run: t.run }])
		}
		if (q.length > 1) for (const h of settings(said)) {
			if (h.page === "keys" && h.at) continue
			out.push([Math.max(Apps.fit(h.name, q), 45) * 0.7, { name: h.name, glyph: h.icon, about: "Settings", run: () => { Ui.close(); Way.show(h.page, h.at, true); Ui.settings = true } }])
		}
		// three words or a question are for the web, not the name of a file
		if (q.length > 1 && q.split(/\s+/).length < 3 && !q.endsWith("?")) last.push({ name: "Find files named “" + said + "”", glyph: "search", about: "", run: () => Ui.page = "files" })
		last.push({ name: "Search the web for “" + said + "”", glyph: "travel_explore", about: "", run: () => web("https://duckduckgo.com/?q=" + encodeURIComponent(said)) })
		out.sort((a, b) => b[0] - a[0])
		const good = out.filter(o => o[0] >= Math.min(48, out[0][0] * 0.55))       // a weak find beside a good one only stands in the way
		return first.concat(good.slice(0, Math.max(1, most - first.length - last.length)).map(o => o[1]), last)
	}
	function settings(text) { try { return Catalog.find(text).slice(0, 5) } catch (e) { return [] } }

	function copy(what) { Quickshell.clipboardText = what; Ui.close(); Ui.tell("Word", { icon: "content_copy", text: "Copied" }) }
	function web(address) { Ui.close(); Apps.run([...Settings.apps.browser.split(" ").filter(w => w), address], "browser") }

	// ---- "timer 10", "timer 90 s", "timer 1 h 30", "20 min timer" --------------------
	function timer(q) {
		if (!"timer".startsWith(q.split(" ")[0]) && !q.endsWith("timer")) return []
		if (q.length < 3) return []
		const entry = m => ({ name: "Timer, " + Timers.words(m * 60000), glyph: "timer", about: "Until " + Settings.time(new Date(Date.now() + m * 60000)), run: () => { Ui.close(); Timers.begin(m) } })
		const m = /^(?:timer\s+)?(\d+(?:\.\d+)?)\s*(s|sec|seconds?|m|min|minutes?|h|hours?)?(?:\s*(\d+)\s*(?:m|min|minutes?)?)?(?:\s+timer)?$/.exec(q)
		if (m && q.includes("timer")) {
			const unit = (m[2] ?? "m").charAt(0), min = Number(m[1]) * (unit === "s" ? 1 / 60 : unit === "h" ? 60 : 1) + Number(m[3] ?? 0)
			return min > 0 && min <= 1440 ? [entry(min)] : []
		}
		if (!"timer".startsWith(q)) return []
		if (Timers.running) return [
			{ name: "Stop the timer", glyph: "timer_off", about: Timers.left + " left", run: () => { Ui.close(); Timers.stop() } },
			{ name: Timers.paused ? "Let the timer go on" : "Pause the timer", glyph: Timers.paused ? "play_arrow" : "pause", about: "", run: () => { Ui.close(); Timers.flip() } }
		]
		return [5, 10, 25].map(entry)
	}
}
