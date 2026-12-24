pragma Singleton

// What each key of the keyboard is called, on the layout you use. Hyprland
// wants the name of the key itself: "slash", also while Shift makes it "?".

import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

Singleton {
	id: root
	property var names: ({})               // { 61: "slash" }
	readonly property string layout: Layouts.now === "auto" ? Layouts.from : Layouts.now
	onLayoutChanged: load()
	Component.onCompleted: load()
	function load() {
		const p = layout.split(" ")
		if (/^[\w-]+$/.test(p[0])) ask.exec(["xkbcli", "compile-keymap", "--layout", p[0], "--variant", p[1] ?? ""])
	}

	// for a keyboard we could not ask about: by the letter Qt says it is
	readonly property var plain: ({
		[Qt.Key_Tab]: "Tab", [Qt.Key_Backtab]: "Tab", [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "KP_Enter", [Qt.Key_Escape]: "Escape", [Qt.Key_Space]: "space", [Qt.Key_Backspace]: "BackSpace",
		[Qt.Key_Delete]: "Delete", [Qt.Key_Insert]: "Insert", [Qt.Key_Home]: "Home", [Qt.Key_End]: "End", [Qt.Key_PageUp]: "Prior", [Qt.Key_PageDown]: "Next", [Qt.Key_Left]: "Left", [Qt.Key_Right]: "Right",
		[Qt.Key_Up]: "Up", [Qt.Key_Down]: "Down", [Qt.Key_Print]: "Print", [Qt.Key_Comma]: "comma", [Qt.Key_Period]: "period", [Qt.Key_Slash]: "slash", [Qt.Key_Question]: "slash", [Qt.Key_Minus]: "minus",
		[Qt.Key_Equal]: "equal", [Qt.Key_Semicolon]: "semicolon", [Qt.Key_Apostrophe]: "apostrophe", [Qt.Key_BracketLeft]: "bracketleft", [Qt.Key_BracketRight]: "bracketright", [Qt.Key_Backslash]: "backslash", [Qt.Key_QuoteLeft]: "grave"
	})
	function name(e) {
		let n = names[e.nativeScanCode] ?? plain[e.key] ?? ""
		if (n === "" && e.key >= Qt.Key_F1 && e.key <= Qt.Key_F35) n = "F" + (e.key - Qt.Key_F1 + 1)
		if (n === "" && ((e.key >= Qt.Key_A && e.key <= Qt.Key_Z) || (e.key >= Qt.Key_0 && e.key <= Qt.Key_9))) n = String.fromCharCode(e.key)
		return n.length === 1 ? n.toUpperCase() : n === "ISO_Left_Tab" ? "Tab" : n
	}

	Process {
		id: ask
		stdout: StdioCollector {
			onStreamFinished: {
				const code = {}, out = {}, codes = /^\s*<(\w+)>\s*=\s*(\d+);/gm, keys = /key\s+<(\w+)>\s*\{([^}]*)\}/g
				let m
				while ((m = codes.exec(text)) !== null) code[m[1]] = parseInt(m[2])
				while ((m = keys.exec(text)) !== null) {
					const s = /symbols\[(?:Group)?1\]\s*=\s*\[\s*(\w+)/.exec(m[2]) ?? /^\s*\[\s*(\w+)/.exec(m[2])
					if (s && code[m[1]] && s[1] !== "NoSymbol") out[code[m[1]]] = s[1]
				}
				if (Object.keys(out).length > 20) root.names = out
			}
		}
	}
}
