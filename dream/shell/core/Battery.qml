pragma Singleton

// The battery, on a laptop. It speaks up when you plug in or out, and when it runs low.

import QtQuick
import Quickshell
import Quickshell.Services.UPower

Singleton {
	id: root
	readonly property var d: UPower.displayDevice
	readonly property bool there: (d?.ready ?? false) && d.isLaptopBattery && d.isPresent
	readonly property real level: there ? d.percentage : 1
	readonly property bool plugged: !UPower.onBattery
	readonly property bool charging: there && d.state === UPowerDeviceState.Charging
	readonly property bool full: there && plugged && (d.state === UPowerDeviceState.FullyCharged || level > 0.99)
	readonly property bool low: there && !plugged && level <= 0.15
	readonly property bool empty: there && !plugged && level <= 0.05
	readonly property real watts: there && !plugged ? d.changeRate : 0                   // what the whole computer uses, on battery
	readonly property string icon: charging ? ["battery_charging_20", "battery_charging_30", "battery_charging_50", "battery_charging_60", "battery_charging_80", "battery_charging_90", "battery_charging_full"][Math.min(6, Math.floor(level * 7))]
		: low ? "battery_alert" : ["battery_0_bar", "battery_1_bar", "battery_2_bar", "battery_3_bar", "battery_4_bar", "battery_5_bar", "battery_6_bar", "battery_full"][Math.min(7, Math.floor(level * 8))]
	readonly property string words: Math.round(level * 100) + " %"
	readonly property string left: {
		if (!there) return ""
		if (full) return "Full"
		const s = charging ? d.timeToFull : plugged ? 0 : d.timeToEmpty
		if (!s || s > 360000) return charging ? "Charging" : plugged ? "Plugged in, not charging" : ""
		const all = Math.max(1, Math.round(s / 60)), h = Math.floor(all / 60), m = all % 60
		return "About " + (h ? h + " h " : "") + (m || !h ? m + " min " : "") + (charging ? "until full" : "left")
	}

	// a program that starts late must not be news, so it listens from two seconds on
	property bool awake: false
	Timer { interval: 2000; running: root.there; onTriggered: root.awake = true }
	onPluggedChanged: if (awake) Ui.tell("Word", { icon: plugged ? "power" : icon, text: plugged ? "Plugged in" : "On battery", more: words })
	onLowChanged: if (low) Ui.tell("Word", { icon: "battery_alert", text: "Battery low", more: words + (left ? ", " + left.toLowerCase() : ""), tone: "warn" }, 6000)
	onEmptyChanged: if (empty) Ui.tell("Word", { icon: "battery_alert", text: "Battery almost empty", more: words + ". Plug in now", tone: "bad" }, 12000)
}
