// The strips beside the island, in the corners of a screen. They are only there
// if you put something in them: Settings, Island, Pieces beside the island.

import QtQuick
import Quickshell
import qs.core

Scope {
	id: root
	required property var modelData        // the screen
	LazyLoader { active: !Look.bare && (Settings.sides.left ?? []).length > 0; Corner { screen: root.modelData; left: true; names: Settings.sides.left } }
	LazyLoader { active: !Look.bare && (Settings.sides.right ?? []).length > 0; Corner { screen: root.modelData; left: false; names: Settings.sides.right } }
}
