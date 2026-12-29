// Bluetooth: what is connected, what this computer knows, and finding new
// things. A click connects; the small arrow has the rest.

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import qs.core
import qs.parts

Column {
	id: root
	spacing: 4
	readonly property real room: (Window.height || 700) - 42 - 20 - 44
	property var open: null
	property var follow: null              // the new one being paired: it moves up to the known ones, and the ring with it

	Component.onCompleted: { Bt.failed = ""; Bt.looked = false }
	Component.onDestruction: { Bt.look(false); if (Bt.code) Bt.answer("no"); Bt.clear() }     // a question nobody sees any more
	Keys.onEscapePressed: e => { if (open) open = null; else e.accepted = false }
	Keys.onPressed: e => Arrows.go(e, root)

	function press(d) {
		if (d.connected) flip(d)
		else if (Bt.trying === null) { open = null; follow = d.paired ? null : d; Bt.join(d) }
	}
	function flip(d) { open = open === d ? null : d }

	PageHead {
		title: "Bluetooth"
		onBack: Ui.page = ""
		Switch { on: Bt.on; focus: true; enabled: Bt.there && !Bt.held; anchors.verticalCenter: parent.verticalCenter; Accessible.name: "Bluetooth"; onFlipped: to => Bt.set(to) }
	}
	Fact {
		visible: !Bt.on
		icon: "bluetooth_disabled"
		title: !Bt.there ? "No Bluetooth found" : Bt.held ? "Held off" : "Off"
		about: !Bt.there ? "This computer has none, or its service is not running." : Bt.held ? "Flight mode or a key on the computer holds it off." : "Switch it on to use headphones, a mouse or a phone."
	}

	Scroll {
		visible: Bt.on
		width: parent.width
		most: Math.max(200, Math.min(520, root.room - 52))
		spacing: 2
		Repeater { model: ScriptModel { values: Bt.known } delegate: gadget }
		Fact { visible: Bt.known.length === 0 && Bt.found.length === 0 && !Bt.looking && !Bt.looked; icon: "bluetooth"; title: "Nothing paired yet"; about: "Look for new ones to add headphones, a mouse or a phone." }
		Heading { visible: Bt.found.length > 0; text: "New" }
		Repeater { model: ScriptModel { values: Bt.found } delegate: gadget }
		Fact {
			visible: Bt.looking && Bt.found.length === 0 || !Bt.looking && Bt.looked && Bt.found.length === 0
			icon: "bluetooth_searching"
			title: Bt.looking ? "Looking…" : "Found nothing new"
			about: "Put the device in pairing mode. Often that is a long press on its Bluetooth button."
		}
	}
	Item {
		visible: Bt.on
		width: parent.width
		height: 48
		Button {
			anchors.bottom: parent.bottom
			width: parent.width
			icon: Bt.looking ? "" : "search"
			text: Bt.looking ? "Stop looking" : "Look for new ones"
			onTapped: Bt.look(!Bt.looking)
		}
	}

	Component {
		id: gadget
		Fold {
			id: line
			required property var modelData
			readonly property var d: modelData
			readonly property bool busy: !!d && Bt.busy(d)
			readonly property bool bad: !!d && !busy && Bt.failed !== "" && Bt.failed === d.dbusPath
			readonly property bool weak: !!d && d.connected && d.batteryAvailable && d.battery <= 0.15
			readonly property var code: !!d && d === Bt.trying ? Bt.code : null
			readonly property bool typing: code?.kind === "type"
			onCodeChanged: if (code) Qt.callLater(() => typing ? field.input.forceActiveFocus() : yes.visible ? yes.forceActiveFocus() : null)
			open: !!d && (root.open === d || code !== null || bad)
			icon: d ? Bt.glyph(d) : ""
			iconColor: d?.connected ? Look.accentText : Look.text2
			title: d ? Bt.name(d) : ""
			strong: d?.connected ?? false
			about: !d ? "" : d.state === BluetoothDeviceState.Disconnecting ? "Disconnecting…" : busy ? (Bt.pairing ? "Pairing…" : "Connecting…")
				: bad ? (!d.paired ? "Did not pair" : d.connected ? "Connected, without sound" : "Did not connect") : d.connected ? "Connected" : ""
			aboutColor: bad ? Look.bad : Look.text2
			trailing: [
				Icon { visible: line.weak; name: "battery_alert"; size: 18; color: Look.warn; anchors.verticalCenter: parent?.verticalCenter },
				Label { visible: text !== "" && !line.busy; text: line.d?.connected ? Bt.power(line.d) : ""; even: true; color: line.weak ? Look.warn : Look.text2; font.pixelSize: Look.small; anchors.verticalCenter: parent?.verticalCenter },
				IconButton { visible: !!line.d && line.d.paired && !line.busy; width: 32; height: 32; icon: line.open ? "expand_less" : "expand_more"; color: Look.text2; tip: line.open ? "Less" : "More"; onTapped: root.flip(line.d) }
			]
			Component.onCompleted: if (d && d === root.follow && d.paired) { root.follow = null; line.line.forceActiveFocus() }
			onTapped: if (!busy) root.press(d)
			onMenu: if (d.paired) root.flip(d)
			onOpenChanged: if (open && !code && !bad) Qt.callLater(() => first.forceActiveFocus()); else if (first.activeFocus || last.activeFocus) line.line.forceActiveFocus()
			Row {
				visible: line.typing
				spacing: 8
				Field { id: field; width: line.width - 44 - 12 - 8 - done.width; hint: "The code it shows"; onAccepted: done.tapped() }
				Button { id: done; height: field.height; main: true; text: "Pair"; enabled: field.text !== ""; onTapped: if (field.text !== "") { const t = field.text; field.text = ""; Bt.answer(t) } }
			}
			Label {
				visible: line.code !== null && !line.typing
				width: line.width - 44 - 12
				text: !line.code ? "" : line.code.kind === "same" ? "Does it show " + line.code.text + " too?" : "Type " + line.code.text + " on it, then Enter."
				wrapMode: Text.Wrap
			}
			Row {
				visible: line.code?.kind === "same"
				spacing: 8
				Button { id: yes; main: true; text: "Yes"; onTapped: Bt.answer("yes") }
				Button { text: "No"; onTapped: Bt.answer("no") }
			}
			Label { visible: line.bad; width: line.width - 44 - 12; text: Bt.why; color: Look.text2; font.pixelSize: Look.small; wrapMode: Text.Wrap }
			Row {
				visible: line.code === null && !!line.d && line.d.paired
				spacing: 8
				Button { id: first; text: line.d?.connected ? "Disconnect" : "Connect"; onTapped: { const d = line.d; line.line.forceActiveFocus(); root.open = null; if (d.connected) d.disconnect(); else Bt.join(d) } }
				Button { id: last; text: "Forget"; onTapped: { const d = line.d; (Arrows.near(line.line, "down") ?? Arrows.near(line.line, "up"))?.forceActiveFocus(); root.open = null; d.forget() } }
			}
		}
	}
}
