// The sums behind core/Hues.qml: which colours a picture lives from, whether a
// theme fits it, and what a theme made from it looks like. All of it in OKLab and
// OKLCH, where the same distance looks the same: l is how light, c how colourful,
// h the hue in degrees (30 red, 75 amber, 145 green, 195 teal, 264 blue, 300 violet, 0 rose).

.pragma library

// ---- from the file's red, green and blue (0 to 1) and back

function lin(v) { return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
function gam(v) { return v <= 0.0031308 ? 12.92 * v : 1.055 * Math.pow(v, 1 / 2.4) - 0.055 }
function lab(r, g, b) {
	r = lin(r); g = lin(g); b = lin(b)
	const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b), m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b), s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
	const A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s, B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
	return { l: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, a: A, b: B, c: Math.hypot(A, B), h: (Math.atan2(B, A) * 180 / Math.PI + 360) % 360 }
}
function hex(colour) { return lab(...[1, 3, 5].map(i => parseInt(colour.slice(i, i + 2), 16) / 255)) }
function parts(l, c, h) {
	const a = c * Math.cos(h * Math.PI / 180), b = c * Math.sin(h * Math.PI / 180)
	const x = Math.pow(l + 0.3963377774 * a + 0.2158037573 * b, 3), y = Math.pow(l - 0.1055613458 * a - 0.0638541728 * b, 3), z = Math.pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)
	return [4.0767416621 * x - 3.3077115913 * y + 0.2309699292 * z, -1.2684380046 * x + 2.6097574011 * y - 0.3413193965 * z, -0.0041960863 * x - 0.7034186147 * y + 1.7076147010 * z]
}
// a colour a screen can show: with less and less colour until it is one
function write(l, c, h) {
	let q = parts(l, c, h)
	while (c > 0.001 && q.some(v => v < -0.0005 || v > 1.0005)) { c *= 0.97; q = parts(l, c, h) }
	return "#" + q.map(v => Math.round(Math.max(0, Math.min(1, gam(Math.max(0, v)))) * 255).toString(16).padStart(2, "0")).join("")
}
function bright(colour) { const [r, g, b] = [1, 3, 5].map(i => lin(parseInt(colour.slice(i, i + 2), 16) / 255)); return 0.2126 * r + 0.7152 * g + 0.0722 * b }
function contrast(a, b) { const x = bright(a), y = bright(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05) }

function apart(a, b) { const d = Math.abs(a - b) % 360; return d > 180 ? 360 - d : d }
function soft(from, to, x) { const k = Math.max(0, Math.min(1, (x - from) / (to - from))); return k * k * (3 - 2 * k) }

// ---- a picture, from its colours; every one stands for the same area

function read(colours) {
	const all = colours.map(c => lab(c.r, c.g, c.b)), n = all.length || 1
	const sum = f => all.reduce((s, x) => s + f(x), 0)
	const seen = sum(x => soft(0.40, 0.80, x.l)) / n             // 0 all dark, 1 all light, as the eye takes it
	const light = seen > 0.56
	// how much one colour stands out: what is almost black or white has none to speak of
	const vivid = x => x.c * soft(0.10, 0.30, x.l) * soft(1.0, 0.93, x.l)
	const strength = sum(vivid) / n

	// a hue's share of the picture, and how strong it is there
	const about = (h, weigh) => {
		let area = 0, force = 0, heavy = 0, lit = 0
		for (const x of all) {
			const d = apart(x.h, h)
			if (d > 40) continue
			const near = 0.5 + 0.5 * Math.cos(d / 40 * Math.PI), v = vivid(x), w = near * weigh(x)
			if (v < 0.004 || w <= 0) continue
			area += w; force += w * v * v; heavy += w * v; lit += w * v * x.l
		}
		return { h: h, area: area / n, c: heavy ? force / heavy : 0, l: heavy ? lit / heavy : 0 }
	}
	const best = (score, weigh) => {
		let top = null, most = -1
		for (let h = 0; h < 360; h += 5) { const q = about(h, weigh), s = score(q); if (s > most) { most = s; top = q } }
		return top
	}
	// the ground: the hue of the large quiet parts, on the side the theme will have
	const ground = best(q => q.area * Math.min(q.c, 0.09), x => light ? soft(0.55, 0.80, x.l) : soft(0.72, 0.45, x.l))
	// the accent: what the eye goes to. A small bright thing counts for more than its
	// area, and a colour of its own for more than one the ground has already.
	const star = q => Math.pow(q.area, 0.5) * Math.pow(q.c, 1.2)
	const accent = best(q => star(q) * (1 + 0.45 * soft(35, 90, apart(q.h, ground.h)) * soft(0.02, 0.05, ground.c)), () => 1)
	return { seen: seen, light: light, strength: strength, ground: ground, accent: accent, all: all }
}

