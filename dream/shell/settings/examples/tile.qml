// A tile of my own. Its icon is any name from fonts.google.com/icons
import qs.core
import qs.parts

Tile {
	icon: "folder"
	name: "My files"
	state: "Open"
	onTapped: { Apps.run(["xdg-open", Settings.user], "files"); Ui.close() }
}
