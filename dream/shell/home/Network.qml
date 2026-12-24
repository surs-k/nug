// Network: the cable, the Wi-Fi in reach, and joining one. A click joins; a
// network that wants a password unfolds a line to type it in. It looks for
// networks only while this page is open.

import QtQuick
import Quickshell
import Quickshell.Networking
import qs.core
import qs.parts

Column {
	id: root
	spacing: 4
	readonly property real room: (Window.height || 700) - 42 - 20 - 44          // what a page may take, below its title
	property var open: null                // the network that is unfolded
	property var list: []                  // stands still while you are busy with one of them
	property bool waited: false
	readonly property var reach: Net.reach()
	readonly property bool held: open !== null || Net.joining !== null
	onReachChanged: sort()
	onHeldChanged: sort()
	function sort() { list = held ? [...list.filter(n => n && reach.includes(n)), ...reach.filter(n => !list.includes(n))] : reach; if (open && !list.includes(open)) open = null }

	Component.onCompleted: { sort(); Net.failed = ""; Net.looking = true }
	Component.onDestruction: Net.looking = false
	Timer { running: true; interval: 6000; onTriggered: root.waited = true }
	Keys.onEscapePressed: e => { if (open) shut(); else e.accepted = false }
	Keys.onPressed: e => Arrows.go(e, root)

	function shut() { const n = open; open = null; for (let i = 0; i < rows.count; i++) if (rows.itemAt(i)?.modelData === n) rows.itemAt(i).line.forceActiveFocus() }
	function press(n) {
		if (n.connected || open === n || (!n.known && Net.locked(n)) || !Net.plain(n)) flip(n)
		else if (Net.joining === null) { open = null; Net.join(n) }
	}
	function flip(n) { if (open === n) shut(); else open = n }
	Connections {
		target: Net
		function onFailedChanged() { const n = Net.failed && root.list.find(n => n.name === Net.failed); if (n && Net.locked(n)) root.open = n }
		function onNowChanged() { if (Net.now && Net.now === root.open) root.shut() }
	}

	PageHead { title: "Network"; onBack: Ui.page = "" }

	// ---- how it stands ---------------------------------------------------------
	Fact {
		visible: Net.cable !== null || !Net.wifi
		icon: Net.cable ? "lan" : "link_off"
		title: Net.cable ? "Wired" : Net.ports.length ? "Not connected" : "No network found"
		about: Net.cable ? (Net.trouble || "Connected") : Net.ports.length ? "Plug in a network cable." : "This computer has no network card that works."
		aboutColor: Net.cable && Net.trouble ? Look.warn : Look.text2
		Label { visible: text !== ""; text: Net.pace(Net.cable); font.pixelSize: Look.small; color: Look.text2; rightPadding: 4 }
	}
	Rectangle {
		visible: Net.portal
		width: parent.width
		height: ask.height
		radius: Look.roundCard
		color: Look.card
		Fact {
			id: ask
			icon: "captive_portal"
			title: "Sign in to use it"
			about: Vpn.on || Vpn.busy || Vpn.blocks ? "Switch the VPN off for it, and on again when you are in." : "This network has a page of its own for that, as in a hotel."
			Button { main: true; text: "Sign in"; onTapped: Net.signIn() }
		}
	}
	ListRow {
		visible: Net.online && Vpn.blocks
		icon: "gpp_bad"
		iconColor: Look.warn
		title: "The VPN blocks all traffic"
		about: "See why, and switch it off"
		onTapped: Ui.page = "vpn"
		Icon { name: "chevron_right"; size: 18; color: Look.text2 }
	}

	// ---- Wi-Fi --------------------------------------------------------------------
	Fact {
		visible: Net.wifi !== null
		icon: Net.wifiOn ? "wifi" : "wifi_off"
		title: "Wi-Fi"
		about: Net.wifiHeld ? "Switched off with a key on the computer" : ""
		Switch { id: power; on: Net.wifiOn; enabled: !Net.wifiHeld; focus: true; Accessible.name: "Wi-Fi"; onFlipped: to => Net.setWifi(to) }
	}
	Scroll {
		visible: Net.wifi !== null && Net.wifiOn
		width: parent.width
		most: Math.max(200, Math.min(520, root.room - y))
		spacing: 2
		Repeater {
			id: rows
			model: ScriptModel { values: root.list }
			Fold {
				id: line
				required property var modelData
				required property int index
				readonly property var n: modelData
				readonly property bool busy: n?.state === ConnectionState.Connecting || Net.joining === n
				readonly property bool bad: !busy && Net.failed !== "" && Net.failed === n?.name
				readonly property bool handy: !!n && (n.connected || n.known) && !busy          // there is something to do with it besides joining
				readonly property bool typing: !!n && Net.plain(n) && Net.locked(n) && !n.connected && (!n.known || bad)
				open: root.open === n
				icon: Net.bars(n)
				pale: "wifi"
				iconColor: n?.connected ? Look.accentText : Look.text2
				title: n?.name ?? ""
				strong: n?.connected ?? false
				about: busy ? "Connecting…" : n?.connected ? (Net.trouble || "Connected") : bad ? Net.why : ""
				aboutColor: bad ? Look.bad : n?.connected && Net.trouble ? Look.warn : Look.text2
				trailing: [
					Label { visible: text !== ""; text: !line.n || line.busy || line.n.connected ? "" : line.n.known ? "Saved" : Net.locked(line.n) ? "" : "Open"; font.pixelSize: Look.small; color: Look.text2; rightPadding: line.handy ? 0 : 7; anchors.verticalCenter: parent?.verticalCenter },
					Icon { visible: !!line.n && Net.locked(line.n) && !line.handy && !line.busy; name: "lock"; size: 18; width: 32; color: Look.text2; anchors.verticalCenter: parent?.verticalCenter },
					IconButton { visible: line.handy; width: 32; height: 32; icon: line.open ? "expand_less" : "expand_more"; color: Look.text2; tip: line.open ? "Less" : "More"; onTapped: root.flip(line.n) },
					IconButton { visible: line.busy; width: 32; height: 32; size: 18; icon: "close"; color: Look.text2; tip: "Stop"; onTapped: Net.stop(line.n) }
				]
				onTapped: root.press(n)
				onMenu: if (n.known || n.connected) root.flip(n)
				Component.onCompleted: if (index === 0 && !root.waited) line.line.focus = true
				onOpenChanged: if (open) Qt.callLater(() => line.typing ? field.input.forceActiveFocus() : first.visible ? first.forceActiveFocus() : null)
				onBadChanged: if (bad && open) Qt.callLater(() => { field.wrong = Net.badWord; field.input.forceActiveFocus(); field.input.selectAll() })

				function go() {
					if (field.text === "") return
					if (field.text.length < 8 && n.security !== WifiSecurityType.Sae) { field.wrong = true; tooShort.visible = true; return }
					tooShort.visible = false
					Net.join(n, field.text)
				}
				Row {
					visible: line.typing || (line.busy && line.open)
					width: parent.width
					spacing: 8
					enabled: !line.busy
					Field { id: field; width: parent.width - join.width - 8; hidden: true; hint: "Password"; onAccepted: line.go(); input.onTextEdited: tooShort.visible = false }
					Button { id: join; height: field.height; main: true; text: "Connect"; enabled: field.text !== ""; onTapped: line.go() }
				}
				Label { id: tooShort; visible: false; width: parent.width; text: "A Wi-Fi password has at least 8 characters."; color: Look.bad; font.pixelSize: Look.small; wrapMode: Text.Wrap }
				Label { visible: !!line.n && !Net.plain(line.n) && !line.n.known; width: parent.width; text: "This one wants a name or a certificate too, as at work or a school."; color: Look.text2; font.pixelSize: Look.small; wrapMode: Text.Wrap }
				Row {
					visible: !line.typing && !line.busy
					spacing: 8
					Button {
						id: first
						visible: !!line.n && (line.n.connected || line.n.known || Net.canSetUp)
						text: !line.n ? "" : line.n.connected ? "Disconnect" : line.n.known ? "Connect" : "Set it up"
						onTapped: { const n = line.n; if (n.connected) { root.shut(); n.disconnect() } else if (n.known) { root.shut(); Net.join(n) } else Net.setUp() }
					}
					Button { visible: line.n?.known ?? false; text: "Forget"; onTapped: { const n = line.n; root.shut(); n.forget() } }
				}
			}
		}
	}
	Label {
		visible: Net.wifi !== null && Net.wifiOn && root.list.length === 0
		width: parent.width
		height: 44
		leftPadding: 44
		text: root.waited ? "No networks in reach" : "Looking for networks…"
		color: Look.text2
	}
}