// ---- a theme made from it: calm, and everything on it readable

// on: the side, true is light; left out, the picture's own
function make(p, on) {
	const light = on ?? p.light, g = p.ground, a = p.accent
	const tint = g.c * soft(0, 0.35, g.area)                      // how much of the ground's colour there is to take over
	const plain = a.c * soft(0, 0.02, a.area) < 0.022              // next to no colour at all
	const hue = plain && a.c < 0.006 ? 255 : !light ? a.h : a.h - 14 * soft(32, 0, apart(a.h, 108))      // dark yellow looks like olives, so it leans to gold
	const warm = apart(a.h, 60) < 75
	let base, text, accent, l, c
	if (light) {
		base = write(0.985, Math.min(0.012, tint * 0.22), g.h)
		l = 0.34; c = Math.min(0.032, 0.012 + tint * 0.4)
		do { text = write(l, c, tint > 0.01 ? g.h : hue); l -= 0.01 } while (contrast(text, base) < 9 && l > 0.1)
		l = 0.56 + 0.05 * soft(50, 0, apart(a.h, 95)); c = plain ? 0.022 : Math.max(0.070, Math.min(0.125, a.c * 1.05))
		do { accent = write(l, c, hue); l -= 0.01 } while (contrast(accent, base) < 3.6 && l > 0.2)
	} else {
		base = write(0.205 + 0.075 * soft(0.02, 0.45, p.seen), Math.min(warm && apart(g.h, 40) < 70 ? 0.038 : 0.055, tint * 0.8), g.h)
		l = 0.94; c = Math.min(0.022, 0.006 + tint * 0.3)
		do { text = write(l, c, tint > 0.01 ? g.h : hue); l += 0.01 } while (contrast(text, base) < 9 && l < 1)
		l = 0.765 + 0.065 * soft(60, 0, apart(a.h, 100)); c = plain ? 0.022 : Math.max(0.060, Math.min(0.122, a.c * 0.95))
		do { accent = write(l, c, hue); l += 0.01 } while (contrast(accent, base) < 5 && l < 0.95)
	}
	// green, amber and red stay what they are, a little quieter in a quiet theme,
	// and red keeps its distance from an accent that is red itself
	const loud = 0.80 + 0.20 * soft(0.015, 0.06, p.strength), near = soft(32, 8, apart(a.h, 24))
	const sign = (h, dark, bright, strong) => write(light ? dark : bright, strong * loud, h)
	const glass = !light && p.strength > 0.045
	return {
		dark: !light, base: base, glass: glass ? 0.8 : 1, text: text, accent: accent,
		good: sign(apart(a.h, 155) < 14 ? 168 : 157, 0.53, 0.82, 0.108), warn: sign(apart(a.h, 78) < 10 ? 66 : 78, 0.52, 0.84, 0.110), bad: sign(27, 0.54, 0.755 - 0.06 * near, 0.145 + 0.03 * near),
		round: light ? (plain ? 12 : 16) : plain ? 8 : glass ? 12 : 10, gap: light ? (plain ? 8 : 12) : glass || plain ? 8 : 6
	}
}

// ---- does a theme fit? 0 is made for it, 1 is as far as it goes

// another hue is a bigger step than the same hue, stronger or weaker
function far(one, two) {
	const d = (a, b, force) => { const x = hex(a), y = hex(b); return Math.hypot(2 * Math.sqrt(x.c * y.c) * Math.sin(apart(x.h, y.h) * Math.PI / 360), force * (x.c - y.c)) }
	const grey = t => hex(t.accent).c < 0.03
	return Math.hypot(d(one.accent, two.accent, 0.6) / 0.056, d(one.base, two.base, 1) / 0.040) + (grey(one) !== grey(two) ? 0.6 : 0)
}
function fit(p, themes, reach) {
	let name = "", most = reach ?? 1
	for (const side of [p.light, !p.light]) {
		const off = side === p.light ? 0 : 0.25 + soft(0.02, 0.12, Math.abs(p.seen - 0.56))      // halfway between dark and light, both may do
		if (off >= most) continue
		const own = make(p, side)
		for (const t of themes) {
			if ((t.dark === false) !== side) continue
			const d = far(own, t) + off
			if (d < most) { most = d; name = t.name }
		}
	}
	return { name: name, far: most }
}

