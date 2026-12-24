// The looks as cards. Each keeps what you changed on it, so trying another one
// loses nothing. One of your own can be taken away again; its pictures then go to the
// theme nearest to them.

import QtQuick
import Quickshell
import qs.core
import qs.parts

Flow {
	id: root
	readonly property int wide: Math.max(2, Math.min(3, Math.floor((width + 12) / 172)))
	spacing: 12
	Component.onCompleted: Papers.refresh()

	Repeater {
		model: ScriptModel { values: [...Look.names] }
		LookCard {
			id: card
			required property string modelData
			readonly property bool own: Look.mine[modelData] !== undefined
			property bool asks: false
			name: modelData
			width: Math.floor((root.width - (root.wide - 1) * 12) / root.wide)
			onTapped: Papers.wear(modelData)

			IconButton {
				visible: card.own && !card.asks && (card.hovered || hovered || card.ringed || activeFocus)
				anchors { right: parent.right; top: parent.top; margins: 10 }
				width: 32; height: 32; size: 18
				rest: Look.mix(Look.base, Look.text, 0.08)
				icon: "delete"
				tip: "Take this look away"
				onTapped: { card.asks = true; no.forceActiveFocus() }
			}
			Rectangle {
				visible: card.asks
				anchors { fill: parent; margins: 6 }
				radius: Math.max(0, Look.roundCard - 6)
				color: Look.mix(Look.base, Look.text, 0.05)
				MouseArea { anchors.fill: parent }
				Column {
					anchors { left: parent.left; right: parent.right; margins: 12; verticalCenter: parent.verticalCenter }
					spacing: 12
					Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Take “" + card.modelData + "” away?" + (Papers.list.some(p => p.own && p.look === card.modelData) ? " Its pictures go to another look." : ""); wrapMode: Text.WordWrap }
					Row {
						anchors.horizontalCenter: parent.horizontalCenter
						spacing: 8
						Button { id: no; text: "Keep"; onTapped: { card.asks = false; card.forceActiveFocus() } }
						Button { id: yes; text: "Take away"; danger: true; onTapped: { Way.leave(yes); OwnLooks.drop(card.modelData) } }
					}
				}
				Keys.onEscapePressed: { card.asks = false; card.forceActiveFocus() }
			}
		}
	}
}
