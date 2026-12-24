// The themes, and nothing else: each one shows what the desktop would be like, and the
// desktop shows the one in the middle at once. How it works is in parts/Browse.qml.

import QtQuick
import qs.core
import qs.parts

Browse {
	id: root
	name: "Looks"
	readonly property bool upright: island.modelData.height > island.modelData.width
	// up to four stand side by side, so none is out of sight
	readonly property real fits: (island.most - 48 - 3 * 16) / (1 + 3 * 0.82)
	wide: upright ? 252 : all.length === 4 ? Math.min(400, Math.floor(fits)) : 400
	tall: upright ? 448 : Math.round(wide * 0.625)

	all: [...Look.names]
	start: Settings.look.name
	words: n => n + " " + (Look.looks[n]?.about ?? "") + " " + Hues.themeWords(n)
	wearing: n => Papers.dressed(was, n)
	empty: "No theme like that"
	choices: n => {
		const own = OwnLooks.has(n), out = [{ icon: "wallpaper", text: "Its wallpapers", does: () => { root.turnTo(n); root.finish(); Ui.show("Wallpapers", "", root.island.modelData) } }]
		if (own && !OwnLooks.typo) {
			out.push({ icon: "edit", text: "Rename", ask: { text: n, does: t => { const to = Papers.clean(t); if (to === n) return; if (to === "" || OwnLooks.taken(to)) { root.note = "There is one called " + to; return } root.settle(); root.chosen = to; OwnLooks.rename(n, to) } } })
			out.push({ icon: "delete", text: "Take away", sure: "Take " + n + " away", does: () => { root.settle(); const to = Hues.near(n) || Look.names[0]; root.chosen = to; OwnLooks.drop(n); root.was = JSON.parse(JSON.stringify(Papers.look)) } })
		}
		return out
	}
	Component.onCompleted: if (!Papers.ready) Papers.refresh()
	// what you look at is written down first, as the files change now
	function settle() { show(); Papers.put(Papers.look) }

	face: Component {
		Item {
			id: one
			property var it
			property int index
			property real near: 0
			Accessible.name: it ?? ""
			LookPicture { id: pic; width: parent.width; height: root.tall; look: one.it ? Papers.seen(one.it) : null }
			Rectangle { anchors.fill: pic; radius: pic.radius; color: "transparent"; border { width: 1; color: Look.line } }
			Label { y: root.tall + 7; width: parent.width; height: 24; horizontalAlignment: Text.AlignHCenter; font.pixelSize: Look.bar; color: Look.text2; opacity: Math.max(0, one.near * 2.5 - 1.5); text: root.note !== "" && one.it === root.chosen ? root.note : one.it ?? "" }
		}
	}
}