// ---- words

// a name for a new theme: a colour and a time of day, one that is not taken
function call(p, theme, taken) {
	const a = hex(theme.accent), cool = apart(a.h, 235) < 80
	const colours = a.c < 0.03 ? (theme.dark ? ["Slate", "Graphite", "Ash"] : ["Slate", "Pearl", "Silver"]) : (hues.find(x => a.h < x[0]) ?? hues[0])[theme.dark ? 1 : 2].split(" ")
	const times = theme.dark ? (p.seen < 0.12 ? ["night", "midnight", "evening"] : ["dusk", "evening", "night"])
		: a.c < 0.03 ? ["snow", "mist", "morning"] : cool && p.strength < 0.035 && p.seen > 0.8 ? ["mist", "morning", "air"] : p.strength > 0.075 ? ["noon", "day", "morning"] : ["morning", "dawn", "day"]
	const used = taken.map(n => n.toLowerCase())
	for (let sum = 0; sum < 5; sum++) for (let t = 0; t <= sum; t++) {
		const c = colours[sum - t], w = times[t]
		if (c && w && !used.includes((c + " " + w).toLowerCase())) return c + " " + w
	}
	let n = 2
	while (used.includes((colours[0] + " " + times[0] + " " + n).toLowerCase())) n++
	return colours[0] + " " + times[0] + " " + n
}
// up to which hue, its names in a dark theme, its names in a light one
var hues = [
	[14, "Rose Cherry Berry", "Rose Blossom Peony"], [40, "Coral Ember Ruby", "Coral Shell Poppy"], [66, "Copper Apricot Rust", "Peach Apricot Clay"],
	[90, "Amber Honey Bronze", "Honey Sand Amber"], [114, "Gold Brass Straw", "Lemon Straw Wheat"], [140, "Moss Olive Fern", "Meadow Moss Olive"],
	[164, "Fern Jade Pine", "Mint Leaf Sage"], [186, "Jade Mint Emerald", "Mint Jade Sage"], [214, "Teal Lagoon Reef", "Lagoon Teal Shore"],
	[244, "Lake Harbour Steel", "Sky Lake Ice"], [272, "Blue Ocean Cobalt", "Blue River Bluebell"], [294, "Indigo Iris Ink", "Iris Bluebell Heather"],
	[318, "Violet Lavender Amethyst", "Lavender Lilac Violet"], [344, "Plum Orchid Heather", "Orchid Mauve Lilac"], [361, "Rose Cherry Berry", "Rose Blossom Peony"]
]

// the words you may look for a picture or a theme with: its colours, dark or light, warm or cool
function kind(x) {
	if (x.c < 0.022) return x.l < 0.28 ? "black" : x.l > 0.90 ? "white" : "grey gray"
	const h = x.h
	if (h >= 35 && h < 100 && x.l < 0.55) return "brown"
	return h < 14 || h >= 344 ? (x.l > 0.62 ? "pink rose" : "red") : h < 40 ? (x.l > 0.74 ? "pink coral" : "red") : h < 72 ? (x.l > 0.82 ? "peach orange" : "orange") : h < 114 ? (x.l > 0.82 && x.c < 0.07 ? "sand yellow" : "yellow gold") : h < 166 ? "green"
		: h < 216 ? "teal turquoise" : h < 284 ? "blue" : h < 325 ? "purple violet lilac" : "pink magenta"
}
function words(p) {
	const met = {}, n = p.all.length || 1
	for (const x of p.all) { const k = kind(x); met[k] = (met[k] ?? 0) + 1 / n }
	const out = Object.keys(met).filter(k => met[k] > (/black|white|grey/.test(k) ? 0.30 : 0.10))
	if (p.accent.area > 0.01) out.push(kind(p.accent))
	return [...new Set([...out.join(" ").split(" "), ...mood(!p.light, p.accent, p.strength < 0.02)])].filter(w => w).join(" ")
}
function mood(dark, x, quiet) { return [dark ? "dark night" : "light bright day", x.c < 0.022 ? "plain neutral" : apart(x.h, 55) < 75 ? "warm" : "cool cold", quiet ? "calm quiet" : ""] }
function themeWords(t) {
	const a = hex(t.accent), b = hex(t.base)
	return [kind(a), b.c > 0.012 ? kind({ l: 0.6, c: Math.max(0.03, b.c), h: b.h }) : t.dark === false ? "white" : "black", ...mood(t.dark !== false, a, a.c < 0.08)].join(" ")
}
