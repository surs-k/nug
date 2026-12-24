import QtQuick
import qs.core
import qs.parts

Example {
	id: root
	title: "A tile in Home"
	about: "A small file that says its icon, its words and what a click does."
	from: "tile.qml"
	into: "tiles/MyFiles"
	done: "It is the last tile in Home. Its switch is on the page Island."
	onMade: if (!Settings.home.tiles.includes("MyFiles")) Settings.set("home.tiles", Settings.home.tiles.concat(["MyFiles"]))
	Button { visible: root.there; text: "Show it"; onTapped: Ui.show("Home") }
}
