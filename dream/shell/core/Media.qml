pragma Singleton

// What is playing: the player that plays now, or the one that played last.

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

Singleton {
	id: root

	readonly property var all: [...Mpris.players.values].filter(p => p.canControl && !/playerctld/.test(p.dbusName))
	property var now: null
	function choose() { now = all.find(p => p.isPlaying) ?? (all.includes(now) ? now : all.find(p => p.trackTitle)) ?? null }
	readonly property string tells: all.map(p => p.dbusName + p.isPlaying + (p.trackTitle !== "")).join()
	onTellsChanged: choose()
	onAllChanged: choose()
	Component.onCompleted: choose()
	readonly property bool playing: now?.isPlaying ?? false
	readonly property bool there: now !== null && title !== ""
	readonly property string title: now?.trackTitle ?? ""
	readonly property string artist: now?.trackArtist ?? ""
	// only a picture that is already on this computer: a player may name any address on
	// the web, and the desktop itself never goes online for one
	readonly property string art: /^(file:|data:|image:|\/(?!\/))/.test(now?.trackArtUrl ?? "") ? now.trackArtUrl : ""
	readonly property string app: now?.identity ?? ""

	function flip() { if (now?.canTogglePlaying) now.togglePlaying() }
	function next() { if (now?.canGoNext) now.next() }
	function previous() { if (now?.canGoPrevious) now.previous() }

	// ---- how far it is, in seconds. A player tells its position only when asked:
	// whoever shows it calls tick() once a second, and only while it plays ----------
	readonly property real length: now?.lengthSupported && now.length > 0 && now.length < 360000 ? now.length : 0
	readonly property real position: length > 0 && now?.positionSupported ? Math.max(0, Math.min(length, now.position)) : 0
	readonly property bool canSeek: length > 0 && (now?.canSeek ?? false)
	function tick() { now?.positionChanged() }
	function seek(to) { if (canSeek) now.position = to }
	function clock(s) {
		const n = Math.floor(s), h = Math.floor(n / 3600), m = Math.floor(n % 3600 / 60), two = v => String(v).padStart(2, "0")
		return h ? h + ":" + two(m) + ":" + two(n % 60) : m + ":" + two(n % 60)
	}
}
