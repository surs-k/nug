// The picture behind everything, one per screen. A new one fades in over the
// old one, and then the old one is let go of. Only the part you see is kept in
// memory, at the size of the screen: a small look at the picture first tells
// how wide and how high it is.

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.core

PanelWindow {
	id: win
	required property var modelData
	readonly property size full: Qt.size(Math.round(width * devicePixelRatio), Math.round(height * devicePixelRatio))
	readonly property string wanted: Look.wallpaper === "" ? "" : Papers.url(Look.wallpaper.slice(7))

	screen: modelData
	anchors { top: true; bottom: true; left: true; right: true }
	exclusionMode: ExclusionMode.Ignore
	color: Look.base
	WlrLayershell.namespace: "dream-wallpaper"
	WlrLayershell.layer: WlrLayer.Background
	mask: Region {}

	onWantedChanged: { reshaped = false; look.restart() }
	onFullChanged: { reshaped = front.opacity === 1; look.restart() }
	property bool reshaped: false            // the same picture in another shape needs no fading
	Timer {                                  // the size of a new screen comes in steps
		id: look
		interval: 30
		running: true
		onTriggered: { probe.source = ""; probe.source = win.wanted; if (win.wanted === "") win.away() }
	}
	Image {
		id: probe
		visible: false
		asynchronous: true
		cache: false
		sourceSize: Qt.size(128, 128)
		fillMode: Image.PreserveAspectFit
		onStatusChanged: {
			if (status === Image.Error) { source = ""; win.away() }
			if (status !== Image.Ready) return
			const wide = implicitWidth / implicitHeight, s = win.full, over = wide > s.width / s.height
			const next = win.front === a ? b : a
			next.source = ""
			next.asked = true
			// a few pixels more than it needs all round: reading a jpg rounds, and left a black edge
			const more = 8, w = over ? (s.height + more) * wide : s.width + more, h = over ? s.height + more : (s.width + more) / wide
			next.sourceSize = over ? Qt.size(0, h) : Qt.size(w, 0)
			next.sourceClipRect = Qt.rect(Math.floor((w - s.width) / 2), Math.floor((h - s.height) / 2), s.width, s.height)
			next.source = source
			source = ""
		}
	}

	property Image front: b
	function away() { front.opacity = 0 }
	component Picture: Image {
		id: pic
		anchors.fill: parent
		fillMode: Image.PreserveAspectCrop
		asynchronous: true
		cache: false
		opacity: 0
		z: win.front === pic ? 1 : 0
		property bool asked: false          // Qt loads a picture again by itself when the scaling changes; that is no new one
		onStatusChanged: if (status === Image.Ready && asked) { asked = false; opacity = 0; win.front = pic; fade.duration = win.reshaped ? 0 : Look.slow; win.reshaped = false; fade.restart() }
		NumberAnimation {
			id: fade
			target: pic; property: "opacity"
			to: 1
			onFinished: if (win.front === pic) { const old = pic === a ? b : a; if (!old.asked) { old.source = ""; old.opacity = 0 } }          // unless the next one is loading in it already
		}
	}
	Picture { id: a }
	Picture { id: b }
}
