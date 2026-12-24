pragma Singleton

// Small sums and units, as you would write them:
//   12*4   (3+4)/2   2^10   sqrt 2   20 % of 80   80 + 20 %   12 cm in inch   72 f to c   5 ft 11 in to cm

import QtQuick
import Quickshell

Singleton {
	id: root

	// → { text: "4.7244 in", value: "4.7244" }, or null when it is no sum
	function work(said) {
		const s = said.toLowerCase().replace(/(\d),(?=\d{3}(\D|$))/g, "$1").replace(/[×·]/g, "*").replace(/÷/g, "/").replace(/−/g, "-").replace(/²/g, "^2").replace(/³/g, "^3").replace(/√/g, "sqrt ")
		if (!/\d|pi/.test(s)) return null
		try { const v = sum(s); if (v !== null && isFinite(v)) return { text: "= " + show(v), value: plain(v) } } catch (e) {}
		try { return measure(s) } catch (e) { return null }
	}
	function plain(v) { return String(Number(v.toPrecision(10))) }
	function show(v) {
		const [whole, rest] = plain(v).split(".")
		return /e/.test(whole + rest) ? plain(v) : (Math.abs(v) >= 10000 ? whole.replace(/\B(?=(\d{3})+$)/g, ",") : whole) + (rest ? "." + rest : "")
	}

	// ---- sums ----------------------------------------------------------------------
	function sum(s) {
		const t = s.replace(/\bof\b/g, "*").replace(/(\d|\))\s*x\s*(?=[\d(.])/g, "$1*").match(/\d*\.?\d+(e[+-]?\d+)?|[a-z]+|\S/g) ?? []
		const known = { pi: Math.PI, sqrt: Math.sqrt, sin: a => Math.sin(a * Math.PI / 180), cos: a => Math.cos(a * Math.PI / 180), tan: a => Math.tan(a * Math.PI / 180), log: Math.log10, ln: Math.log }
		const has = w => Object.prototype.hasOwnProperty.call(known, w)
		let i = 0, done = 0, share = false             // share: the last number was a percentage
		function one() {
			const w = t[i++]
			if (w === "(") { const v = plus(); if (t[i++] !== ")") throw 0; return v }
			if (w === "-") return -power()
			if (has(w) && w !== "pi") { done++; return known[w](power()) }
			const v = has(w) ? known[w] : Number(w)
			if (w === undefined || isNaN(v)) throw 0
			if (has(w)) done++
			if (t[i] === "%" && !/^[\d(.a-z]/.test(t[i + 1] ?? "")) { i++; done++; share = true; return v / 100 }
			return v
		}
		function power() { const v = one(); if (t[i] === "^") { i++; done++; return Math.pow(v, power()) } return v }
		function times() {
			let v = power()
			while (i < t.length) {
				if (t[i] === "(" || has(t[i])) { done++; v *= power(); continue }      // 2(3+4), 2 pi
				if (!"*/%".includes(t[i])) break
				const o = t[i++], w = power(); done++
				v = o === "*" ? v * w : o === "/" ? v / w : v % w
				share = false
			}
			return v
		}
		function plus() {
			let v = times()
			while (t[i] === "+" || t[i] === "-") {
				const o = t[i++]
				share = false
				let w = times()
				if (share) w *= v                       // 80 + 20 % is 96
				share = false; done++
				v = o === "+" ? v + w : v - w
			}
			return v
		}
		const v = plus()
		return i === t.length && done > 0 ? v : null
	}

	// ---- units: how much one of it is in the first of its kind ---------------------------
	readonly property var kinds: ({
		length: { "m|metre|meter|metres|meters": 1, "mm": 0.001, "cm|centimetre|centimeter|centimetres|centimeters": 0.01, "km|kilometre|kilometer|kilometres|kilometers": 1000, "in|inch|inches|\"": 0.0254, "ft|foot|feet|'": 0.3048, "yd|yard|yards": 0.9144, "mi|mile|miles": 1609.344 },
		weight: { "g|gram|grams": 1, "mg": 0.001, "kg|kilo|kilos|kilogram|kilograms": 1000, "t|tonne|tonnes": 1e6, "oz|ounce|ounces": 28.349523125, "lb|lbs|pound|pounds": 453.59237, "st|stone": 6350.29318 },
		volume: { "l|litre|liter|litres|liters": 1, "ml": 0.001, "cl": 0.01, "dl": 0.1, "gal|gallon|gallons": 3.785411784, "qt|quart|quarts": 0.946352946, "pt|pint|pints": 0.473176473, "cup|cups": 0.2365882365, "fl oz|floz": 0.0295735296, "tbsp|tablespoon|tablespoons": 0.0147867648, "tsp|teaspoon|teaspoons": 0.0049289216 },
		speed: { "km/h|kmh|kph": 1, "mph": 1.609344, "m/s": 3.6, "kn|knot|knots": 1.852 },
		area: { "m²|m^2|m2|sqm": 1, "cm²|cm^2|cm2": 0.0001, "km²|km^2|km2": 1e6, "ha|hectare|hectares": 1e4, "acre|acres": 4046.8564224, "ft²|ft^2|ft2|sqft|sq ft": 0.09290304 },
		data: { "B|byte|bytes": 1, "kB|kb": 1e3, "MB|mb": 1e6, "GB|gb": 1e9, "TB|tb": 1e12, "KiB|kib": 1024, "MiB|mib": 1048576, "GiB|gib": 1073741824, "TiB|tib": 1099511627776, "Mbit|mbit": 125000, "Gbit|gbit": 1.25e8 },
		time: { "s|sec|second|seconds": 1, "min|minute|minutes": 60, "h|hour|hours": 3600, "days|day|d": 86400, "weeks|week": 604800, "years|year": 31557600 },
		energy: { "J|j|joule": 1, "kJ|kj": 1000, "kcal|calories": 4184, "kWh|kwh": 3.6e6 },
		pressure: { "bar": 1e5, "psi": 6894.757293, "hPa|hpa": 100, "atm": 101325 },
		heat: { "°C|c|°c|celsius": 1, "°F|f|°f|fahrenheit": 1, "K|k|kelvin": 1 }
	})
	readonly property var units: { const o = Object.create(null); for (const kind in kinds) for (const names in kinds[kind]) for (const n of names.split("|")) o[n.toLowerCase()] = { kind: kind, name: names.split("|")[0], is: kinds[kind][names] }; return o }
	readonly property var other: ({ cm: "in", "in": "cm", mm: "in", m: "ft", ft: "m", km: "mi", mi: "km", yd: "m", kg: "lb", lb: "kg", g: "oz", oz: "g", st: "kg", l: "gal", gal: "l", ml: "fl oz", "fl oz": "ml", cup: "ml", pt: "ml", "km/h": "mph", mph: "km/h", "m²": "ft²", "ft²": "m²", acre: "m²", ha: "acre", "°C": "°f", "°F": "°c", kcal: "kj", kJ: "kcal", bar: "psi", psi: "bar" })

	function measure(s) {
		const m = /^(.+?)\s+(?:in|to|as|into)\s+(\S+(?: (?:oz|ft))?)$/.exec(s.trim())
		let to = m ? units[m[2]] : null, from = m && to ? m[1] : s.trim()
		if (to && /\d$/.test(from)) from += " in"          // "11 in cm"
		// one or more of "5 ft", and they have to be of one kind
		const part = /\s*(-?\d*\.?\d+)\s*([a-z°²"'][a-z°²\/^]*[23]?(?: (?:oz|ft)\b)?)/g
		let all = 0, kind = "", used = 0, first = null, p
		while ((p = part.exec(from)) && p.index === used) {
			const u = units[p[2]] ?? units[p[2].split(" ")[0]]
			if (!u || (kind && u.kind !== kind) || (kind === "heat")) return null
			kind = u.kind; first = first ?? u; used = part.lastIndex
			all += kind === "heat" ? warm(Number(p[1]), u.name) : Number(p[1]) * u.is
		}
		if (!first || from.slice(used).trim() !== "") return null
		to = to ?? units[other[first.name]]
		if (!to || to.kind !== kind || to === first) return null
		let v = kind === "heat" ? (to.name === "°F" ? all * 9 / 5 + 32 : to.name === "K" ? all + 273.15 : all) : all / to.is
		v = Number(v.toPrecision(Math.abs(v) >= 1000 ? 7 : 5))
		return { text: show(v) + " " + to.name, value: plain(v) }
	}
	function warm(v, unit) { return unit === "°F" ? (v - 32) * 5 / 9 : unit === "K" ? v - 273.15 : v }      // to °C
}
