pragma Singleton

// The network, from NetworkManager: the cable, the Wi-Fi in reach, and joining one.
// Never shows, keeps or logs an address or a password.

import QtQuick
import Quickshell
import Quickshell.Networking

Singleton {
	id: root

	readonly property var devices: [...Networking.devices.values]
	readonly property var ports: devices.filter(d => d.type === DeviceType.Wired)
	readonly property var cable: ports.find(d => d.connected) ?? null
	readonly property var wifi: devices.find(d => d.type === DeviceType.Wifi) ?? null
	readonly property bool wifiOn: Networking.wifiEnabled
	readonly property bool wifiHeld: !Networking.wifiHardwareEnabled                                       // a key on the computer holds it off
	readonly property var now: wifi ? [...wifi.networks.values].find(n => n.connected) ?? null : null      // the Wi-Fi in use
	readonly property var trying: wifi ? [...wifi.networks.values].find(n => n.state === ConnectionState.Connecting) ?? null : null
	readonly property bool online: cable !== null || now !== null
	readonly property bool portal: online && Networking.connectivity === NetworkConnectivity.Portal        // a hotel or café that wants you to sign in
	readonly property bool limited: online && !portal && (Vpn.blocks || Networking.connectivity === NetworkConnectivity.Limited || Networking.connectivity === NetworkConnectivity.None)
	readonly property string trouble: portal ? "Sign-in needed" : !limited ? "" : Vpn.blocks ? "Blocked by the VPN" : "No internet"

	readonly property string icon: cable ? "lan" : now ? (level(now) === 3 ? "wifi" : "wifi_2_bar") : trying ? "wifi_find" : wifi && !wifiOn ? "wifi_off" : "link_off"
	readonly property string name: cable ? "Wired" : wifi ? "Wi-Fi" : "Network"
	readonly property string state: online && Vpn.blocks ? "Blocked by VPN" : trouble || (cable ? "Connected" : now ? now.name : trying ? "Connecting…" : wifi && !wifiOn ? "Off" : "Not connected")

	function level(n) { const s = n?.signalStrength ?? 0; return s > 0.66 ? 3 : s > 0.33 ? 2 : 1 }
	function bars(n) { return ["wifi_1_bar", "wifi_2_bar", "wifi"][level(n) - 1] }
	function pace(d) { const m = d?.linkSpeed ?? 0; return m >= 1000 && m < 1e6 ? m / 1000 + " Gbit/s" : m > 0 && m < 1000 ? m + " Mbit/s" : "" }
	function setWifi(on) { Networking.wifiEnabled = on }

	property bool looking: false           // looks for networks only while a page shows them
	onLookingChanged: { look(); if (looking && Networking.canCheckConnectivity) Networking.checkConnectivity() }
	onWifiOnChanged: look()
	onWifiChanged: look()
	function look() { if (wifi) wifi.scannerEnabled = looking && wifiOn }

	// what is in reach: the one in use, then those you know, then the rest; strongest first
	function reach() {
		const rank = n => n.connected || n.state === ConnectionState.Connecting ? 0 : n.known ? 1 : 2
		return (wifi && wifiOn ? [...wifi.networks.values] : []).filter(n => n.name.trim() !== "" && (n.signalStrength > 0 || n.connected))
			.sort((a, b) => rank(a) - rank(b) || level(b) - level(a) || a.name.localeCompare(b.name))
	}
	function locked(n) { return ![WifiSecurityType.Open, WifiSecurityType.Owe, WifiSecurityType.Unknown].includes(n.security) }
	function plain(n) { return !locked(n) || [WifiSecurityType.WpaPsk, WifiSecurityType.Wpa2Psk, WifiSecurityType.Sae].includes(n.security) }     // a password is all it takes

	// ---- joining one ----------------------------------------------------------
	property var joining: null
	property string failed: ""             // the name of the last one that did not work, and why
	property string why: ""
	property bool badWord: false           // it was the password
	property bool fresh: false             // it was new, so a try that fails leaves nothing behind
	property bool begun: false

	function join(n, word) {
		failed = ""; begun = false; fresh = !n.known; joining = n
		patience.restart()
		if (word) n.connectWithPsk(word); else n.connect()
	}
	function stop(n) {
		if (joining === n) { joining = null; patience.stop() }
		if (n.state === ConnectionState.Connecting) wifi.disconnect()       // a network itself can only be left once it is in use
		if (fresh && n.known && !n.connected) n.forget()
	}
	function fail(reason) {
		const n = joining
		if (!n) return
		joining = null; patience.stop()
		why = reason === ConnectionFailReason.NoSecrets ? "That password did not work" : reason === ConnectionFailReason.WifiAuthTimeout ? "No answer. Check the password"
			: reason === ConnectionFailReason.WifiNetworkLost ? "Out of reach now" : "It did not connect"
		badWord = reason === ConnectionFailReason.NoSecrets || reason === ConnectionFailReason.WifiAuthTimeout
		failed = n.name
		if (fresh && n.known) n.forget()
	}
	Connections {
		target: root.joining
		function onConnectionFailed(reason) { root.fail(reason) }
		function onStateChanged() {
			const s = root.joining.state
			if (s === ConnectionState.Connecting) root.begun = true
			else if (s === ConnectionState.Connected) { root.joining = null; patience.stop() }
			else if (s === ConnectionState.Disconnected && root.begun) late.restart()       // the reason can come a moment later
		}
	}
	Timer { id: late; interval: 400; onTriggered: root.fail(-1) }
	Timer { id: patience; interval: 8000; onTriggered: if (!root.begun) root.fail(-1) }    // it never even started

	// networks that want more than a password are set up in NetworkManager's own window, if it is here
	readonly property var editor: Who.app(["nm-connection-editor"])
	readonly property bool canSetUp: editor !== null
	function setUp() { Ui.close(); Apps.start(editor) }

	// the page a hotel or café shows before it lets you in; plain http, so they can answer with it
	function signIn() { Ui.close(); Apps.shell(Settings.apps.browser + " http://ping.archlinux.org/nm-check.txt", "browser") }
}
