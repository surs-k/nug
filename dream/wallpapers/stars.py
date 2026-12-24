#!/usr/bin/env python3
"""The night sky behind the look "Constellations", and the small pictures of a
star that the desktop lays over it. All of it comes from numbers, so there is no
photo and nobody else's picture in it.

	python3 stars.py                     the sky, 3840 x 2160, as Constellations/night-sky.jpg
	python3 stars.py 5120 1440           in another size
	python3 stars.py glows ../shell/sky  the small pictures: one star for each colour, a glow, a beam

It is made the way a camera sees it: light adds up, dust takes blue away first,
and only at the very end it becomes a picture. "seed" gives another sky.
It needs numpy and Pillow.
"""

import os
import sys

import numpy as np
from PIL import Image

SEED = 1
LEAN = -27                     # how the Milky Way lies, in degrees; less than 0 rises to the right


# ---- clouds of chance: many sizes at once, the big ones strongest -------------------

def clouds(height, width, rough, seed, big=0.5, long=1.0, lean=LEAN):
	"""rough: 2 is grainy, 4 is soft. big: the largest cloud, in heights of the picture.
	long: drawn out along the Milky Way by this much. Comes back with 0 as its middle, 1 as its spread."""
	chance = np.random.default_rng(SEED * 1000 + seed)
	x, y = np.fft.rfftfreq(width)[None, :], np.fft.fftfreq(height)[:, None]
	a = np.radians(lean)
	along, across = (x * np.cos(a) + y * np.sin(a)) * long, -x * np.sin(a) + y * np.cos(a)
	power = (along ** 2 + across ** 2 + (1 / (big * height)) ** 2) ** (-rough / 4)
	# the big shapes come from a small sheet of chance, so the sky is the same in every size
	h, w = 540, 2 * round(270 * width / height)
	sheet = np.fft.rfft2(chance.standard_normal((h, w), np.float32))
	noise = sheet if (h, w) == (height, width) else np.fft.rfft2(chance.standard_normal((height, width), np.float32))
	if noise is not sheet and height > h:
		k = (height * width / (h * w)) ** 0.5
		noise[:h // 2, :w // 2] = sheet[:h // 2, :w // 2] * k
		noise[-(h // 2):, :w // 2] = sheet[-(h // 2):, :w // 2] * k
	out = np.fft.irfft2(noise * power, s=(height, width)).astype(np.float32)
	return (out - out.mean()) / out.std()


def pushed(field, dx, dy):
	"""The same picture with every place moved a little, so clouds curl like smoke."""
	h, w = field.shape
	y, x = np.mgrid[0:h, 0:w].astype(np.float32)
	x, y = x + dx, y + dy
	i, j = np.floor(x).astype(np.int32), np.floor(y).astype(np.int32)
	u, v = x - i, y - j
	i0, i1, j0, j1 = i % w, (i + 1) % w, j % h, (j + 1) % h
	return (field[j0, i0] * (1 - u) + field[j0, i1] * u) * (1 - v) + (field[j1, i0] * (1 - u) + field[j1, i1] * u) * v


def soft(a, b, v):
	k = np.clip((v - a) / (b - a), 0, 1)
	return k * k * (3 - 2 * k)


# ---- the colour of a star, from how blue or yellow it is measured (B-V) ---------------

def warmth(bv):
	"""Light as red, green, blue. A star's B-V tells how hot it is (Ballesteros 2012,
	EPL 97, 34008); how it glows then is Planck's law at the three colours of a screen."""
	bv = np.clip(np.asarray(bv, float), -0.35, 2)
	hot = 4600 * (1 / (0.92 * bv + 1.7) + 1 / (0.92 * bv + 0.62))
	waves = np.array([612e-9, 549e-9, 465e-9])
	light = 1 / (waves ** 5 * (np.exp(0.014388 / (waves * hot[..., None])) - 1))
	sun = 1 / (waves ** 5 * (np.exp(0.014388 / (waves * 6000.)) - 1))
	light = light / sun
	return light / light.max(-1, keepdims=True)


# ---- the sky ----------------------------------------------------------------------------

def sky(width, height):
	wide, chance = width / height, np.random.default_rng(SEED)
	y, x = np.mgrid[0:height, 0:width].astype(np.float32)
	x, y = (x / height - wide / 2), (y / height - 0.5)            # 0 is the middle, 1 is the height of the picture
	a = np.radians(LEAN)
	along, across = x * np.cos(a) + y * np.sin(a), -x * np.sin(a) + y * np.cos(a)

	# the Milky Way: a broad faint glow, a narrower one in it, brighter towards one end
	drift = 0.020 * clouds(height, width, 4.6, 1, 0.9) + 0.030 * np.sin(along * 2.1 + 0.6)
	off = across - 0.010 - drift
	swell = 0.60 + 0.62 * np.exp(-((along - 0.44) / 0.40) ** 2) + 0.24 * np.exp(-((along + 0.60) / 0.30) ** 2)
	thick = 0.135 + 0.060 * np.exp(-((along - 0.44) / 0.36) ** 2)
	halo, core = np.exp(-(off / (thick * 2.1)) ** 2), np.exp(-np.abs(off / thick) ** 1.6)

	curl = height * 0.026                                                      # big slow curls only: small ones look like marble
	dx, dy = curl * clouds(height, width, 5.4, 2, 0.45), curl * clouds(height, width, 5.4, 3, 0.45)
	heaps = pushed(clouds(height, width, 4.0, 4, 0.42, 1.8), dx, dy)             # clouds of stars too far to tell apart
	fine = clouds(height, width, 2.9, 5, 0.10, 1.2)                             # the smallest are not pushed: drawn out they look like silk
	glow = (0.20 * halo + 0.80 * core * np.exp(0.40 * heaps + 0.13 * fine)) * swell

	# dust lies along the middle in torn bands with threads hanging off, and takes blue before red
	folds = pushed(clouds(height, width, 4.1, 6, 0.42, 2.0), dx, dy)
	torn = pushed(clouds(height, width, 3.0, 7, 0.14, 1.4), dx * 0.3, dy * 0.3)
	thread = pushed(clouds(height, width, 3.6, 8, 0.24, 1.2), dx * 0.5, dy * 0.5)
	lane = np.exp(-np.abs((off - 0.012 + 0.022 * folds) / (thick * 0.42)) ** 2)
	dust = 1.9 * lane * (soft(-1.1, 2.0, folds + 0.45 * torn) ** 1.2 + 0.08)
	dust += 0.85 * np.exp(-(off / (thick * 1.15)) ** 2) * soft(0.55, 1.0, 1 - np.abs(thread) * 0.70) * soft(-0.5, 1.5, 0.7 * folds + 0.6 * torn)
	light = glow[..., None] * np.exp(-dust[..., None] * np.array([0.86, 1.0, 1.17], np.float32))

	warm = np.clip(0.16 + 0.62 * np.exp(-((along - 0.44) / 0.34) ** 2) * core, 0, 1)[..., None]
	tint = np.array([0.60, 0.79, 1.26], np.float32) * (1 - warm) + np.array([1.12, 0.95, 0.86], np.float32) * warm
	light = light * tint

	# a few far clouds of hydrogen, small and red, only where the dust lets them through
	for at, side, size, much in ((0.30, 0.040, 0.012, 0.55), (0.37, -0.030, 0.007, 0.5), (-0.10, -0.034, 0.010, 0.36), (-0.52, 0.030, 0.015, 0.42), (0.62, 0.020, 0.008, 0.45), (-0.33, 0.045, 0.006, 0.40)):
		spot = np.exp(-(((along - at) / size) ** 2 + ((off - side) / (size * 0.8)) ** 2) ** 0.7) * (0.55 + 0.45 * soft(-1, 1, fine))
		light += (spot * much * 0.30)[..., None] * np.array([1.0, 0.24, 0.44], np.float32) * np.exp(-0.5 * dust)[..., None]

	# the sky itself is not black: a deep blue, a breath lighter in the middle
	calm = np.exp(-((x / (wide * 0.62)) ** 2 + (y / 0.62) ** 2))[..., None]
	night = np.array([0.0021, 0.0037, 0.0108], np.float32) * (0.60 + 0.55 * calm)
	picture = night + light * 0.036

	# where the glow is, it is made of stars: so many that most share a pixel with another
	k = height / 2160
	thickly = 0.018 + 0.20 * np.clip(light.mean(-1) / 0.75, 0, 1) ** 0.9
	dots = (chance.random((height, width), np.float32) < thickly) * np.minimum(0.0085 * np.maximum(chance.random((height, width), np.float32), 1e-6) ** (-1 / 1.55), 0.11)
	hue = warmth(chance.normal(0.55, 0.42, (height // 4 + 1, width // 4 + 1)))[np.arange(height)[:, None] // 4, np.arange(width)[None, :] // 4].astype(np.float32)
	if k > 0.7:
		dots = 0.46 * dots + 0.10 * (np.roll(dots, 1, 0) + np.roll(dots, -1, 0) + np.roll(dots, 1, 1) + np.roll(dots, -1, 1)) + 0.035 * (np.roll(dots, (1, 1), (0, 1)) + np.roll(dots, (1, -1), (0, 1)) + np.roll(dots, (-1, 1), (0, 1)) + np.roll(dots, (-1, -1), (0, 1)))
	picture += dots[..., None] * (0.35 + 0.65 * hue) * 1.25

	picture += stars(width, height, light.mean(-1), chance)
	picture *= (1 - 0.42 * np.clip((x / (wide * 0.60)) ** 2 + (y / 0.62) ** 2, 0, 1.25) ** 1.25)[..., None]
	return picture


def stars(width, height, glow, chance):
	"""Thousands of them. Each step fainter there are about three times as many, and
	more where the Milky Way is. A bright one spreads a little light around itself."""
	out = np.zeros((height, width, 3), np.float32)
	k = height / 2160
	many = int(42000 * (width / height) / (16 / 9))
	place = 0.34 + 2.3 * glow / glow.max()
	px, py = (chance.random(many * 4) * width).astype(int), (chance.random(many * 4) * height).astype(int)
	keep = chance.random(many * 4) < (place / place.max())[py, px]
	px, py = px[keep][:many], py[keep][:many]
	n = len(px)
	bright = 0.017 * (chance.random(n) + 1e-9) ** (-1 / 1.30)
	bright = np.minimum(bright, 0.30 + 0.22 * chance.random(n))         # never as bright as the stars you link
	# most are white, some blue, some orange, as in a catalogue of real ones
	kinds = chance.choice(3, n, p=[0.42, 0.33, 0.25])
	bv = np.select([kinds == 0, kinds == 1], [chance.normal(0.02, 0.12, n), chance.normal(0.52, 0.17, n)], chance.normal(1.18, 0.24, n))
	colour = warmth(bv).astype(np.float32)
	colour = 0.30 + 0.70 * colour
	fx, fy = chance.random(n), chance.random(n)

	def drop(which, reach, shape):
		"""Adds the light of these stars, each spread out as shape(distance) says."""
		step = np.arange(-reach, reach + 1)
		for j in step:
			for i in step:
				far = np.hypot(i - fx[which] + 0.5, j - fy[which] + 0.5)
				add = shape(far)[:, None] * colour[which] * bright[which][:, None]
				np.add.at(out, ((py[which] + j) % height, (px[which] + i) % width), add.astype(np.float32))

	small = max(0.62, 0.80 * k)
	drop(np.arange(n), 2, lambda r: np.exp(-0.5 * (r / small) ** 2))
	some = np.nonzero(bright > 0.16)[0]
	drop(some, int(5 * k) + 2, lambda r: 0.40 * np.exp(-0.5 * (r / (1.15 * k)) ** 2) + 0.022 * np.exp(-r / (2.4 * k)))
	few = np.nonzero(bright > 0.28)[0]
	drop(few, int(15 * k) + 2, lambda r: 0.40 * np.exp(-0.5 * (r / (1.4 * k)) ** 2) + 0.016 * np.exp(-r / (4.0 * k)))
	return out


def stored(light):
	"""From light to the numbers in a file: bright parts bend over softly, dark ones stay."""
	light = np.clip(light, 0, None)
	peak = light.max(-1, keepdims=True)
	bent = (1 - np.exp(-1.35 * peak)) / 1.0
	light = light * bent / np.maximum(peak, 1e-6)
	light = light + 0.35 * np.clip(peak - 0.75, 0, 1) * (bent - light)         # the brightest turn white
	light = np.clip(light, 0, 1)
	return np.where(light <= 0.0031308, light * 12.92, 1.055 * light ** (1 / 2.4) - 0.055)


def save(name, width, height):
	c = stored(sky(width, height))
	# a breath of grain and an honest roll of the dice, so the dark shows no steps
	chance = np.random.default_rng(SEED + 1)
	c = c + chance.normal(0, 0.9 / 255, (height, width, 1))
	c = (np.clip(c, 0, 1) * 255 + chance.random(c.shape)).clip(0, 255).astype(np.uint8)
	Image.fromarray(c).save(name + ".jpg", quality=88, subsampling=0, optimize=True, progressive=True)


def glows(folder):
	"""One star for each colour, star0.png (blue) to star6.png (deep orange), as a camera
	with a soft filter shows it: white in the middle, its colour in the glow around."""
	size = 96
	y, x = np.mgrid[0:size, 0:size] + 0.5 - size / 2
	far = np.hypot(x, y)
	core = np.exp(-(far / 2.3) ** 2)
	halo = 0.40 * np.exp(-far / 4.6) + 0.105 * np.exp(-far / 13)
	light = np.clip(1.15 * core + halo, 0, 1) * np.clip(1 - (far / (size / 2)) ** 2, 0, 1) ** 1.6
	white = np.clip(core * 1.25 + 0.10, 0, 1)[..., None]
	chance = np.random.default_rng(SEED)
	for i, bv in enumerate(KINDS):
		colour = warmth(bv) ** 0.80                          # a little stronger than it is, or the eye does not see it
		c = np.concatenate([colour * (1 - white) + white, light[..., None]], -1) * 255
		Image.fromarray((c + chance.random(c.shape)).clip(0, 255).astype(np.uint8), "RGBA").save("%s/star%d.png" % (folder, i), optimize=True)
	# the glow of a star you are near, and the light between two linked ones
	size = 128
	y, x = np.mgrid[0:size, 0:size] + 0.5 - size / 2
	far = np.hypot(x, y) / (size / 2)
	small(folder + "/halo.png", (0.62 * np.exp(-(far / 0.30) ** 2) + 0.30 * np.exp(-(far / 0.62) ** 2)) * np.clip(1 - far ** 2, 0, 1) ** 1.2, (150, 196, 255), chance)
	y, x = np.mgrid[0:48, 0:256] + 0.5
	y, ends = abs(y - 24), np.clip(np.minimum(x, 256 - x) / 26, 0, 1)
	small(folder + "/beam.png", (0.95 * np.exp(-(y / 1.7) ** 2) + 0.26 * np.exp(-(y / 7) ** 2)) * np.clip(1 - (y / 24) ** 2, 0, 1) * ends ** 0.8, (190, 218, 255), chance)


def small(name, strong, colour, chance):
	strong = (strong * 255 + chance.random(strong.shape)).clip(0, 255) * (strong > 0)
	Image.fromarray(np.dstack([np.full(strong.shape, c) for c in colour] + [strong]).astype(np.uint8), "RGBA").save(name, optimize=True)


KINDS = (-0.22, 0.0, 0.30, 0.60, 1.0, 1.35, 1.80)          # B-V of each; core/Sky.qml picks the nearest


if __name__ == "__main__":
	if sys.argv[1:2] == ["glows"]:
		glows(sys.argv[2] if len(sys.argv) > 2 else ".")
		sys.exit()
	size = [int(a) for a in sys.argv[1:] if a.isdigit()] or [3840, 2160]
	if len(size) != 2:
		sys.exit(__doc__)
	os.makedirs("Constellations", exist_ok=True)
	save("Constellations/night-sky", *size)
