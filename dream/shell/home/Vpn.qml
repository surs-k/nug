// VPN: whether it protects you, one button, and where it comes out. A click on a
// country chooses it; the arrow opens its cities. Typing anywhere searches.

import QtQuick
import Quickshell
import qs.core
import qs.parts

Column {
	id: root
	spacing: 8
	readonly property real room: (Window.height || 700) - 42 - 20
	readonly property bool stopped: Vpn.state === ""
	readonly property bool safe: Vpn.on && !Vpn.busy
	property string opened: ""             // the country whose cities are shown

	property bool found: false             // the list stands at the place you chose, once
	Component.onCompleted: { Vpn.load(); show() }
	Connections { target: Vpn; function onPlacesChanged() { root.show() } function onPlaceChanged() { root.show() } }
	function show() {
		if (found || Vpn.places.length === 0 || Vpn.place.length === 0) return
		found = true
		if (Vpn.place.length > 1) opened = Vpn.place[0]
		Qt.callLater(() => { const at = rows.values.indexOf(Vpn.place.join("/")); if (at >= 0) { list.currentIndex = at; list.positionViewAtIndex(at, ListView.Center); list.contentY = Math.round(list.contentY / 44) * 44 } })
	}
	Keys.onEscapePressed: e => { if (find.text === "") e.accepted = false; else { find.text = ""; go.forceActiveFocus() } }
	Keys.onPressed: e => { if (e.text.length === 1 && e.text > " " && e.text !== "\x7f" && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) && find.visible) { find.input.forceActiveFocus(); find.input.insert(find.input.length, e.text); e.accepted = true } else Arrows.go(e, root) }

	PageHead { title: "VPN"; onBack: Ui.page = "" }

	// ---- how it stands ------------------------------------------------------------
	Rectangle {
		width: parent.width
		height: words.height + 60
		radius: Look.roundCard
		color: Look.card
		Rectangle {
			x: 12; y: 12
			width: 40; height: 40
			radius: Look.round === 0 ? 0 : 20
			color: root.safe ? Look.accent : Look.hover
			Icon { anchors.centerIn: parent; size: 24; name: Vpn.icon; fill: root.safe; color: root.safe ? Look.accentInk : Vpn.blocks ? Look.warn : Look.text }
		}
		Column {
			id: words
			anchors { left: parent.left; leftMargin: 64; right: parent.right; rightMargin: 12 }
			topPadding: 10; bottomPadding: 10
			Label {
				width: parent.width
				strong: true
				font.pixelSize: Look.big
				text: Vpn.on ? "Protected" : Vpn.busy ? Vpn.words : Vpn.blocks ? "All traffic is blocked" : root.stopped ? "Not running" : "Off"
			}
			Label {
				width: parent.width
				wrapMode: Text.Wrap
				maximumLineCount: 4
				color: Look.text2
				readonly property string at: [Vpn.city, Vpn.country].filter(s => s).join(", ")
				text: root.stopped ? "The Mullvad service does not answer." : Vpn.state === "error" ? Vpn.why + " Nothing gets out until you disconnect."
					: Vpn.blocks ? "Mullvad is set to let nothing out while it is off." : Vpn.on || Vpn.state === "connecting" ? at || Vpn.placeName : Vpn.busy ? "" : at ? "Websites see you in " + at : "Websites see where you are"
			}
		}
		Row {
			anchors { left: parent.left; leftMargin: 12; right: parent.right; rightMargin: 12; bottom: parent.bottom; bottomMargin: 12 }
			spacing: 8
			Button {
				id: go
				visible: !root.stopped
				focus: true
				width: parent.width - (app.visible ? app.width + 8 : 0)
				main: Vpn.state === "disconnected" || Vpn.state === "error"
				enabled: Vpn.state !== "disconnecting"
				text: Vpn.state === "disconnected" ? "Connect" + (Vpn.placeName && !app.visible ? " to " + Vpn.placeName : "") : Vpn.state === "connecting" ? "Stop" : "Disconnect"
				onTapped: Vpn.flip()
			}
			Button { id: app; visible: root.stopped || Vpn.blocks; text: "Open Mullvad"; onTapped: Vpn.openApp() }
		}
	}

	// ---- where it comes out --------------------------------------------------------
	Field { id: find; visible: Vpn.places.length > 0; width: parent.width; icon: "search"; hint: "Country or city"; onTextChanged: if (text === "") { root.found = false; root.show() } onAccepted: { const r = rows.values[0]; if (r) root.choose(r) } }
	ScriptModel { id: rows; values: root.matches(find.text) }
	function flat(s) { return s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
	// "se" is a country, "se/got" one of its cities
	function matches(typed) {
		const q = flat(typed.trim()), out = []
		if (q === "") { for (const c of Vpn.places) { out.push(c.code); if (c.code === opened) for (const t of c.cities) out.push(c.code + "/" + t.code) } return out }
		const fits = n => { const f = flat(n); return f.startsWith(q) ? 0 : f.split(/[\s,-]+/).some(w => w.startsWith(q)) ? 1 : -1 }
		for (const c of Vpn.places) {
			const w = fits(c.name)
			if (w >= 0) { out.push([w, c.code]); if (c.code === opened) for (const t of c.cities) out.push([w, c.code + "/" + t.code]) }
			for (const t of c.cities) { const v = fits(t.name); if (v >= 0 && !(w >= 0 && c.code === opened)) out.push([v + 0.5, c.code + "/" + t.code]) }
		}
		return out.sort((a, b) => a[0] - b[0]).map(r => r[1])
	}
	// after choosing with a key, Enter is ready on the button that connects
	function choose(row) { Vpn.choose(row.split("/")); if (Ui.keyboard && Vpn.state === "disconnected") { find.text = ""; go.forceActiveFocus() } }
	function unfold(code) { opened = opened === code ? "" : code }

	ListView {
		id: list
		visible: Vpn.places.length > 0
		width: parent.width
		height: Math.min(contentHeight, Math.max(176, Math.min(352, root.room - y - 4)))
		clip: true
		model: rows
		boundsBehavior: Flickable.StopAtBounds
		activeFocusOnTab: true
		highlightMoveDuration: 0
		Keys.onPressed: e => {
			Ui.keyboard = true
			const r = rows.values[currentIndex] ?? "", c = Vpn.places.find(c => c.code === r.split("/")[0])
			e.accepted = true
			if (e.key === Qt.Key_Right && !r.includes("/") && c?.cities.length > 1 && root.opened !== c.code) root.opened = c.code
			else if (e.key === Qt.Key_Left && root.opened && r.startsWith(root.opened)) { currentIndex = rows.values.indexOf(root.opened); root.opened = "" }
			else if (e.key === Qt.Key_Right || e.key === Qt.Key_Left) return
			else if (e.key === Qt.Key_Down && currentIndex === count - 1) return
			else if (e.key === Qt.Key_Home) currentIndex = 0
			else if (e.key === Qt.Key_End) currentIndex = count - 1
			else if (e.key === Qt.Key_PageDown) currentIndex = Math.min(count - 1, currentIndex + 6)
			else if (e.key === Qt.Key_PageUp) currentIndex = Math.max(0, currentIndex - 6)
			else e.accepted = false
		}
		delegate: ListRow {
			id: row
			required property string modelData
			required property int index
			readonly property var codes: modelData.split("/")
			readonly property bool town: codes.length > 1
			readonly property var land: Vpn.places.find(c => c.code === codes[0]) ?? null
			readonly property var spot: town ? land?.cities.find(t => t.code === codes[1]) ?? null : null
			readonly property bool chosen: modelData === Vpn.place.join("/")
			readonly property bool holds: !town && Vpn.place.length > 1 && Vpn.place[0] === codes[0]      // one of its cities is chosen
			readonly property bool inside: town && rows.values.includes(codes[0])          // it stands under its country
			activeFocusOnTab: false
			rest: index === 0 && find.text !== "" && find.input.activeFocus ? Look.hover : "transparent"          // the one Enter takes
			width: ListView.view.width - (list.contentHeight > list.height ? 12 : 0)
			title: (town ? spot?.name ?? "" : land?.name ?? "")
			about: town && !inside ? land?.name ?? "" : ""
			strong: chosen || holds
			icon: town ? "location_on" : " "       // a country keeps the room, so all names stand in one line
			onTapped: { list.currentIndex = index; root.choose(modelData) }
			Label { visible: row.holds; text: Vpn.name(Vpn.place).split(",")[0]; font.pixelSize: Look.small; color: Look.text2; anchors.verticalCenter: parent.verticalCenter }
			Icon { visible: row.chosen; name: "check"; width: arrow.visible ? 20 : 32; color: Look.accentText; anchors.verticalCenter: parent.verticalCenter }
			IconButton {
				id: arrow
				visible: !row.town && (row.land?.cities.length ?? 0) > 1
				activeFocusOnTab: false
				width: 32; height: 32
				color: Look.text2
				icon: root.opened === row.codes[0] ? "expand_less" : "expand_more"
				tip: "Cities"
				onTapped: { list.currentIndex = row.index; root.unfold(row.codes[0]) }
			}
		}
		ScrollMark { view: list }
	}
	Label { visible: Vpn.places.length > 0 && rows.values.length === 0; width: parent.width; height: 44; leftPadding: 12; text: "Mullvad has no place called that"; color: Look.text2 }
	Fact {
		visible: Vpn.places.length === 0 && !root.stopped
		icon: "public"
		title: Vpn.asking ? "Getting the places…" : "No places yet"
		about: Vpn.asking ? "" : "Mullvad fetches its list once there is internet."
		Button { visible: !Vpn.asking; text: "Try again"; onTapped: Vpn.load() }
	}
}
