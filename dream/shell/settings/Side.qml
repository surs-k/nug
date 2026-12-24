// The pages of the Settings window, and the search that finds a single setting
// on any of them. Typing works at once; the arrow keys go through the list.

import QtQuick
import QtQuick.Effects
import Quickshell
import qs.core
import qs.parts

FocusScope {
	id: root
	property bool slim: false              // little room: only icons
	property bool out: false               // and then the whole list lies over the page while you search
	readonly property bool narrow: slim && !out
	readonly property string asked: field.text.trim()
	readonly property var found: asked === "" ? [] : Catalog.find(asked)
	property int at: 0                     // which of the found ones
	signal into()                          // the keyboard goes to the page

	width: narrow ? 56 : slim ? 264 : parent.width < 860 ? 204 : 232
	onFoundChanged: { at = 0; results.positionViewAtBeginning() }

	function search() { out = slim; field.forceActiveFocus(); field.input.selectAll() }
	function go(page) { Ui.settingsPage = page; Way.at = "" }
	function next(way) {
		if (asked !== "") {
			if (!found.length) return
			at = Math.max(0, Math.min(found.length - 1, at + way))
			results.positionViewAtIndex(at, ListView.Contain)
			Way.show(found[at].page, found[at].at)
		} else {
			const i = Catalog.pages.findIndex(p => p.id === Ui.settingsPage)
			go(Catalog.pages[Math.max(0, Math.min(Catalog.pages.length - 1, i + way))].id)
		}
	}
	function choose(hit) { if (!hit) return; Way.show(hit.page, hit.at, true); out = false }

	Keys.onDownPressed: { Ui.keyboard = true; next(1) }
	Keys.onUpPressed: { Ui.keyboard = true; next(-1) }
	Keys.onReturnPressed: if (asked !== "") choose(found[at]); else { Ui.keyboard = true; into() }
	Keys.onEscapePressed: e => { if (field.text !== "") field.text = ""; else if (out) out = false; else e.accepted = false }

	RectangularShadow { anchors.fill: parent; visible: root.out; blur: 24; color: Look.shadow }
	Rectangle { anchors.fill: parent; color: Look.base }
	MouseArea { anchors.fill: parent }

	IconButton {
		visible: root.narrow
		x: 10; y: 12
		icon: "search"
		tip: "Find a setting"; tipKey: "Ctrl F"
		onTapped: root.search()
	}
	Field {
		id: field
		visible: !root.narrow
		x: 12; y: 12
		width: parent.width - 24
		height: Look.target
		focus: true
		icon: "search"
		hint: "Find a setting"
		input.onActiveFocusChanged: if (!input.activeFocus && root.out && !root.activeFocus) root.out = false
	}

	// ---- the pages ----------------------------------------------------------------
	Scroll {
		id: list
		visible: root.asked === ""
		x: 10; y: 60
		width: parent.width - 20
		height: Math.min(implicitHeight, parent.height - y - 8)
		most: parent.height - y - 8
		spacing: 2
		Repeater {
			model: Catalog.pages
			Item {
				id: spot
				required property var modelData
				readonly property bool on: Ui.settingsPage === modelData.id
				width: parent.width
				height: (modelData.apart ? 12 : 0) + 36
				Tap {
					anchors { fill: parent; topMargin: spot.modelData.apart ? 12 : 0 }
					rest: spot.on ? Look.accentSoft : "transparent"
					activeFocusOnTab: false
					tip: root.narrow ? spot.modelData.name : ""
					Accessible.name: spot.modelData.name
					onTapped: { root.go(spot.modelData.id); if (!root.narrow) field.forceActiveFocus() }
					Icon { id: pic; x: 8; height: parent.height; width: 20; name: spot.modelData.icon; fill: spot.on; color: spot.on ? Look.accentText : Look.text2 }
					Label {
						visible: !root.narrow
						anchors { left: pic.right; leftMargin: 12; right: parent.right; rightMargin: 8 }
						height: parent.height
						text: spot.modelData.name
						font.weight: spot.on ? Font.Medium : Font.Normal
					}
				}
			}
		}
	}

	// ---- what the search found --------------------------------------------------------
	ListView {
		id: results
		visible: root.asked !== ""
		x: 10; y: 60
		width: parent.width - 20
		height: parent.height - y - 8
		clip: true
		spacing: 2
		boundsBehavior: Flickable.StopAtBounds
		model: root.found
		ScrollMark { view: results }
		delegate: Tap {
			id: hit
			required property var modelData
			required property int index
			width: results.width
			height: 48
			rest: index === root.at ? Look.accentSoft : "transparent"
			activeFocusOnTab: false
			Accessible.name: modelData.name + ", " + modelData.where
			onTapped: { root.at = index; root.choose(modelData) }
			Icon { id: glyph; x: 8; height: parent.height; width: 20; name: hit.modelData.icon; color: Look.text2 }
			Column {
				anchors { left: glyph.right; leftMargin: 12; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
				Label { width: parent.width; text: hit.modelData.name }
				Label { width: parent.width; text: hit.modelData.where; font.pixelSize: Look.small; color: Look.text2 }
			}
		}
	}
	Column {
		visible: root.asked !== "" && root.found.length === 0
		x: 20; y: 72
		width: parent.width - 40
		spacing: 4
		Label { width: parent.width; text: "Nothing by that name" }
		Label { width: parent.width; text: "Try another word, such as dark, sound or window."; font.pixelSize: Look.small; color: Look.text2; wrapMode: Text.WordWrap }
	}
}
