// The quick way to a look of your own is on the page Look; this is the file behind it.

import QtQuick
import qs.core
import qs.parts

Example {
	id: root
	title: "A look"
	about: "Change what you like on the page Look and save it there. Or write one: it goes into looks.json, and each time you save the file you see it at once."
	from: "look.json"
	there: Look.mine["Warm paper"] !== undefined
	done: "“Warm paper” is on the page Look now"
	trouble: OwnLooks.typo ? "Your looks.json has a mistake in it" : ""
	Button {
		text: root.there || OwnLooks.typo ? "Open the file" : "Make this file"
		onTapped: {
			if (!root.there && !OwnLooks.typo) OwnLooks.write(Object.assign(OwnLooks.all(), JSON.parse(root.words.text())))
			Files.open(Settings.dir + "/looks.json")
		}
	}
}
