// One line of the launcher: a picture, a name, and at the end what it is or its key.

import QtQuick
import Quickshell.Widgets
import qs.core

Item {
	id: root
	property var find: null                // { name, about, sub, icon | glyph | picture | tint, keys }
	property int lead: 32                  // how wide the picture's place is
	property bool chosen: false
	property int spare: 0                  // room kept free at the end

	Accessible.role: Accessible.ListItem
	Accessible.name: find ? find.name + (find.about ? ", " + find.about : "") : ""
	Accessible.selected: chosen

	Item {
		id: face
		x: 12
		width: root.lead
		height: parent.height
		AppIcon { anchors.centerIn: parent; visible: !!root.find?.icon; size: 32; icon: root.find?.icon ?? ""; name: root.find?.name ?? ""; at: root.chosen }
		Icon { anchors.centerIn: parent; visible: !root.find?.icon && !!root.find?.glyph && !shot.visible; name: root.find?.glyph ?? ""; size: 22; color: Look.text2 }
		ClippingRectangle {
			id: shot
			anchors.centerIn: parent
			visible: !!root.find?.picture && pic.status === Image.Ready
			width: parent.width
			height: 36
			radius: Look.round === 0 ? 0 : 6
			color: Look.card
			Image { id: pic; anchors.fill: parent; source: root.find?.picture ? "file://" + root.find.picture.split("/").map(encodeURIComponent).join("/") : ""; sourceSize { width: 160; height: 120 } fillMode: Image.PreserveAspectCrop; asynchronous: true }
		}
		Rectangle { anchors.centerIn: parent; visible: !!root.find?.tint; width: 24; height: 24; radius: Look.round === 0 ? 0 : 12; color: root.find?.tint || "transparent"; border { width: 1; color: Look.edge } }
	}
	Column {
		anchors { left: face.right; leftMargin: 12; right: end.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
		Label { width: parent.width; text: root.find?.name ?? ""; font.pixelSize: Look.normal; wrapMode: root.find?.lines ? Text.Wrap : Text.NoWrap; maximumLineCount: root.find?.lines ?? 1; lineHeight: root.find?.lines ? 0.95 : 1 }
		Label { width: parent.width; visible: text !== ""; text: root.find?.sub ?? ""; font.pixelSize: Look.small; color: Look.text2; elide: Text.ElideMiddle }
	}
	Row {
		id: end
		anchors { right: parent.right; rightMargin: 12 + root.spare; verticalCenter: parent.verticalCenter }
		spacing: 4
		Label { visible: text !== "" && !caps.count; width: Math.min(implicitWidth, root.width * 0.42); text: root.find?.about ?? ""; font.pixelSize: Look.small; color: Look.text2; even: true }
		Repeater { id: caps; model: root.find?.keys ?? []; Cap { required property string modelData; text: modelData } }
	}
}
