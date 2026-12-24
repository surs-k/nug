import QtQuick
import qs.core
import qs.parts

Example {
	id: root
	title: "A view of the island"
	about: "The island grows to the size you give it and shows what you put there. Open it with a key of your own, on the page Keys."
	from: "view.qml"
	into: "island/Hello"
	done: "The island can show “Hello” now"
	Button { visible: root.there; text: "Show it"; onTapped: Ui.show("Hello") }
}
