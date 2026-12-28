#!/usr/bin/env python3
"""Two more skies for the look "Constellations", out of night-sky.jpg:

	python3 skies.py          Constellations/clear-night.jpg   darker, fewer stars, each one sharp
	                          Constellations/deep-sky.jpg      colour in the Milky Way
	python3 skies.py lights ../shell/sky
	                          the small pictures for the other ways a star and a line can look:
	                          sun0 to sun6 and ray0 to ray6, dust, loose and dash

First the small stars are taken out of the first sky, so only its glow is left. Each new
one gives that glow other colours and gets stars of its own. The colours of Deep sky are
painted, no telescope saw them. It needs ImageMagick, and nothing for Python.
"""

import math
import os
import subprocess
import sys
from array import array

HERE = os.path.dirname(os.path.abspath(__file__)) + "/Constellations/"
WIDE, HIGH = 3840, 2160
KINDS = (-0.22, 0, 0.30, 0.60, 1, 1.35, 1.80)              # how blue or orange a star is, as in stars.py


def magick(*args, **more):
	return subprocess.run(["magick", *map(str, args)], check=True, **more)


class Chance:
	"""The same dice every time, so a sky never changes by itself."""

	def __init__(self, seed):
		self.seed = seed

	def roll(self):
		self.seed = self.seed * 16807 % 2147483647
		return self.seed / 2147483647

	def bell(self):
		return math.sqrt(-2 * math.log(self.roll())) * math.cos(2 * math.pi * self.roll())


def warmth(bv):
	"""The light of a star as red, green, blue; stars.py says where it comes from."""
	hot = 4600 * (1 / (0.92 * bv + 1.7) + 1 / (0.92 * bv + 0.62))

	def glow(wave, heat):
		return 1 / (wave ** 5 * (math.exp(0.014388 / (wave * heat)) - 1))
	light = [glow(w, hot) / glow(w, 6000) for w in (612e-9, 549e-9, 465e-9)]
	return [v / max(light) for v in light]


def between(points, at):
	for (a, u), (b, v) in zip(points, points[1:]):
		if at <= b:
			return u + (v - u) * (at - a) / (b - a)
	return points[-1][1]


def stars(sky, many, steep, top):
	"""Lays stars over the picture, more of them where the Milky Way lies. The drawing is
	2560 wide, whatever the picture is; "steep" says how rare the bright ones are."""
	chance, k, w, h = Chance(7), WIDE / 2560, 2560, 1440
	inks = [[255 * (0.25 + 0.75 * v) for v in warmth(bv)] for bv in KINDS]
	strong, white = ((0, 1), (0.18, 0.95), (0.42, 0.2), (1, 0)), ((0, 1), (0.18, 0), (1, 0))
	n = 0
	while n < many:
		x, y = chance.roll() * w, chance.roll() * h
		a, b, lean = x / h - w / h / 2, y / h - 0.5, math.radians(-27)
		along, across = a * math.cos(lean) + b * math.sin(lean), -a * math.sin(lean) + b * math.cos(lean)
		off, thick = across - 0.01 - 0.03 * math.sin(along * 2.1 + 0.6), 0.135 + 0.06 * math.exp(-((along - 0.44) / 0.36) ** 2)
		core = math.exp(-abs(off / thick) ** 1.6) * (0.6 + 0.62 * math.exp(-((along - 0.44) / 0.4) ** 2))
		if chance.roll() > 0.2 + 0.8 * core:
			continue
		n += 1
		size = min(top, 0.10 * (chance.roll() + 1e-6) ** (-1 / steep))
		ink = inks[max(0, min(6, round(2.4 + 1.5 * chance.bell())))]
		cx, cy, r, there = x * k, y * k, (3.2 + 11 * size) * k / 2, min(1, 0.28 + 1.5 * size)
		for j in range(max(0, int(cy - r)), min(HIGH, int(cy + r) + 1)):
			for i in range(max(0, int(cx - r)), min(WIDE, int(cx + r) + 1)):
				# four looks into each pixel, or the smallest ones flicker in size
				cover = pale = 0
				for u, v in ((0.25, 0.25), (0.75, 0.25), (0.25, 0.75), (0.75, 0.75)):
					far = math.hypot(i + u - cx, j + v - cy) / r
					if far < 1:
						cover += between(strong, far) * there / 4
						pale += between(white, far) / 4
				if cover > 0:
					at = (j * WIDE + i) * 3
					for c in range(3):
						sky[at + c] = round(sky[at + c] * (1 - cover) + 257 * (ink[c] + (255 - ink[c]) * pale) * cover)


