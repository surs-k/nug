// The login screen where Dream stands alone. SDDM draws it before anybody is
// logged in, so it can't read your own settings: colours are in theme.conf.
// You see it after "Log out"; at start the PIN lets you straight in.
import QtQuick

Rectangle {
	id: root

	readonly property color ink: config.text
	readonly property color accent: config.accent
	readonly property color wrong: config.wrong
	readonly property string face: "Adwaita Sans"
	property int person: Math.max(0, userModel.lastIndex)
	property int session: Math.max(0, sessionModel.lastIndex)
	property bool busy: false
	property string told: ""
	property date now: new Date()
	// asks how many there are first, so it is read again once the list has come
	readonly property var who: people.count > person ? people.itemAt(person) : null

	width: 1280; height: 800
	color: config.background

	function enter() {
		if (busy || field.text === "") return;
		busy = true; told = "";
		sddm.login(who?.name || userModel.lastUser, field.text, session);
	}
	function move(by) {
		if (userModel.count > 1) { person = (person + by + userModel.count) % userModel.count; field.text = ""; told = ""; }
	}

	Connections {
		target: sddm
		function onLoginFailed() { root.busy = false; field.text = ""; root.told = "That was not right"; shake.restart(); field.forceActiveFocus(); }
	}
	Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = new Date() }

	Image {
		anchors.fill: parent
		source: config.picture; fillMode: Image.PreserveAspectCrop; asynchronous: true
		opacity: status === Image.Ready ? 1 : 0
		Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
	}
	Rectangle { anchors.fill: parent; color: config.background; opacity: 0.45 }

	// SDDM hands its lists over as models only, these keep them in reach
	Repeater { id: people; model: userModel; Item { required property string name; required property string realName } }
	Repeater { id: sessions; model: sessionModel; Item { required property string name } }

	component Glyph: Rectangle {
		id: glyph
		property string icon
		property string label
		signal tapped()
		width: 44; height: 44; radius: 22; activeFocusOnTab: true
		color: Qt.alpha(root.ink, area.pressed ? 0.22 : area.containsMouse || activeFocus ? 0.14 : 0)
		border { width: activeFocus ? 2 : 0; color: root.accent }
		Accessible.role: Accessible.Button; Accessible.name: label
		Text { anchors.centerIn: parent; text: glyph.icon; color: root.ink; font { family: "Material Symbols Rounded"; pixelSize: 22 } }
		Text {
			anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.top; bottomMargin: 6 }
			text: glyph.label; color: root.ink; font { family: root.face; pixelSize: 13 }
			visible: area.containsMouse || glyph.activeFocus
		}
		MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: glyph.tapped() }
		Keys.onReturnPressed: tapped()
		Keys.onSpacePressed: tapped()
	}

	Item {
		id: middle
		anchors.fill: parent
		visible: primaryScreen

		Text {
			id: clock
			anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -96 }
			text: Qt.formatTime(root.now, config.clock24 === "true" ? "HH:mm" : "h:mm ap").replace(/ [ap]\.?m\.?$/i, "")
			color: root.ink; font { family: root.face; pixelSize: 116; weight: Font.Bold }
		}

		Rectangle {
			id: pill
			anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: 30 }
			width: 300; height: 48; radius: 24
			color: Qt.alpha(config.background, 0.88)
			border { width: 2; color: root.told !== "" ? root.wrong : field.activeFocus ? root.accent : Qt.alpha(root.ink, 0.3) }
			transform: Translate { id: slide }
			SequentialAnimation {
				id: shake
				NumberAnimation { target: slide; property: "x"; to: -8; duration: 50 }
				NumberAnimation { target: slide; property: "x"; to: 8; duration: 80 }
				NumberAnimation { target: slide; property: "x"; to: 0; duration: 90; easing.type: Easing.OutCubic }
			}

			TextInput {
				id: field
				anchors { fill: parent; leftMargin: 24; rightMargin: 24 }
				focus: true; clip: true; activeFocusOnTab: true
				enabled: !root.busy
				echoMode: TextInput.Password; passwordCharacter: "•"; passwordMaskDelay: 0
				horizontalAlignment: TextInput.AlignHCenter; verticalAlignment: TextInput.AlignVCenter
				color: root.ink; cursorVisible: false; cursorDelegate: Item {}
				font { family: root.face; pixelSize: 16 }
				Accessible.name: "PIN or password"
				onTextEdited: root.told = ""
				onAccepted: root.enter()
				Keys.onLeftPressed: root.move(-1)
				Keys.onRightPressed: root.move(1)
				Keys.onEscapePressed: { text = ""; root.told = ""; }
			}
			Text {
				anchors.centerIn: parent
				visible: field.text === ""
				text: root.busy ? "One moment" : "PIN or password"
				color: Qt.alpha(root.ink, 0.72); font { family: root.face; pixelSize: 15 }
			}
		}
		Text {
			anchors { horizontalCenter: parent.horizontalCenter; top: pill.bottom; topMargin: 14 }
			text: root.told !== "" ? root.told : keyboard.capsLock ? "Caps Lock is on" : ""
			color: root.told !== "" ? root.wrong : root.ink; font { family: root.face; pixelSize: 15 }
		}

		// only where somebody else has an account here
		Text {
			anchors { horizontalCenter: parent.horizontalCenter; bottom: pill.top; bottomMargin: 14 }
			visible: userModel.count > 1
			text: "‹   " + (root.who?.realName || root.who?.name || "") + "   ›"
			color: root.ink; font { family: root.face; pixelSize: 15 }
			MouseArea { anchors { fill: parent; margins: -10 } onClicked: mouse => root.move(mouse.x < width / 2 ? -1 : 1) }
		}

		// other desktops, only where there are any; a bare Hyprland is none
		Row {
			id: choice
			anchors { left: parent.left; bottom: parent.bottom; margins: 24 }
			spacing: 6
			readonly property var real: {
				const out = [];
				for (let i = 0; i < sessions.count; i++) { const n = sessions.itemAt(i)?.name ?? ""; if (n !== "" && !/^Hyprland( \(uwsm-managed\))?$/.test(n)) out.push({ at: i, name: n }); }
				return out;
			}
			visible: real.length > 1
			Repeater {
				model: choice.real
				Rectangle {
					required property var modelData
					readonly property bool on: root.session === modelData.at
					width: label.implicitWidth + 32; height: 44; radius: 22; activeFocusOnTab: true
					color: Qt.alpha(root.ink, on ? 0.16 : tap.containsMouse ? 0.08 : 0)
					border { width: activeFocus ? 2 : 0; color: root.accent }
					Accessible.role: Accessible.RadioButton; Accessible.name: modelData.name; Accessible.checked: on
					Text { id: label; anchors.centerIn: parent; text: parent.modelData.name; color: root.ink; opacity: parent.on ? 1 : 0.75; font { family: root.face; pixelSize: 15 } }
					MouseArea { id: tap; anchors.fill: parent; hoverEnabled: true; onClicked: { root.session = parent.modelData.at; field.forceActiveFocus(); } }
					Keys.onReturnPressed: { root.session = modelData.at; field.forceActiveFocus(); }
					Keys.onSpacePressed: { root.session = modelData.at; field.forceActiveFocus(); }
				}
			}
		}

		Row {
			anchors { right: parent.right; bottom: parent.bottom; margins: 24 }
			spacing: 4
			Glyph { icon: "restart_alt"; label: "Restart"; visible: sddm.canReboot; onTapped: sddm.reboot() }
			Glyph { icon: "power_settings_new"; label: "Shut down"; visible: sddm.canPowerOff; onTapped: sddm.powerOff() }
		}
	}

	Component.onCompleted: {
		// a bare Hyprland is no desktop: never log in to one by habit
		if (choice.real.length > 0 && !choice.real.some(s => s.at === session)) session = choice.real[0].at;
		field.forceActiveFocus();
	}
}
