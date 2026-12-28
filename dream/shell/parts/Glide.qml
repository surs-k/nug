// A number that moves to its goal like a soft spring. It keeps its speed when
// the goal changes halfway, so quick changes stay smooth. bounce: 0 is none.

import QtQuick
import qs.core

QtObject {
	id: root
	property real goal
	property real value: goal
	property real time: 0.34               // about how long it takes, in seconds
	property real bounce: 0.12
	property real timeBack: time           // on the way down it may be quicker and calmer
	property real bounceBack: bounce
	property bool back: false
	property real near: 0.25               // close enough to stop
	readonly property bool moving: anim.running
	property real speed: 0
	property bool ready: false

	function jump() { anim.running = false; value = goal; speed = 0 }          // be there at once

	Component.onCompleted: { value = goal; ready = true }
	onGoalChanged: {
		if (!ready) return
		back = goal < value
		if (Look.pace === 0) { value = goal; speed = 0 }
		else if (Math.abs(goal - value) > near) anim.running = true
	}

	property FrameAnimation anim: FrameAnimation {
		onTriggered: {
			// the exact answer for a spring after dt seconds, the same on a 60 and a 165 Hz screen
			const dt = Math.min(frameTime || 0.008, 0.034)
			const z = 1 - Math.min(0.45, (root.back ? root.bounceBack : root.bounce) + (Look.springy ? root.back ? 0.14 : 0.24 : 0)), w = 5.2 / ((root.back ? root.timeBack : root.time) * Look.pace), x = root.value - root.goal, v = root.speed
			let nx, nv
			if (z >= 0.999) {
				const c = v + w * x, e = Math.exp(-w * dt)
				nx = (x + c * dt) * e; nv = (v - w * c * dt) * e
			} else {
				const wd = w * Math.sqrt(1 - z * z), e = Math.exp(-z * w * dt), c = Math.cos(wd * dt), s = Math.sin(wd * dt)
				nx = e * (x * c + (v + z * w * x) / wd * s)
				nv = e * (v * c - (z * w * v + w * w * x) / wd * s)
			}
			if (Math.abs(nx) < root.near && Math.abs(nv) < root.near * 30) { root.value = root.goal; root.speed = 0; running = false }
			else { root.value = root.goal + nx; root.speed = nv }
		}
	}
}