def save(name, recipe, *how):
	raw = magick(*recipe, "-resize", f"{WIDE}x{HIGH}!", "-colorspace", "sRGB", "-endian", "LSB", "-depth", 16, "rgb:-", stdout=subprocess.PIPE).stdout
	sky = array("H", raw)
	stars(sky, *how)
	# a breath of grain, so the dark shows no steps
	magick("-size", f"{WIDE}x{HIGH}", "-depth", 16, "-endian", "LSB", "rgb:-", "-seed", 1, "-attenuate", 0.05, "+noise", "Gaussian",
		"-depth", 8, "-strip", "-interlace", "Plane", "-sampling-factor", "4:4:4", "-quality", 88, HERE + name, input=sky.tobytes())
	print(name, os.path.getsize(HERE + name) // 1000, "KB")


# ---- the small pictures ----------------------------------------------------------------

def sun(bv, rays, size=192):
	"""One star in its true colour: white in the middle, a wide glow, and maybe four fine rays."""
	ink, half, out = [255 * v ** 0.95 for v in warmth(bv)], size / 2, bytearray()
	stops = [(0, (255, 255, 255, 1)), (0.036, (255, 255, 255, 1))] + [(at, (*ink, a)) for at, a in ((0.068, 0.92), (0.12, 0.40), (0.25, 0.13), (0.52, 0.035), (1, 0))]
	ray = [(0, (255, 255, 255, 1)), (0.3, (*ink, 0.8)), (1, (*ink, 0))]

	def colour(steps, at):
		for (a, u), (b, v) in zip(steps, steps[1:]):
			if at <= b:
				return [p + (q - p) * (at - a) / (b - a) for p, q in zip(u, v)]
		return [*steps[-1][1][:3], 0]
	looks = [(i + 0.5) / 4 for i in range(4)]
	for y in range(size):
		for x in range(size):
			total = [0.0] * 4
			for v in looks:
				for u in looks:
					dx, dy = abs(x + u - half), abs(y + v - half)
					far = math.hypot(dx, dy)
					r, g, b, a = colour(stops, far / half)
					along, across = max(dx, dy), min(dx, dy)
					if rays and along < 94:
						t = (math.sqrt(784 + 264 * along) - 28) / 132          # how far on the ray's edge this is
						if across < 3.4 * (1 - t) ** 2 + 2 * t * (1 - t):
							r2, g2, b2, a2 = colour(ray, far / 94)
							over = a2 + a * (1 - a2)
							if over:
								r, g, b = ((n * a2 + o * a * (1 - a2)) / over for n, o in ((r2, r), (g2, g), (b2, b)))
							a = over
					for i, c in enumerate((r * a, g * a, b * a, a)):
						total[i] += c
			a = total[3]
			out += bytes([round(c / a) if a else 255 for c in total[:3]] + [round(255 * a / 16)])
	return size, size, out


def grains(wide, high, spread, k):
	"""A strip of stardust that can stand beside itself without a seam. k: dots for each point."""
	chance, w, h, many = Chance(11), wide * k, high * k, round(wide / 1.9)
	light = [[0.0] * 4 for _ in range(w * h)]
	for i in range(many):
		r, u = chance.roll(), chance.roll()
		cx, cy = (i + r) * wide / many * k, (high / 2 + (u - 0.5) * 2 * spread * (0.35 + 0.65 * r)) * k
		size, there = (0.55 + 1.15 * (r * u) ** 0.8) * k, 0.45 + 0.55 * abs(math.sin(i * 1.7))
		ink = (255, 255, 255) if r > 0.7 else (188, 220, 255) if r > 0.3 else (255, 227, 191)
		for y in range(max(0, int(cy - size)), min(h, int(cy + size) + 1)):
			for x in range(int(cx - size) - 1, int(cx + size) + 2):
				cover = sum(math.hypot(x + a - cx, y + b - cy) < size for a in (0.125, 0.375, 0.625, 0.875) for b in (0.125, 0.375, 0.625, 0.875)) / 16 * there
				if cover:
					p = light[y * w + x % w]
					over = cover + p[3] * (1 - cover)
					for c in range(3):
						p[c] = (ink[c] * cover + p[c] * p[3] * (1 - cover)) / over
					p[3] = over
	return w, h, bytes(v for p in light for v in (round(p[0]), round(p[1]), round(p[2]), round(255 * p[3])))


def dash(k):
	"""One dash of a star chart and the room after it, 9 points long."""
	w, h, out = 9 * k, 5 * k, bytearray()
	for y in range(h):
		for x in range(w):
			thick = max(0, min(y + 1, (2.5 + 0.65) * k) - max(y, (2.5 - 0.65) * k))
			long = max(0, min(x + 1, 7 * k) - max(x, 2 * k))
			out += bytes((214, 232, 255, round(255 * 0.95 * thick * long)))
	return w, h, out


def lights(folder):
	made = {"%s%d" % (n, i): sun(bv, n == "ray") for n in ("sun", "ray") for i, bv in enumerate(KINDS)}
	for k, end in ((1, ""), (2, "@2x")):
		made |= {"dust" + end: grains(512, 24, 1, k), "loose" + end: grains(512, 24, 7, k), "dash" + end: dash(k)}
	for name, (w, h, dots) in made.items():
		magick("-size", f"{w}x{h}", "-depth", 8, "rgba:-", "-strip", "-define", "png:compression-level=9", f"{folder}/{name}.png", input=bytes(dots))
	print(len(made), "pictures,", sum(os.path.getsize(f"{folder}/{n}.png") for n in made) // 1000, "KB")


if __name__ == "__main__":
	if sys.argv[1:2] == ["lights"]:
		lights(sys.argv[2] if len(sys.argv) > 2 else ".")
		sys.exit()
	tmp = os.environ.get("TMPDIR", "/tmp") + "/skies-%d-" % os.getpid()
	veil, field, glow, tint = (tmp + n + ".miff" for n in ("veil", "field", "glow", "tint"))
	try:
		magick(HERE + "night-sky.jpg", "-depth", 16, "-resize", "1920x1080", "-statistic", "Median", "7x7", "-statistic", "Median", "7x7", "-blur", "0x1.6", veil)
		save("clear-night.jpg", (veil, "-modulate", "80,125", "-sigmoidal-contrast", "3.4x24%", "-level", "2%,97%"), 3000, 1.05, 0.55)
		# the colours, laid out large and soft, and the glow that carries them
		spots = (("255,196,150", "1360,330 330,190"), ("255,150,150", "1400,300 120,70"), ("190,140,255", "820,620 300,130"),
			("255,120,160", "560,760 90,60"), ("255,120,160", "1690,190 70,46"), ("110,205,235", "190,860 260,160"))
		draw = [part for ink, where in spots for part in ("-fill", f"rgb({ink})", "-draw", f"ellipse {where} 0,360")]
		magick("-size", "1920x1080", "xc:rgb(120,158,255)", *draw, "-depth", 16, "-resize", "25%", "-blur", "0x23.75", "-resize", "1920x1080!", field)
		magick(veil, "-colorspace", "Gray", "-level", "5%,46%", "-evaluate", "pow", 1.25, glow)
		magick(glow, "-colorspace", "sRGB", field, "-compose", "multiply", "-composite", tint)
		save("deep-sky.jpg", (veil, "-modulate", "62,150", tint, "-compose", "blend", "-define", "compose:args=62,62", "-composite", "-sigmoidal-contrast", "2.6x22%"), 7000, 1.35, 0.5)
	finally:
		for f in (veil, field, glow, tint):
			if os.path.exists(f):
				os.remove(f)
