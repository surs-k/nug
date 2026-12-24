// Updates: how many wait, what they are, and one button. Nothing is installed
// by itself: the button opens a terminal that shows what happens.

import QtQuick
import qs.core
import qs.parts

Column {
	id: root
	spacing: 8
	readonly property real room: Math.min(340, (Window.height || 700) - 42 - 20 - 44 - 64 - 96)          // a line cut in half says there is more
	readonly property var kinds: ({ system: "System", aur: "From the AUR", app: "Apps from Flathub" })
	readonly property var rows: {          // the kinds' names stand between them, if there is more than one
		const out = [], many = new Set(Updates.list.map(u => u.kind)).size > 1
		Updates.list.forEach((u, i) => { if (many && u.kind !== Updates.list[i - 1]?.kind) out.push({ head: kinds[u.kind] }); out.push(u) })
		return out
	}
	Component.onCompleted: Qt.callLater(() => (Updates.count > 0 ? go : again).forceActiveFocus())

	PageHead { title: "Updates"; onBack: Ui.page = "" }

	Fact {
		icon: Updates.problem ? "cloud_off" : Updates.count > 0 ? "system_update_alt" : Updates.looked ? "check_circle" : "update"
		title: Updates.count === 1 ? "1 update waits" : Updates.count > 1 ? Updates.count + " updates wait" : Updates.looked ? "Everything is up to date" : "Not looked yet"
		strong: true
		about: Updates.busy ? "Looking, this can take a minute" : Updates.problem ? Updates.problem
			: Updates.looked ? "Looked " + Updates.when() : Settings.updates.check ? "It looks once a day by itself" : "It only looks when you ask"
		Button { id: again; height: 32; enabled: !Updates.busy; text: Updates.busy ? "Looking" : "Look now"; onTapped: Updates.look() }
	}

	ListView {
		id: view
		visible: Updates.count > 0
		width: parent.width
		height: Math.min(root.room, contentHeight)
		clip: true
		boundsBehavior: Flickable.StopAtBounds
		model: root.rows
		delegate: Item {
			id: line
			required property var modelData
			readonly property string head: modelData.head ?? ""
			readonly property string from: modelData.from ?? ""
			readonly property string to: modelData.to ?? ""
			width: view.width
			height: 32
			Label { anchors { left: parent.left; leftMargin: 12; right: steps.left; rightMargin: 12 } height: parent.height; topPadding: line.head ? 6 : 0; text: line.head || line.modelData.name; color: line.head ? Look.text2 : Look.text; font.pixelSize: line.head ? Look.small : Look.normal }
			Label {
				id: steps
				anchors { right: parent.right; rightMargin: 20 }
				width: Math.min(Math.ceil(implicitWidth), parent.width * 0.56)
				height: parent.height
				elide: Text.ElideLeft
				even: true
				color: Look.text2
				font.pixelSize: Look.small
				text: line.head ? "" : line.to === "" ? "new version" : line.from === "" ? line.to : line.from === line.to ? line.to + ", new build" : line.from + "  →  " + line.to
			}
		}
		ScrollMark { view: view }
	}

	Item { visible: Updates.count > 0; width: 1; height: 1 }
	Button {
		id: go
		visible: Updates.count > 0
		width: parent.width
		main: true
		text: "Update now"
		onTapped: Updates.update()
	}
	Label {
		visible: Updates.count > 0
		width: parent.width
		horizontalAlignment: Text.AlignHCenter
		wrapMode: Text.Wrap
		color: Look.text2
		font.pixelSize: Look.small
		bottomPadding: 4
		text: Updates.core ? "Opens a terminal. Restart the computer afterwards." : "Opens a terminal, where you can still say no."
	}
}
