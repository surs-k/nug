// The small label that names the thing you rest on. One per window.

import QtQuick
import QtQuick.Effects
import qs.core

Item {
	id: root
	required property Item within          // what it must stay inside of
	readonly property Item who: Ui.tipFor && Ui.tipFor.Window.window === root.Window.window ? Ui.tipFor : null
	property string words: ""
	property string key: ""
	property point spot
	property bool above: false

	z: 1000
	visible: opacity > 0
	opacity: who ? 1 : 0
	Behavior on opacity { NumberAnimation { duration: Look.quick } }

	onWhoChanged: if (who) {
		words = who.tip; key = who.tipKey ?? ""
		const p = who.mapToItem(root.parent, who.width / 2, who.height)
		above = p.y + 44 > within.y + within.height && within.height > 200
		spot = above ? Qt.point(p.x, p.y - who.height) : p
	}
	x: Math.round(Math.max(8, Math.min((parent?.width ?? 0) - width - 8, spot.x - width / 2)))
	y: Math.round(above ? spot.y - height - 8 : spot.y + 8)
	width: row.implicitWidth + 20
	height: 30

	RectangularShadow { anchors.fill: body; radius: body.radius; blur: 12; offset.y: 3; color: Look.shadow }
	Rectangle { id: body; anchors.fill: parent; radius: Look.round === 0 ? 0 : 8; color: Look.mix(Look.base, Look.text, Look.dark ? 0.09 : 0.0); border { width: 1; color: Look.line } }
	Row {
		id: row
		anchors.centerIn: parent
		spacing: 10
		Label { text: root.words; font.pixelSize: Look.small }
		Label { visible: text !== ""; text: root.key; font.pixelSize: Look.small; color: Look.text2 }
	}
}
