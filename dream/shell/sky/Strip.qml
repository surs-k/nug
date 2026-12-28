// A straight piece of line as long as this is wide: stardust, or the dashes of a star chart.

import QtQuick

Item {
	id: root
	property string way: "dust"            // or "chart"
	property real loose: 0                 // stardust: 1 just strewn, 0 settled
	property int turn: 0                   // so two pieces side by side don't look the same

	component Tiles: Image {
		y: -height / 2
		width: root.width
		fillMode: Image.TileHorizontally
		horizontalAlignment: Image.AlignLeft
		mirror: root.turn % 2 === 1
		mirrorVertically: root.turn % 4 > 1
		antialiasing: true
		visible: opacity > 0.01
	}
	Tiles { height: 24; source: root.way === "dust" ? "dust.png" : ""; opacity: 1 - root.loose }
	Tiles { height: 24; source: root.way === "dust" ? "loose.png" : ""; opacity: Math.min(1, root.loose * 1.4) }
	Tiles { height: 5; source: root.way === "chart" ? "dash.png" : ""; mirror: false }
}
