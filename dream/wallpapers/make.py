#!/usr/bin/env python3
"""The wallpapers of the desktop, three for every theme, drawn from numbers alone,
so there is no photo and nobody else's picture in them.

	python3 make.py                      all of them, 3840 x 2160, each into its theme's folder
	python3 make.py calm-sea             only one
	python3 make.py 5120 1440 dunes      in another size

For one of your own, copy a block of PICTURES at the end, give it a name and change
the colours; another "seed" gives other hills. It needs numpy and Pillow.
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image

HILLS = 7


# ---- colours, mixed as light mixes, not as a file stores them

def light(colour):
	c = np.array([int(colour[i:i + 2], 16) / 255 for i in (1, 3, 5)])
	return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def stored(c):
	c = np.clip(c, 0, 1)
	return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def blend(at, stops):
	"""From colour to colour: stops are (where, colour), where runs from 0 to 1."""
	at = np.clip(at, 0, 1)[..., None]
	colours = [light(c) for _, c in stops]
	out = np.zeros(at.shape[:-1] + (3,)) + colours[0]
	for (here, _), (there, _), a, b in zip(stops, stops[1:], colours, colours[1:]):
		k = np.clip((at - here) / (there - here), 0, 1)
		k = k * k * (3 - 2 * k)
		out = np.where(at >= here, a * (1 - k) + b * k, out)
	return out


# ---- the line of a hill: a few waves of chance on top of each other, each finer than the last

def ridge(x, seed, waves, gain, sharp):
	chance = np.random.default_rng(seed)
	y, height, fine, total = np.zeros_like(x), 1., 1., 0
	for wave in range(waves):
		dots = chance.uniform(-1, 1, 2048)
		at = x * fine + wave * 17.3
		cell = np.floor(at).astype(int)
		k = at - cell
		k = k * k * k * (k * (k * 6 - 15) + 10)
		v = dots[cell % 2048] * (1 - k) + dots[(cell + 1) % 2048] * k
		v = v * (1 - sharp) + (1 - 2 * np.abs(v)) * sharp
		y += height * v
		total += height
		height *= gain
		fine *= 2.07
	return y / total


def hills(width, height, p):
	wide, sun = width / height, p["sun"]
	y, x = np.mgrid[0:height, 0:width].astype(np.float32)
	u, v = (x / width - 0.5) * wide, y / height           # u is 0 in the middle, v goes from 0 at the top to 1

	# the sky, the light around the sun or moon, and the disc itself
	c = blend(v / p["horizon"], p["sky"])
	if p.get("stars"):
		c = c + stars(width, height, p, v)
	away = np.hypot(u - sun["x"], v - sun["y"])
	c = c + (np.exp(-(away / sun["reach"]) ** 1.1))[..., None] * light(sun["glow"]) * sun["light"] \
		+ np.exp(-(away / (sun["reach"] * 0.35)) ** 1.4)[..., None] * light(sun["glow"]) * sun["light"] * 0.7
	disc = np.clip((sun["size"] - away) * height / 1.6 + 0.5, 0, 1)[..., None]
	c = c * (1 - disc) + light(sun["colour"]) * disc

	# the hills, from the farthest to the nearest
	across = u[0]
	round_ = np.hanning(2 * int(height * 0.09) + 1)
	many = p.get("few", HILLS)
	for i in range(many):
		t = i / (many - 1)
		base = p["top"] + (p["bottom"] - p["top"]) * t ** 1.15
		tall = (0.115 + (0.10 - 0.115) * t) * p.get("height", 1)
		often = 2.3 + (0.9 - 2.3) * t
		line = ridge(across * often + 11.3 * i + p["seed"] * 3.1, p["seed"] * 31 + i, int(round(7 - 4 * t)), 0.46, max(0, 0.55 * (1 - t * 1.6)))
		line = line + 0.35 * np.sin(across * often * 0.8 + i * 2.1 + p["seed"])
		line = base - tall * line
		smooth = np.convolve(np.pad(line, int(height * 0.09), mode="edge"), round_ / round_.sum(), mode="valid")
		deep, below = v - smooth[None, :], v - line[None, :]

		# its colour, darker further down, with a little light along the top
		colour = light(p["far"]) * (1 - t ** p["fall"]) + light(p["near"]) * t ** p["fall"]
		side = np.exp(-((u - sun["x"]) / 0.95) ** 2)
		lit = np.exp(-np.clip(below, 0, 9) / (0.030 + 0.03 * (1 - t))) * (0.35 + 0.65 * side)
		hill = colour[None, None, :] * (1 - 0.22 * np.clip(deep / 0.5, 0, 1))[..., None] + lit[..., None] * light(p["rim"]) * p["rims"] * (1 - 0.55 * t)

		# mist lies at its foot, less and less towards you
		gap = (p["bottom"] - p["top"]) / many * 2.6
		mist = np.clip(deep / gap, 0, 1) ** 1.25 * p["mists"] * (1 - t) ** 0.75
		hill = hill * (1 - mist[..., None]) + light(p["mist"]) * mist[..., None]

		edge = np.clip(below / ((1.0 + 2.2 * (1 - t) ** 2) / height) + 0.5, 0, 1)[..., None]
		c = c * (1 - edge) + hill * edge

	return dark_corners(c, u / wide, v, p)


def dark_corners(c, u, v, p):
	corners = 1 - p["corners"] * np.clip((u * 1.55) ** 2 + ((v - 0.55) * 1.25) ** 2, 0, 1)
	return c * corners[..., None]



# ---- land seen from a hill or from the air ------------------------------------------
# A height for every place, and an eye above it that looks to the horizon. The nearest
# land hides what lies behind; distance fades into the air.

def chances(seed):
	return np.random.default_rng(seed).uniform(-1, 1, (512, 512)).astype(np.float32)


def patch(x, z, dots):
	"""Soft chance over a plane, one bump for every step of 1, between -1 and 1."""
	i, j = np.floor(x), np.floor(z)
	a, b = x - i, z - j
	a, b = a * a * a * (a * (a * 6 - 15) + 10), b * b * b * (b * (b * 6 - 15) + 10)
	i, j = i.astype(np.int64), j.astype(np.int64)
	at = lambda m, n: dots[(j + n) % 512, (i + m) % 512]
	return (at(0, 0) * (1 - a) + at(1, 0) * a) * (1 - b) + (at(0, 1) * (1 - a) + at(1, 1) * a) * b


def rough(x, z, seed, waves, gain=0.5, dot=0, fold=0):
	"""Waves of chance on each other. dot: how much land one dot of the picture covers there;
	finer waves than that would only flicker. fold: 1 makes crests, -1 makes round heads."""
	out, high = 0, 1.
	for w in range(waves):
		k = 2.03 ** w
		v = patch(x * k + 13.7 * w, z * k - 7.1 * w, DOTS(seed + w))
		if fold:
			v = (1 - 2 * np.abs(v)) * fold
		out = out + v * high * np.clip(1.6 - 2.6 * dot * k, 0, 1)
		high *= gain
	return out


_dots = {}
def DOTS(seed):
	if seed not in _dots:
		_dots[seed] = chances(seed)
	return _dots[seed]


def land(width, height, p):
	wide = width / height
	y, x = np.mgrid[0:height, 0:width].astype(np.float32)
	u, v = (x / width - 0.5) * wide, y / height
	sun, eye = p["sun"], p["eye"]
	c = blend(v / p["horizon"], p["sky"])
	if p.get("stars"):
		c = c + stars(width, height, p, v)
	away = np.hypot(u - sun["x"], v - sun["y"])
	glow = np.exp(-(away / sun["reach"]) ** 1.1) * sun["light"] + np.exp(-(away / (sun["reach"] * 0.35)) ** 1.4) * sun["light"] * 0.7
	c = c + glow[..., None] * light(sun["glow"])
	if sun["size"]:
		disc = np.clip((sun["size"] - away) * height / 1.6 + 0.5, 0, 1)[..., None]
		c = c * (1 - disc) + light(sun["colour"]) * disc

	# a strip at a time, or it would need more memory than there is
	for left in range(0, width, 480):
		strip(c[:, left:left + 480], u[0][left:left + 480], height, p)
	return dark_corners(c, u / wide, v, p)


def strip(c, line, height, p):
	sun, eye, width = p["sun"], p["eye"], len(line)
	# from the feet to the horizon, in steps that grow with the distance
	steps = max(1500, round(p.get("steps", 1500) * height / 2160))
	far = np.geomspace(p["near"], p["far"], steps).astype(np.float32)[:, None]
	across = line[None, :] * far / p["zoom"]
	z = np.broadcast_to(far, across.shape)
	dot = far / p["zoom"] / height * 1.5
	shape = p["shape"]
	h = shape(across, z, dot, p)
	e = np.maximum(dot, p.get("fine", 0.004))
	dx = (shape(across + e, z, dot, p) - h) / e
	dz = (shape(across, z + e, dot, p) - h) / e

	# how much light falls on it, and what stands in its way
	to = np.array(p["from"], dtype=np.float32)
	to = to / np.linalg.norm(to)
	size = np.sqrt(dx * dx + dz * dz + 1)
	fall = (-dx * to[0] + to[1] - dz * to[2]) / size
	some = slice(None, None, 4)
	free = np.ones_like(h[:, some])
	for i in range(1, 15):
		s = p["shade"] * (i / 14) ** 1.6
		over = shape(across[:, some] + to[0] * s, z[:, some] + to[2] * s, dot + s * 0.04, p) - (h[:, some] + to[1] * s)
		free = np.minimum(free, 1 - np.clip(over / (s * p.get("blur", 0.10) + 1e-4), 0, 1))
	free = np.stack([np.interp(line, line[some], row) for row in free]) if free.shape[1] > 1 else free
	rgb = p["paint"](across, z, h, fall, free.astype(np.float32), dx, dz, dot, p)
	air = 1 - np.exp(-(far / p["air"]) ** p.get("thick", 1.3))
	low = np.clip((p.get("mist_top", -9) - h) / p.get("mist_deep", 1), 0, 1) * p.get("mists", 0)
	air = 1 - (1 - air) * (1 - low * np.clip(far / p["air"] * 2.5, 0, 1))
	toward = np.exp(-((line[None, :] - sun["x"]) / 0.7) ** 2)[..., None]
	mist = light(p["mist"]) * (1 - toward) + light(p.get("mist_sun", p["mist"])) * toward
	rgb = rgb * (1 - air[..., None]) + mist * air[..., None]

	at = p["horizon"] - (h - eye) / far * p["zoom"]                 # where each place lands in the picture
	rows = (np.arange(height) + 0.5) / height
	for k in range(width):
		col = at[:, k]
		seen = np.r_[True, col[1:] < np.minimum.accumulate(col)[:-1]]
		ys, cs = col[seen][::-1], rgb[seen, k][::-1]
		edge = np.clip((rows - ys[0]) * height + 0.5, 0, 1)[:, None]
		c[:, k] = c[:, k] * (1 - edge) + np.stack([np.interp(rows, ys, cs[:, m]) for m in range(3)], 1) * edge


def stars(width, height, p, v):
	"""Small ones and few bright ones, fewer towards the horizon."""
	chance = np.random.default_rng(p["seed"] * 5)
	n = p["stars"]
	out = np.zeros((height, width, 3))
	x, y = chance.uniform(0, 1, n) * width, chance.uniform(0, 1, n) ** 1.25 * p["horizon"] * height
	big = chance.pareto(2.1, n)
	warm = chance.uniform(0, 1, n)[:, None]
	tint = light("#bcd0ff") * (1 - warm) + light("#fff0dc") * warm
	for i in range(n):
		r = max(0.42, (0.62 + 0.20 * min(big[i], 5)) * height / 2160 * 1.35)
		s, a, b = int(r * 4 + 2), int(x[i]), int(y[i])
		ys, xs = slice(max(0, b - s), b + s + 1), slice(max(0, a - s), a + s + 1)
		j, k = np.mgrid[ys, xs][:, :max(0, height - ys.start), :max(0, width - xs.start)]
		spot = np.exp(-((k - x[i]) ** 2 + (j - y[i]) ** 2) / (2 * r * r))
		out[ys, xs] += (spot * min(1.0, 0.05 + 0.20 * big[i]))[..., None] * tint[i]
	return out * np.clip((p["horizon"] - v) / 0.22, 0, 1)[..., None]


# ---- the lands themselves: a shape, and its paint

def shade(p, fall, free, dark, lit, wrap=0.25):
	k = np.clip((fall + wrap) / (1 + wrap), 0, 1) * (0.25 + 0.75 * free)
	return light(p[dark]) * (1 - k[..., None]) + light(p[lit]) * k[..., None]


def cloud_shape(x, z, dot, p):
	x = x + 0.35 * patch(z * 0.30, x * 0.2, DOTS(p["seed"] + 50))
	wide = rough(x * 0.16, z * 0.34, p["seed"] + 40, 3, 0.5)           # long banks, lying across
	heads = rough(x * 0.62, z * 0.86, p["seed"], 6, 0.43, dot * 0.9, fold=-1)
	return 0.42 * wide + 0.25 * heads * np.clip(0.75 + wide * 1.3, 0.12, 1.7)


def cloud_paint(x, z, h, fall, free, dx, dz, dot, p):
	c = shade(p, fall, 0.35 + 0.65 * free, "dark", "lit", 0.70)
	deep = np.clip((h + 0.52) / 0.85, 0, 1)[..., None]             # it gets darker in between them
	return c * (0.24 + 1.10 * deep ** 1.5)


def dune_shape(x, z, dot, p):
	bend = 1.1 * patch(x * 0.16, z * 0.20, DOTS(p["seed"])) + 0.30 * patch(x * 0.55, z * 0.6, DOTS(p["seed"] + 1))
	def wave(at, skew):
		t = at - np.floor(at)                                          # a long back, a short steep face
		up = np.where(t < skew, t / skew, (1 - t) / (1 - skew))
		return up * up * (3 - 2 * up) * 0.55 + up * 0.45
	big = wave(z * 0.27 + x * 0.15 + bend, 0.72)
	small = wave(z * 0.75 - x * 0.32 + bend * 1.6 + 0.3, 0.7)
	tall = 0.62 + 0.38 * patch(x * 0.13 + 4, z * 0.11, DOTS(p["seed"] + 2))
	blown = 0.0022 * np.sin((z * 30 + x * 9 + bend * 22)) * np.clip(1 - dot * 60, 0, 1)
	return 0.78 * big * tall + 0.15 * small * (1 - 0.6 * big) + blown


def dune_paint(x, z, h, fall, free, dx, dz, dot, p):
	c = shade(p, fall * 1.35, free, "dark", "lit", 0.12)
	return c * (0.90 + 0.10 * np.clip(h / 0.7, 0, 1))[..., None]


def bed(z):
	return 0.55 * np.sin(z * 0.62 + 0.4) * np.clip(z * 0.22, 0, 1) + 0.35 * np.sin(z * 0.27 + 2.2) + 0.12


def valley_shape(x, z, dot, p):
	off = np.abs(x - bed(z)) / (0.09 + 0.010 * z)
	sides = np.abs(x - bed(z) * 0.5 + 0.5 * patch(z * 0.30, x * 0.1, DOTS(p["seed"] + 3)))
	rise = np.clip((sides - 0.45 - 0.13 * z) / 2.6, 0, 1.5)
	hill = rise * rise * (3 - 1.3 * rise) * (0.62 + 0.34 * rough(x * 0.36, z * 0.42, p["seed"], 4, 0.40, dot * 0.45))
	hill = hill + 0.16 * np.clip(rise * 3, 0, 1) * (1 + rough(x * 0.8, z * 0.9, p["seed"] + 30, 4, 0.45, dot))
	flat = 0.035 * (1 + rough(x * 0.9, z * 0.9, p["seed"] + 20, 3, 0.5, dot)) * np.clip(off - 1, 0, 1)
	wooded = np.clip((off - 1.5) * 1.4, 0, 1) * np.clip(0.10 + rise * 3 + 1.8 * patch(x * 1.5, z * 1.5, DOTS(p["seed"] + 9)), 0, 1)
	trees = 0.027 * (1 + rough(x * 24, z * 24, p["seed"] + 60, 2, 0.6, dot * 12, fold=-1)) * wooded
	trees = trees + 0.0075 * rough(x * 130, z * 130, p["seed"] + 64, 3, 0.6, dot * 90) * wooded
	return hill + flat + trees - 0.03 * np.clip(1.15 - off, 0, 1)


def valley_paint(x, z, h, fall, free, dx, dz, dot, p):
	c = shade(p, fall, free, "dark", "lit", 0.18)
	off = np.abs(x - bed(z)) / (0.10 + 0.012 * z)
	water = np.clip((1.02 - off) * 14, 0, 1)[..., None]
	shine = np.clip(0.02 + z * 0.15, 0, 1)[..., None]
	return c * (1 - water) + (light(p["water"]) * (1 - shine) + light(p["shine"]) * shine) * water


# ---- water

def smear(c, far):
	"""Softer upwards and downwards."""
	k = np.hanning(2 * far + 3)[1:-1]
	k /= k.sum()
	pad = np.pad(c, ((far, far), (0, 0), (0, 0)), mode="edge")
	sums = np.fft.irfft(np.fft.rfft(pad, 2 * pad.shape[0], axis=0) * np.fft.rfft(k, 2 * pad.shape[0])[:, None, None], axis=0)
	return sums[2 * far:2 * far + c.shape[0]]


def water(c, p, width, height, above=None):
	"""Below the shore the picture lies on its head, broken by small waves."""
	wide = width / height
	line = int(p["shore"] * height)
	y, x = np.mgrid[0:height - line, 0:width].astype(np.float32)
	d = (y + 0.5) / height
	u = (x / width - 0.5) * wide
	z = 1 / (d + 0.012)                                           # how far away that water is
	waves = rough(u * z * 1.1, z * 2.6, p["seed"] + 80, 4, 0.6, z * 0.0022) * p["waves"]
	still = np.clip(patch(u * z * 0.09, z * 0.32, DOTS(p["seed"] + 90)) * 1.6 + 0.4, 0.25, 1)      # smooth streaks between them
	from_ = np.clip(line - 1 - (d * p.get("squeeze", 1.0) + waves * still * np.clip(d * 6, 0.15, 1)) * height, 0, line - 1)
	up = smear(c[:line], max(2, int(height * p.get("soft", 0.012))))
	i = from_.astype(int)
	k = (from_ - i)[..., None]
	xs = x.astype(int)
	low = up[i, xs] * (1 - k) + up[np.minimum(i + 1, line - 1), xs] * k
	deep = np.clip(d / (1 - p["shore"]), 0, 1)[..., None]
	low = low * (p["mirror"] * (1 - 0.45 * deep)) + light(p["water"]) * (1 - p["mirror"] * (1 - 0.35 * deep))
	if p.get("glint"):                                              # the light's road over the water
		sun = p["sun"]
		road = np.exp(-((u - sun["x"]) / (0.035 + 0.30 * d)) ** 2)
		spark = np.clip(rough(u * z * 2.6, z * 5.5, p["seed"] + 95, 3, 0.6, z * 0.004) * 1.5 - 0.15, 0, 1)
		low = low + (road * (0.22 + 0.78 * spark) * p["glint"] * np.exp(-d * 2.4))[..., None] * light(sun["glow"])
	c[line:] = low
	if above is not None:
		c[:line] = above
	# mist lies on the water, where it ends
	v = np.arange(height)[:, None] / height
	u = (np.arange(width)[None, :] / width - 0.5) * wide
	bank = np.exp(-(np.abs(v - p["shore"] + 0.004) / p["bank"]) ** 1.5) * p["banks"] * np.clip(0.72 + 0.5 * rough(u * 1.3, v * 9, p["seed"] + 70, 3), 0.2, 1)
	return c * (1 - bank[..., None]) + light(p["mist"]) * bank[..., None]


def lake(width, height, p):
	c = hills(width, height, dict(p, corners=0))
	still = hills(width, height, dict(p, corners=0, stars=0)) if p.get("stars") else c      # small stars drown in the waves
	line = int(p["shore"] * height)
	c = water(np.concatenate([still[:line], c[line:]]), p, width, height, c[:line].copy() if p.get("stars") else None)
	y, x = np.mgrid[0:height, 0:width].astype(np.float32)
	return dark_corners(c, x / width - 0.5, y / height, p)


# ---- a wood from above: every tree a cone with a ragged edge

def wood(width, height, p):
	chance = np.random.default_rng(p["seed"])
	wide = width / height
	top = np.full((height, width), -1., np.float32)
	tone = np.zeros((height, width), np.float32)
	step, trees = p["apart"], []
	y, x = np.mgrid[0:height, 0:width].astype(np.float32) / height
	leaf = rough(x * 105, y * 105, p["seed"] + 60, 3, 0.62, 105 / height * 0.8)            # twigs and needles
	for j in np.arange(-0.06, 1.06, step * 0.86):
		for i in np.arange(-wide / 2 - 0.06, wide / 2 + 0.06, step):
			a, b = i + chance.normal(0, step * 0.30), j + chance.normal(0, step * 0.30)
			kind = patch(np.array(a * 1.7 + 3), np.array(b * 1.7 + 8), DOTS(p["seed"] + 5))
			trees.append((a, b, step * chance.uniform(0.55, 1.05) * (1.1 + 0.35 * kind), chance.uniform(0, 1), chance.uniform(0, 6.28), 0.6 * chance.uniform(0, 1) + 0.4 * (0.5 + kind)))
	for a, b, r, high, turn, hue in trees:
		cx, cy, rad = (a / wide + 0.5) * width, b * height, r * height
		s = int(rad * 1.2) + 2
		x0, x1, y0, y1 = max(0, int(cx) - s), min(width, int(cx) + s), max(0, int(cy) - s), min(height, int(cy) + s)
		if x1 <= x0 or y1 <= y0:
			continue
		j, i = np.mgrid[y0:y1, x0:x1].astype(np.float32)
		dx, dy = (i - cx) / rad, (j - cy) / rad
		d, w = np.hypot(dx, dy), np.arctan2(dy, dx) + turn
		n = 9 + int(high * 5)
		arms = 0.5 + 0.5 * np.cos(w * n + 1.4 * np.sin(w * 2 + turn * 3) + d * 2.5)          # its branches, seen from the tip
		rim = 0.86 + 0.07 * arms + 0.06 * np.sin(w * 2 + turn) + 0.12 * leaf[y0:y1, x0:x1]
		tall = 0.40 + 0.75 * high + (1 - (d / rim) ** 1.25) * 0.95 + 0.05 * arms * d + 0.17 * leaf[y0:y1, x0:x1]
		here = (d < rim) & (tall > top[y0:y1, x0:x1])
		top[y0:y1, x0:x1][here] = tall[here]
		tone[y0:y1, x0:x1][here] = hue
	ground = top < 0
	top[ground] = 0.05
	soft = max(1, round(height / 1500))
	k = np.pad(top, soft, mode="edge")
	top = sum(k[soft + a:soft + a + height, soft + b:soft + b + width] for a in (-soft, 0, soft) for b in (-soft, 0, soft)) / 9
	gy, gx = np.gradient(top, 1 / height)
	gx, gy = gx * step * 0.9, gy * step * 0.9
	fx, fy = p["from"]
	fall = (gx * fx + gy * fy) / np.sqrt(gx * gx + gy * gy + 0.55)
	lit = np.clip(0.42 - 0.62 * fall, 0, 1)
	y, x = np.mgrid[0:height, 0:width].astype(np.float32)
	u, v = (x / width - 0.5) * wide, y / height
	body = light(p["dark"]) * (1 - tone[..., None]) + light(p["other"]) * tone[..., None]
	depth = np.clip(top / 1.7, 0, 1)
	c = body * (0.25 + 0.95 * depth)[..., None] + (lit ** 1.7 * depth ** 1.3)[..., None] * light(p["lit"]) * 0.26
	# mist between the trees; only the tips look out where it is thick
	n = rough(u * 1.15 + 1.7, v * 1.5 + v * u * 0.3, p["seed"] + 30, 5, 0.5)
	path = np.exp(-((u * 0.55 + (v - 0.5) * 0.95 + 0.16 * np.sin(u * 2.6 + 1)) / 0.24) ** 2)
	thick = np.clip(0.98 + 0.62 * n + 0.50 * path, 0.45, 1.9)
	over = np.clip((thick * 1.8 - top + 0.25) / 1.75, 0, 1)
	over = over * over * (3 - 2 * over) * 0.97
	glow = np.exp(-(np.hypot(u - p["sun"]["x"], v - p["sun"]["y"]) / 0.95) ** 2)[..., None]
	mist = light(p["mist"]) * (1 - glow) + light(p["mist_sun"]) * glow
	c = c * (0.72 + 0.55 * glow) * (1 - over[..., None]) + mist * over[..., None]
	return dark_corners(c, u / wide, v, p)


def save(name, width, height):
	theme, paint, p = PICTURES[name]
	c = stored(paint(width, height, p))
	# a breath of grain, so the soft sky shows no steps; always the same grain
	chance = np.random.default_rng(7)
	c = np.clip(c + chance.normal(0, 1.1 / 255, (height, width, 1)), 0, 1) * 255
	c = (c + chance.uniform(0, 1, c.shape)).clip(0, 255).astype(np.uint8)
	to = Path(theme)
	to.mkdir(exist_ok=True)
	quality = 93                                                      # below 900 kB: a fine wood needs more room than a sky
	while True:
		Image.fromarray(c).save(to / (name + ".jpg"), quality=quality, subsampling=0 if quality > 88 else 2, optimize=True)
		if (to / (name + ".jpg")).stat().st_size < 900_000 * width * height / 8294400 or quality < 60:
			break
		quality -= 3


NIGHT = dict(sky=[(0, "#0b1024"), (0.45, "#141c3e"), (0.8, "#2a3a6e"), (1, "#4a63a0")], corners=0.28)
PASTEL = dict(sky=[(0, "#a8c3dc"), (0.5, "#cadbe8"), (0.85, "#eceeea"), (1, "#f7efe2")], corners=0.08)
FOREST = dict(sky=[(0, "#1f3a36"), (0.42, "#47665a"), (0.78, "#a9b38c"), (1, "#e6cf9c")], corners=0.26)

PICTURES = {
	"moonlit-hills": ("Glass night", hills, dict(NIGHT,
		seed=5, far="#3d5390", near="#080c1c", fall=0.62, horizon=0.72,       # the hills, from the farthest to the nearest
		sun=dict(x=0.46, y=0.30, size=0.040, colour="#e6eeff", glow="#8fb0ff", reach=0.40, light=0.16),
		top=0.55, bottom=0.95, rim="#a9c2ff", rims=0.05, mist="#4b66a6", mists=0.62)),
	"calm-sea": ("Glass night", lake, dict(NIGHT,
		seed=3, far="#35498a", near="#141c3e", fall=0.8, horizon=0.60, stars=2600, few=2,
		sun=dict(x=0.10, y=0.605, size=0, colour="#ffffff", glow="#8fb0ff", reach=0.42, light=0.34),
		top=0.585, bottom=0.60, height=0.30, rim="#a9c2ff", rims=0.03, mist="#6f8bd0", mists=0.5,
		shore=0.60, waves=0.035, mirror=0.86, water="#0a1026", soft=0.012, glint=0.30, bank=0.020, banks=0.45)),
	"above-the-clouds": ("Glass night", land, dict(NIGHT,
		seed=4, horizon=0.40, stars=900, shape=cloud_shape, paint=cloud_paint, eye=1.35, zoom=1.15, near=1.0, far=60, fine=0.03, steps=6000,
		sun=dict(x=0.34, y=0.20, size=0.034, colour="#e6eeff", glow="#8fb0ff", reach=0.42, light=0.20),
		dark="#131d45", lit="#9db3f2", shade=1.0, blur=0.5, air=16, mist="#33477f", mist_sun="#5f7bc0", **{"from": (0.62, 0.42, 0.50)})),
	"soft-hills": ("Soft pastel", hills, dict(PASTEL,
		seed=8, far="#b4c8d8", near="#4c6b82", fall=0.95, horizon=0.75,
		sun=dict(x=0.46, y=0.33, size=0.043, colour="#fffdf6", glow="#fff0d2", reach=0.42, light=0.22),
		top=0.56, bottom=0.96, rim="#ffffff", rims=0.07, mist="#edf1f1", mists=0.80)),
	"misty-lake": ("Soft pastel", lake, dict(PASTEL,
		seed=21, far="#b9cddb", near="#5f8296", fall=0.9, horizon=0.60, few=4,
		sun=dict(x=-0.16, y=0.36, size=0, colour="#fffdf6", glow="#fff0d2", reach=0.50, light=0.20),
		top=0.44, bottom=0.60, height=1.1, rim="#ffffff", rims=0.06, mist="#f0f3f2", mists=0.85,
		shore=0.60, waves=0.014, mirror=0.90, water="#9fbccb", soft=0.010, bank=0.050, banks=0.80)),
	"morning-dunes": ("Soft pastel", land, dict(PASTEL,
		seed=6, horizon=0.36, shape=dune_shape, paint=dune_paint, eye=1.45, zoom=1.05, near=1.1, far=40, fine=0.01,
		sun=dict(x=-0.52, y=0.20, size=0, colour="#fffdf6", glow="#fff0d2", reach=0.55, light=0.22),
		dark="#8fa9bd", lit="#fbeedd", shade=1.6, blur=0.12, air=15, mist="#e3eaec", mist_sun="#f7f0e4", **{"from": (-0.80, 0.42, 0.10)})),
	"misty-ridges": ("Forest dusk", hills, dict(FOREST,
		seed=11, far="#6f9079", near="#07120d", fall=0.60, horizon=0.74,
		sun=dict(x=0.46, y=0.40, size=0.046, colour="#fff3d6", glow="#ffdfa3", reach=0.38, light=0.20),
		top=0.55, bottom=0.95, rim="#ffe9b8", rims=0.05, mist="#8fae93", mists=0.60)),
	"river-valley": ("Forest dusk", land, dict(FOREST,
		seed=14, horizon=0.36, shape=valley_shape, paint=valley_paint, eye=1.30, zoom=1.10, near=1.0, far=45, fine=0.005, steps=6000,
		sun=dict(x=0.10, y=0.27, size=0.036, colour="#fff3d6", glow="#ffdfa3", reach=0.40, light=0.24),
		dark="#0c1b14", lit="#6f8a52", water="#54705f", shine="#e9d6a4", shade=1.5, blur=0.12, air=10, thick=1.15, mist="#7f9f88", mist_sun="#cfc293",
		mist_top=0.26, mist_deep=0.42, mists=0.50, **{"from": (0.30, 0.34, 0.72)})),
	"wood-from-above": ("Forest dusk", wood, dict(FOREST,
		seed=9, apart=0.036, dark="#0f231a", other="#1d3626", lit="#b9bf74", mist="#7d9c86", mist_sun="#d9cf9f",
		sun=dict(x=0.50, y=0.08), **{"from": (0.75, -0.65)})),
}


if __name__ == "__main__":
	size = [int(a) for a in sys.argv[1:] if a.isdigit()] or [3840, 2160]
	names = [a for a in sys.argv[1:] if not a.isdigit()] or list(PICTURES)
	unknown = [n for n in names if n not in PICTURES]
	if len(size) != 2 or unknown:
		sys.exit("python3 make.py [WIDTH HEIGHT] [" + " ".join(PICTURES) + "]")
	for name in names:
		save(name, *size)
