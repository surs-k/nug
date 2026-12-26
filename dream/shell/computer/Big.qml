// A number to read from afar, and small beside it what it counts.

import QtQuick
import qs.core
import qs.parts

Row {
	id: root
	property var of: ["", ""]              // [number, unit], as core/Load.qml gives them
	property string icon: ""
	property string more: ""               // a few quieter words after it
	property bool bare: false              // without the unit
	spacing: 5
	Icon { visible: root.icon !== ""; anchors.bottom: number.bottom; anchors.bottomMargin: Math.round(number.height * 0.2); name: root.icon; size: 18; color: Look.text2 }
	Label { id: number; text: root.of[0]; even: true; font.pixelSize: Math.round(28 * Look.k); font.weight: Font.Medium }
	Label { anchors.baseline: number.baseline; visible: !root.bare && text !== ""; text: root.of[1]; color: Look.text2 }
	Label { anchors.baseline: number.baseline; visible: text !== ""; leftPadding: root.of[1] === "%" ? 7 : 0; text: root.more; color: Look.text2; font.pixelSize: root.of[1] === "%" ? Look.small : Look.normal }
}
