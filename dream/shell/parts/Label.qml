// Words, in the desktop's own font and colour. Text from other programs is
// always shown as it is, never read as formatting.

import QtQuick
import qs.core

Text {
	property bool strong: false
	property bool even: false              // figures that keep their width, for times and percentages

	color: Look.text
	textFormat: Text.PlainText
	font.family: Look.font
	font.pixelSize: Look.normal
	font.weight: strong ? Font.DemiBold : Font.Normal
	font.features: even ? ({ "tnum": 1 }) : ({})
	elide: Text.ElideRight
	verticalAlignment: Text.AlignVCenter
}
