// One icon, by name. All names: https://fonts.google.com/icons (style: Rounded)

import QtQuick
import qs.core

Text {
	property string name
	property real size: 20
	property bool fill: false

	text: name
	color: Look.text
	width: size
	height: size
	horizontalAlignment: Text.AlignHCenter
	verticalAlignment: Text.AlignVCenter
	textFormat: Text.PlainText
	font.family: "Material Symbols Rounded"
	font.pixelSize: size
	font.variableAxes: ({ "FILL": fill ? 1 : 0, "wght": size < 20 ? 480 : 430, "GRAD": Look.dark ? -10 : 0, "opsz": Math.max(20, Math.min(48, size)) })
}
