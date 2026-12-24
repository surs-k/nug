pragma Singleton

// Loudspeakers, microphones, and the programs that play or listen, from PipeWire.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

Singleton {
	id: root

	readonly property var nodes: [...Pipewire.nodes.values]
	readonly property PwNode out: Pipewire.defaultAudioSink
	readonly property PwNode mic: Pipewire.defaultAudioSource
	readonly property var outs: nodes.filter(n => n.isSink && !n.isStream && n.audio).sort((a, b) => name(a).localeCompare(name(b)))
	readonly property var mics: nodes.filter(n => !n.isSink && !n.isStream && n.audio && n.type & PwNodeType.Audio).sort((a, b) => name(a).localeCompare(name(b)))
	readonly property var playing: nodes.filter(n => n.isSink && n.isStream && n.audio)                 // programs making sound
	readonly property var taking: nodes.filter(n => !n.isSink && n.isStream && n.audio)
	readonly property var hearing: taking.filter(n => n.properties["stream.monitor"] !== "true"         // programs using the microphone
		&& n.properties["stream.capture.sink"] !== "true" && !/cava|peak|waybar|dream/i.test(n.name) && !/^peak detect/i.test(n.properties["media.name"] ?? ""))

	PwObjectTracker { objects: [...root.outs, ...root.mics, ...root.playing, ...root.taking] }

	readonly property bool there: out?.audio != null
	readonly property real level: out?.audio?.volume ?? 0
	readonly property bool muted: out?.audio?.muted ?? false
	readonly property real micLevel: mic?.audio?.volume ?? 0
	readonly property bool micMuted: mic?.audio?.muted ?? false
	readonly property string icon: iconFor(level, muted)
	readonly property string words: !there ? "No sound" : muted ? "Muted" : Math.round(level * 100) + " %"

	// louder than 100 % only if you switched that on, or it is up there already
	readonly property bool over: Settings.all.sound?.over100 ?? false
	readonly property real top: over || level > 1.005 ? 1.5 : 1
	readonly property real mark: top > 1 ? 1 : NaN

	function iconFor(v, m) { return m || v < 0.005 ? "volume_off" : v < 0.34 ? "volume_mute" : v < 0.67 ? "volume_down" : "volume_up" }
	function set(v) { if (!there) return; out.audio.muted = false; out.audio.volume = Math.max(0, Math.min(top, v)) }
	function step(n) {
		if (!there) return
		set(Math.round(level * 20 + n) / 20); show()
	}
	function mute() { if (there) { out.audio.muted = !muted; show() } }
	function setMic(v) { if (mic?.audio) { mic.audio.muted = false; mic.audio.volume = Math.max(0, Math.min(1, v)) } }
	function flipMic() { if (mic?.audio) mic.audio.muted = !micMuted }
	function muteMic() { if (mic?.audio) { flipMic(); Ui.tell("Word", { icon: micMuted ? "mic_off" : "mic", text: micMuted ? "Microphone off" : "Microphone on" }) } }
	function show() { Ui.tell("Level", { what: "sound" }) }
	function choose(n) { if (n.isSink) Pipewire.preferredDefaultAudioSink = n; else Pipewire.preferredDefaultAudioSource = n }

	// "Built-in Audio Analog Stereo" says too much, and a screen's own name is better than its card's
	function name(n) {
		if (!n) return ""
		const about = n.description || n.nickname || n.name, digital = /IEC958/i.test(about) ? ", digital" : ""
		if (/HDMI|DisplayPort/i.test(about + n.name) && n.nickname) return n.nickname
		const short = about.replace(/\s*\(.*?\)|\s*\[.*?\]/g, "").replace(/\s+(Analog|Digital|Pro|Mono|Stereo|Surround|Multichannel|Input|Output|\d\.\d)(?=\s|$)/gi, "").trim()
		return (/^built-?in audio$/i.test(short) ? "Built-in sound" : short || about) + digital
	}
	function glyph(n) {
		const p = n.properties ?? {}, all = [p["device.form-factor"], p["device.icon-name"], n.name, n.description, n.nickname].join(" ").toLowerCase()
		return !n.isSink ? (/headset|headphone/.test(all) ? "headset_mic" : /webcam|camera/.test(all) ? "videocam" : "mic")
			: /headset|headphone|earbud|buds|airpods|arctis/.test(all) ? "headphones" : /hdmi|displayport/.test(all) ? "monitor" : /blue/.test(all) ? "speaker" : "volume_up"
	}

	// ---- per program: one entry each, however many streams it has -------------------
	function programs() { return gather(playing) }
	function listeners() { return gather(hearing) }
	function gather(list) {
		const by = {}
		for (const n of list) { const w = owner(n); if (!by[w.key]) by[w.key] = Object.assign(w, { nodes: [] }); by[w.key].nodes.push(n) }
		return Object.values(by).sort((a, b) => a.name.localeCompare(b.name))
	}
	function owner(n) {
		const p = n.properties ?? {}, bin = (p["application.process.binary"] ?? "").split("/").pop(), said = p["application.name"] || p["node.name"] || n.name
		const app = Who.app([p["pipewire.access.portal.app_id"], p["application.id"], bin, said, p["application.icon-name"]])
		return { key: app?.id ?? (bin + " " + said), name: app?.name ?? said, icon: app?.icon ?? p["application.icon-name"] ?? "", words: [bin, said, app?.id ?? "", app?.name ?? "", p["pipewire.access.portal.app_id"] ?? ""],
			pids: [p["application.process.id"], p["pipewire.sec.pid"]].map(Number).filter(v => v > 1) }
	}
	function loud(prog) { return Math.max(0, ...prog.nodes.map(n => n.audio?.volume ?? 0)) }
	function silent(prog) { return prog.nodes.every(n => n.audio?.muted ?? true) }
	function setLoud(prog, v) { for (const n of prog.nodes) if (n.audio) { n.audio.muted = false; n.audio.volume = Math.max(0, v) } }
	function hush(prog, on) { for (const n of prog.nodes) if (n.audio) n.audio.muted = on }

	// ---- mute the program of the window you are in ------------------------------------
	// Which program that is: the window's own process, anything it started (a video in a
	// terminal), or else the same name. Only numbers go in; nothing of it is kept.
	function muteWindow() { family.running = true }
	Process {
		id: family
		command: ["sh", "-c", "hyprctl -j activewindow; echo; awk '{ sub(/.*\\) /, \"\"); split(FILENAME, f, \"/\"); print \"=\", f[3], $2 }' /proc/[0-9]*/stat 2>/dev/null; pw-cli ls Client 2>/dev/null | awk '$1 == \"id\" { id = $2 + 0 } $1 == \"pipewire.sec.pid\" { gsub(/\"/, \"\", $3); print \"+\", id, $3 }'"]
		stdout: StdioCollector { onStreamFinished: root.muteFamily(text) }
	}
	function muteFamily(text) {
		const above = {}, client = {}          // who started whom; which process a sound belongs to
		let win = {}
		try { win = JSON.parse(text.slice(0, text.indexOf("\n=")).trim() || "{}") } catch (e) {}
		for (const l of text.split("\n")) { const m = /^([=+]) (\d+) (\d+)$/.exec(l); if (m) (m[1] === "=" ? above : client)[m[2]] = Number(m[3]) }
		const under = p => { for (let i = 0; p > 1 && i < 60; i++) { if (p === win.pid) return true; p = above[p] } return false }
		const flat = s => (s ?? "").toLowerCase().replace(/[^a-z0-9]/g, ""), mine = [flat(win.class), flat(win.initialClass), flat((win.class ?? "").split(".").pop())].filter(s => s.length > 2)
		const same = w => { const f = flat(w); return f.length > 2 && mine.some(m => m === f || (Math.min(m.length, f.length) > 4 && (m.includes(f) || f.includes(m)))) }
		const all = win.pid ? programs() : []
		let hit = all.filter(p => p.pids.concat(p.nodes.map(n => client[n.properties["client.id"]])).some(under))
		if (hit.length === 0) hit = all.filter(p => p.words.some(same))
		if (hit.length === 0) { Ui.tell("Word", { icon: "music_off", text: win.pid ? "This window makes no sound" : "No window is in use" }, 2000); return }
		const on = !hit.every(silent)
		for (const p of hit) hush(p, on)
		Ui.tell("Word", { icon: on ? "volume_off" : "volume_up", text: hit.map(p => p.name).join(", "), more: on ? "Muted" : "Sound on" }, 2000)
	}
}
