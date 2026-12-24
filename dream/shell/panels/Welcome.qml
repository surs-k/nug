// The first greeting: four short steps, each done by trying it. It comes once,
// on the first start, and again from Settings, About. Skip leaves it at any step.

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.core
import qs.parts
import qs.settings

PanelWindow {
	id: root
	signal done()
	property int step: 0
	property bool tried: false             // you did it: the next step comes when you are through
	readonly property var steps: [
		{ view: "Home", id: "home", title: "This is your island", text: "The time, always at the " + (Settings.island.side === "bottom" ? "bottom" : "top") + " of the screen. Rest on it to see more, click it to open it.", does: "opens it too" },
		{ view: "Launcher", id: "launcher", title: name("launcher") + " finds everything", text: "Press it and type a few letters: a program, a file, a setting, a sum.", does: "try it now" },
		{ view: "AllKeys", id: "keys", title: name("keys") + " shows all keys", text: "So there is no key you have to remember.", does: "try it now" },
		{ view: "", id: "", title: "Choose a look", text: "The whole desktop changes with it. There are more in Settings, on the page Look.", does: "" }
	]
	function name(id) { return keys(id).join(" ") || "One key" }
	readonly property var now: steps[step]
	readonly property bool last: step === steps.length - 1
	function next() { tried = false; if (last) done(); else step++ }

	// the shortest way to it, as it is set now
	function keys(id) { const k = [...(KeyList.find(id)?.keys ?? [])].sort((a, b) => a.length - b.length)[0]; return k ? KeyList.pretty(k, "") : [] }

	Connections {
		target: Ui
		function onOpenChanged() { if (root.now.view !== "" && Ui.open === root.now.view) root.tried = true }
		function onClosing(view) { if (root.tried && view === root.now.view) forth.restart() }
	}
	Timer { id: forth; interval: 350; onTriggered: if (Ui.open === "") root.next() }

	screen: Ui.here()
	color: "transparent"
	anchors.bottom: Settings.island.side !== "bottom"
	anchors.top: Settings.island.side === "bottom"
	margins { bottom: Math.round((screen?.height ?? 1080) * 0.04); top: Math.round((screen?.height ?? 1080) * 0.04) }
	implicitWidth: card.width + 64
	implicitHeight: card.height + 64
	exclusionMode: ExclusionMode.Ignore
	WlrLayershell.namespace: "dream-welcome"
	WlrLayershell.layer: WlrLayer.Top
	WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
	mask: Region { item: card }

	RectangularShadow { anchors.fill: card; radius: card.radius; blur: 28; offset.y: 6; color: Look.shadow; opacity: card.opacity }
	Rectangle {
		id: card
		anchors.centerIn: parent
		width: 500
		height: col.implicitHeight + 40
		radius: Look.roundPanel
		color: Look.solid
		border { width: 1; color: Look.line }
		opacity: 0
		Component.onCompleted: opacity = 1
		Behavior on opacity { NumberAnimation { duration: Look.ease } }

		FocusScope {
			anchors.fill: parent
			focus: true
			Keys.onEscapePressed: root.done()
			Keys.onPressed: e => {
				const way = { [Qt.Key_Right]: 1, [Qt.Key_Down]: 1, [Qt.Key_Tab]: 1, [Qt.Key_Left]: -1, [Qt.Key_Up]: -1, [Qt.Key_Backtab]: -1 }[e.key]
				if (!way) return
				Ui.keyboard = true; e.accepted = true
				;(Window.activeFocusItem ?? go).nextItemInFocusChain(way > 0)?.forceActiveFocus(Qt.TabFocusReason)
			}
			Column {
				id: col
				x: 20; y: 20
				width: parent.width - 40
				spacing: 12
				Item {
					width: parent.width; height: 28
					Label { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 60; text: root.now.title; strong: true; font.pixelSize: Look.title }
					Label { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: (root.step + 1) + " of " + root.steps.length; font.pixelSize: Look.small; color: Look.text2 }
				}
				Label { width: parent.width; text: root.now.text; wrapMode: Text.WordWrap; color: Look.text2; lineHeight: 1.2 }
				Row {
					visible: root.now.id !== "" && caps.words.length > 0
					topPadding: 4
					spacing: 12
					KeyCaps { id: caps; tall: 32; size: Look.normal; words: root.now.id ? root.keys(root.now.id) : [] }
					Label { height: caps.height; text: root.now.does; color: Look.text2 }
				}
				Row {
					visible: root.last
					topPadding: 4
					spacing: 12
					Repeater {
						model: root.last ? Look.names.slice(0, 3) : []
						LookCard { required property string modelData; name: modelData; width: Math.floor((col.width - 24) / 3); onTapped: Papers.wear(modelData) }
					}
				}
				Item {
					width: parent.width; height: Look.target + 8
					Button { y: 8; visible: !root.last; text: "Skip all"; onTapped: root.done() }
					Button { id: go; anchors.right: parent.right; y: 8; focus: true; main: true; text: root.last ? "Done" : "Next"; onTapped: root.next() }
				}
			}
		}
	}
	Component.onCompleted: { Papers.refresh(); go.forceActiveFocus() }
}
