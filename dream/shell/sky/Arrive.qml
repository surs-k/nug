// What a linked figure opens has come: four of its stars fly out and hold the corners for a
// moment, or a frame of light grows out of the figure. The window itself is there at once
// and waits for nothing. This sheet lies over everything only while a window is awaited.

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.core

PanelWindow {
	id: win
	required property var modelData
	property rect at                       // where the window is
	property real go: 0                    // 0 in the figure, 1 there
	property real strong: 0
	property var from: null                // kept, "Sky.sent" may be the next one already
	readonly property bool frame: Sky.opens === "figure"
	function mix(a, b) { return a + (b - a) * go }

	screen: modelData
	anchors { top: true; bottom: true; left: true; right: true }
	exclusionMode: ExclusionMode.Ignore
	color: "transparent"
	mask: Region {}
	WlrLayershell.layer: WlrLayer.Overlay
	WlrLayershell.namespace: "dream-arrive"

	Connections {
		target: Hyprland
		function onRawEvent(e) {
			const m = e.name === "custom" ? /^dream-window (-?\d+) (-?\d+) (\d+) (\d+)$/.exec(e.data) : null
			if (!m || !Sky.sent) return
			const [x, y, w, h] = m.slice(1).map(Number), s = win.modelData
			if (x + w / 2 < s.x || y + h / 2 < s.y || x + w / 2 > s.x + s.width || y + h / 2 > s.y + s.height) return
			win.from = Sky.sent
			win.at = Qt.rect(x - s.x, y - s.y, w, h)
			fly.restart()
		}
	}
	SequentialAnimation {
		id: fly
		PropertyAction { target: win; property: "strong"; value: 1 }
		NumberAnimation { target: win; property: "go"; from: 0; to: 1; duration: (win.frame ? 190 : 150) * Look.pace; easing.type: Easing.OutCubic }
		NumberAnimation { target: win; property: "strong"; to: 0; duration: 210 * Look.pace; easing.type: Easing.InQuad }
		ScriptAction { script: { win.go = 0; Sky.landed(win.from) } }
	}

	// the frame: out of the figure, or between the four stars
	Rectangle {
		visible: win.strong > 0
		x: win.frame ? win.mix(win.from?.box.x ?? 0, win.at.x) : win.at.x
		y: win.frame ? win.mix(win.from?.box.y ?? 0, win.at.y) : win.at.y
		width: win.frame ? win.mix(win.from?.box.w ?? 0, win.at.width) : win.at.width
		height: win.frame ? win.mix(win.from?.box.h ?? 0, win.at.height) : win.at.height
		radius: Look.round
		color: win.frame ? Look.fade(Look.accentText, 0.07 * win.strong) : "transparent"
		border { width: win.frame ? 2 : 1.6; color: Look.mix(Look.accentText, Look.text, 0.6) }
		opacity: win.strong * (win.frame ? 1 : win.go * win.go)
	}
	Repeater {
		model: win.frame ? 0 : 4
		Item {
			id: one
			required property int index
			readonly property var star: win.from?.stars[index] ?? null
			// in the middle of the rounded corner, not where its tip would be
			readonly property real inset: Look.round * 0.29
			visible: win.strong > 0 && star !== null
			x: win.mix(star?.x ?? 0, index === 0 || index === 3 ? win.at.x + inset : win.at.x + win.at.width - inset)
			y: win.mix(star?.y ?? 0, index < 2 ? win.at.y + inset : win.at.y + win.at.height - inset)
			opacity: win.strong
			scale: 1 + 0.35 * (1 - win.strong)
			Image { x: -34; y: -34; width: 68; height: 68; source: "halo.png" }
			Image { x: -46; y: -46; width: 92; height: 92; source: "sun" + (one.star?.kind ?? 2) + ".png"; mipmap: true }
		}
	}
}
