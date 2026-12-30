extends RefCounted
## One opaque landscape per match. Logical 280 × 160 tiles, 3–27 pixels per cell.
const M = preload("res://basin.gd")
const Forest = preload("res://forest.gd")
const W := 280
const H := 160
const PAD := 50
const MARGIN := Vector2i(150, 150)
const WATER := 0
const GRASS := 1
const FOREST := 2
const ROCK := 3
const Ridges = preload("res://maps/ridges.gd")
const SAND := 4
const SNOW := 5
const BENDS = [
	-7.276,
	-5.272,
	-6.997,
	-1.979,
	-7.248,
	6.077,
	6.669,
	2.564,
	5.698,
	5.793,
	7.063,
	-6.316,
	-3.258,
	-7.061,
	5.58,
	1.156,
	2.365,
	7.718,
	1.715,
	.757,
	2.959,
	-6.298,
	-6.823,
	6.962
]
const PALETTES := [
	["15394f", "194457", "205264", "255e6a", "2c777a", "3a8e86", "65b09a", "95c6ac"],
	["556e41", "6e8547", "82964b", "94a454", "a5ae5d", "b1b966", "bdbd70", "c7bf79"],
	["345340", "3f603e", "48693f", "537641", "5c7f46", "6a8744", "809148", "929d52"],
	["515c4e", "5e6953", "6b714f", "7b794f", "8b8457", "988e5a", "a49a69", "b0a26c"],
	["ac834e", "b7985d", "c2a161", "cbaa6a", "d5b579", "dfc387", "e6cb91", "e9d29b"],
	["719194", "88a3a5", "9fbab0", "aec7be", "c0d6cd", "cee2d6", "dae6d7", "ebeacf"]
]

# Asymmetric fans of needles, leaf clusters and gaps between the boughs.
# The last two swatches are sunlit bark and a few glints on the new shoots.
const PINE := [
	"......e......",
	"......db.....",
	".....edb.....",
	"....dcbba....",
	".....cbba....",
	"....hedcba...",
	"...edccbbba..",
	"..dcbaccba...",
	"...b.edcba...",
	"...edcdbaba..",
	"..edccbcbbb..",
	".dcbaedcbbba.",
	"...dccbbaa.a.",
	".edccbaccbba.",
	"dccbaabbabbba",
	".ab..aga..aa.",
	"......gf.....",
	"....aaffaaa..",
]
const FIR := [
	".....h.....",
	".....d.....",
	"....ecb....",
	"....dba....",
	"...edcbb...",
	"....bcaa...",
	"...ddcba...",
	"..ecacccb..",
	".dc.bdbba..",
	"...edccaba.",
	"..dcbbccab.",
	".edabcbbba.",
	"dc.eddcb.ba",
	".a.cbbcba..",
	"...a.gfa...",
	".....gf....",
	"...aaafaaa.",
]
const OAK := [
	"....ehde.....",
	"...edddcbc...",
	"..ccdcbedddb.",
	".edbabddccbb.",
	"hedcbedcbaabb",
	"ddcbcdcbedcba",
	"bcbddbaedccba",
	".aedcbgbbcba.",
	"..cbafgbaba..",
	"....fgf.f....",
	".....gff.....",
	".....gf......",
	"...aaffaaaa..",
]
const BIRCH := [
	".....e.....",
	"....hdd....",
	"...edccc...",
	"...dcbdcb..",
	".hedcedbba.",
	".dcbbdcb...",
	"..bedcbdda.",
	".edcbgcccb.",
	"db.baebcba.",
	".a.dbgab.a.",
	"...b.gf....",
	"....fg.....",
	".....g.....",
	".....f.....",
	"...aaagaaa.",
]
const ALPINE := [
	"......h......",
	".....hee.....",
	".....edb.....",
	"....eecbb....",
	".....cbc.....",
	"....hedd.....",
	"...eedccdb...",
	"..edcbacccb..",
	"....bcebba...",
	"...edeedd....",
	"..edccbddba..",
	"...b.eeccba..",
	"..eedddbbdb..",
	".eeddcbedcba.",
	"edcbbabcbbcc.",
	".ba..afa..aa.",
	"......gf.....",
	"....aaffaaa..",
]
const CROWNS := [
	["213c31", "2b5239", "456d40", "638744", "95aa53", "523e2c", "936a40", "c4c96f"],
	["1d3834", "284d40", "35634a", "517f50", "81a65a", "493426", "805d37", "bacc79"],
	["2d432e", "3f5a31", "607b3b", "81a147", "abb95c", "57402c", "916838", "d7cf79"],
	["58452d", "74512b", "a3702f", "c38c3a", "dca64b", "5e3e28", "986539", "ebcd76"],
	["30474b", "3d6362", "5c8380", "90b7b2", "cbded1", "5f4937", "8f6951", "eef2df"],
	["354532", "4b6339", "6a8649", "89a44c", "b2c05f", "564839", "cfc5a6", "dfd889"],
]
const SPECIES := [PINE, FIR, OAK, OAK, ALPINE, BIRCH]

# A rematch can reuse the active texture, without pinning an old world in VRAM.
static var _last_input: Array = []
static var _last_terrain: WeakRef


# Only the main thread owns Texture2D and the weak cache. Pass a completed
# worker image here, or let a synchronous caller build it on demand.
static func paint(
	tiles: PackedByteArray,
	sites: Array,
	seed_value: int,
	scale: int = 1,
	edges: Array = M.EDGES,
	ready_image: Image = null
) -> ImageTexture:
	var key := [seed_value, scale, tiles, sites, edges]
	if _last_terrain and key == _last_input:
		var cached: ImageTexture = _last_terrain.get_ref()
		if cached:
			return cached
	if not ready_image:
		ready_image = bake(tiles, sites, seed_value, scale, edges)
	var texture := ImageTexture.create_from_image(ready_image)
	texture.set_meta(Forest.TAG, ready_image.get_meta(Forest.TAG, {}))
	if ready_image.has_meta(Ridges.TAG):
		texture.set_meta(Ridges.TAG, ready_image.get_meta(Ridges.TAG))
	_last_input = key.duplicate(true)
	_last_terrain = weakref(texture)
	return texture


# CPU only. Inputs stay read-only and all scratch storage belongs to this bake.
static func bake(
	tiles: PackedByteArray, sites: Array, seed_value: int, scale: int = 1, edges: Array = M.EDGES
) -> Image:
	var step := 3 * scale
	var stride := W * scale + PAD * 2
	var rows := H * scale + PAD * 2
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var noise := FastNoiseLite.new()
	noise.seed = int(seed_value & 0x7fffffff)
	noise.fractal_octaves = 3
	noise.frequency = .054
	var surface := Image.create(stride * 3, rows * 3, false, Image.FORMAT_RGB8)
	var coast := _ground(surface, tiles, step, rng, noise)
	# Water and road clearance each use one byte per nine output pixels.
	var clear := PackedByteArray()
	clear.resize(stride * rows)
	var blocks := Image.create_from_data(W, H, false, Image.FORMAT_L8, tiles)
	blocks.resize(W * scale, H * scale, Image.INTERPOLATE_NEAREST)
	var mask := Image.create(stride, rows, false, Image.FORMAT_L8)
	mask.blit_rect(blocks, Rect2i(Vector2i.ZERO, blocks.get_size()), Vector2i(PAD, PAD))
	blocks = null
	var ground := mask.get_data()
	mask = null
	_roads(surface, sites, edges, ground, clear, rng, stride, scale)
	_shore(surface, coast, step, rng)
	_plant(surface, tiles, ground, clear, noise, rng, stride, scale)
	return surface


# Organic, repeatable curves shared by the road paint and moving convoys.
static func path_point(a: Vector2, b: Vector2, n: int, t: float, scale: int) -> Vector2:
	var p := a.lerp(b, t)
	if scale == 1 and n < BENDS.size():
		return (p + Vector2(.5, 1) * (sin(PI * t) * BENDS[n] + sin(3. * PI * t) * 2.)).floor()
	var axis := (b - a).orthogonal()
	var dist := maxf(1., axis.length())
	var arc := ((n * 17 + 3) % 23 - 11) * .082
	var wobble := (.25 if n & 1 else -.25) * sin(3. * PI * t)
	return (p + axis * minf(.093, 19. / dist) * (arc * sin(PI * t) + wobble)).round()


# The small repeating material swatches are prepared once. Native blits copy
# the detail to the output at full resolution, with no giant upsample buffer.
static func _material(kind: int, step: int, noise: FastNoiseLite, r: RandomNumberGenerator) -> Image:
	var palette := PackedColorArray()
	for hue in PALETTES[kind]:
		palette.append(Color(hue))
	var width := step * (24 if kind == WATER else 16)
	var height := step * 16
	var w := width / (6 if kind == WATER else 3)
	var h := height / (2 if kind == WATER else 3)
	var relief := noise.get_seamless_image(w, h, false, false, .25, false).get_data()
	var patch := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			var n := relief[y * w + x] - 127
			var shade := (
				roundi(1.35 + n * .014)
				if kind == WATER
				else roundi(3.4 + n * .035 + r.randf_range(-.35, .35))
			)
			patch.set_pixel(x, y, palette[clampi(shade, 0, 7)])
	patch.resize(width, height, Image.INTERPOLATE_BILINEAR)
	var sea := kind == WATER
	for i in width * height / (84 if sea else 30):
		var x := r.randi_range(1, width - 7)
		var y := r.randi_range(1, height - 2)
		var c := patch.get_pixel(x, y)
		c = c.lightened(r.randf_range(.04, .13)) if sea or i % 2 else c.darkened(.13)
		patch.fill_rect(Rect2i(x, y, r.randi_range(1, 6 if sea else 3), 1), c)
		if not sea and i % 4 == 0:
			patch.set_pixel(x + 1, y - 1, c)
			if kind == GRASS and i % 17 == 0:
				patch.set_pixel(x, y - 1, Color("eed386"))
	return patch


# Marching squares are centred on cell intersections. Each of the four corners
# samples a real terrain cell, so one-cell islands and narrow straits survive.
static func _ground(
	img: Image, tiles: PackedByteArray, step: int, r: RandomNumberGenerator, noise: FastNoiseLite
) -> PackedVector3Array:
	var patches: Array[Image] = []
	for kind in PALETTES.size():
		patches.append(_material(kind, step, noise, r))
	var sea := patches[WATER]
	for y in range(0, img.get_height(), sea.get_height()):
		for x in range(0, img.get_width(), sea.get_width()):
			img.blit_rect(sea, Rect2i(Vector2i.ZERO, sea.get_size()), Vector2i(x, y))
	var coast := PackedVector3Array()
	var extent := Vector2i(step, step)
	var start := MARGIN - extent / 2
	var padded := Image.create(W + 2, H + 2, false, Image.FORMAT_L8)
	var cells := Image.create_from_data(W, H, false, Image.FORMAT_L8, tiles)
	padded.blit_rect(cells, Rect2i(0, 0, W, H), Vector2i.ONE)
	var data := padded.get_data()
	var masks := _masks(step)
	var pieces := {}
	for y in H + 1:
		for x in W + 1:
			var i := y * (W + 2) + x
			var a := data[i]
			var b := data[i + 1]
			var c := data[i + W + 2]
			var d := data[i + W + 3]
			var shape := int(a > 0) + 2 * int(b > 0) + 4 * int(c > 0) + 8 * int(d > 0)
			if shape == 0:
				continue
			var pos := start + Vector2i(x, y) * step
			var kind := maxi(maxi(a, b), maxi(c, d))
			var uv := Vector2i(x % 16, y % 16) * step
			if shape == 15:
				img.blit_rect(patches[kind], Rect2i(uv, extent), pos)
			else:
				# Preserve the original open sea under the offshore foam.
				var fragment := patches[kind].get_region(Rect2i(uv, extent))
				img.blit_rect_mask(fragment, masks[shape], Rect2i(Vector2i.ZERO, extent), pos)
				coast.append(Vector3(pos.x, pos.y, shape))
			if a == b and b == c and c == d:
				continue
			# Feather the boundary between two land materials using the same
			# corner rule. Keep minor transitions consistent across tile edges.
			var other := a if a and a != kind else b if b and b != kind else c if c and c != kind else d
			if not other or other == kind:
				continue
			var bits := int(a == other) + 2 * int(b == other) + 4 * int(c == other) + 8 * int(d == other)
			var k := 256 * other + (x % 16) + (y % 16) * 16
			if not pieces.has(k):
				pieces[k] = patches[other].get_region(Rect2i(uv, extent))
			img.blit_rect_mask(pieces[k], masks[bits], Rect2i(Vector2i.ZERO, extent), pos)
	return coast


# Interpolate between a rounded cape and a continuous diagonal. Repeated
# stair steps in the source mask should read as a single stretch of beach.
static func _turn(q: Vector2) -> float:
	return lerpf(q.length(), absf(q.x) + absf(q.y), .59)


# Signed distance, positive towards dry land.
static func _distance(code: int, p: Vector2, side: float) -> float:
	var half := side * .5
	match code:
		1:
			return half - _turn(p)
		2:
			return half - _turn(p - Vector2(side, 0))
		3:
			return half - p.y
		4:
			return half - _turn(p - Vector2(0, side))
		5:
			return half - p.x
		6:
			return half - minf(p.distance_to(Vector2(side, 0)), p.distance_to(Vector2(0, side)))
		7:
			return _turn(p - Vector2(side, side)) - half
		8:
			return half - _turn(p - Vector2(side, side))
		9:
			return half - minf(p.length(), p.distance_to(Vector2(side, side)))
		10:
			return p.x - half
		11:
			return _turn(p - Vector2(0, side)) - half
		12:
			return p.y - half
		13:
			return _turn(p - Vector2(side, 0)) - half
		14:
			return _turn(p) - half
	return half


static func _masks(side: int) -> Array[Image]:
	var masks: Array[Image] = [null]
	for code in range(1, 15):
		var mask := Image.create(side, side, false, Image.FORMAT_RGBA8)
		for y in side:
			for x in side:
				var rough := minf(1.1, side * .05) * (sin(x * .7 + y) + .47 * sin(y * 1.9 - x * 1.7))
				if _distance(code, Vector2(x + .5, y + .5), side) >= rough:
					mask.set_pixel(x, y, Color.WHITE)
		masks.append(mask)
	return masks


# Cliffs and foam are stamped after roads, so a path always stops at the surf.
static func _shore(img: Image, coast: PackedVector3Array, side: int, r: RandomNumberGenerator):
	var stamps := {}
	var box := Rect2i(0, 0, side, side)
	var deep := Color("1b485b")
	var reef := Color("338783")
	var foam := Color("9ecdb2")
	for mark in coast:
		var key := int(mark.z) * 6 + r.randi_range(0, 5)
		if not stamps.has(key):
			var color := Image.create(side, side, false, Image.FORMAT_RGB8)
			var mask := Image.create(side, side, false, Image.FORMAT_RGBA8)
			for y in side:
				for x in side:
					var p := Vector2(x + .5, y + .5)
					var distance := _distance(int(mark.z), p, side)
					var cliff := _distance(int(mark.z), p - Vector2.DOWN, side) - distance
					var shift := minf(side * .055, 1.35)
					distance += shift * (.51 * sin(x * .61 + y * .45 + key) + r.randf_range(-.37, .37))
					if distance > minf(1.6, side * .12):
						continue
					var water := -distance
					var tone: Color
					if distance >= 0.:
						tone = Color("e4cf91") if cliff < .3 else Color("b69865")
					elif cliff > .3 and water < minf(side * .15, 3.4) + r.randf_range(-.6, .6):
						tone = Color("90794f") if water < 1.6 else Color("564e42")
					else:
						var edge := water / (side * .51)
						if edge > r.randf_range(.73, 1.1):
							continue
						var glow := clampf(1. - edge, 0., 1.)
						tone = deep.lerp(reef, glow).lerp(foam, glow ** 5)
						if water < (4. if cliff > .3 else 1.3) and r.randf() < .43:
							tone = Color("cae5c7")
						elif r.randf() < .24:
							tone = tone.lightened(.07)
					color.set_pixel(x, y, tone)
					mask.set_pixel(x, y, Color.WHITE)
			stamps[key] = [color, mask]
		var stamp: Array = stamps[key]
		img.blit_rect_mask(stamp[0], stamp[1], box, Vector2i(int(mark.x), int(mark.y)))


static func _roads(
	img: Image,
	sites: Array,
	edges: Array,
	ground: PackedByteArray,
	clear: PackedByteArray,
	r: RandomNumberGenerator,
	stride: int,
	scale: int
):
	for n in edges.size():
		var e = edges[n]
		var a: Vector2 = sites[e[0]]
		var b: Vector2 = sites[e[1]]
		var steps := maxi(1, ceili(a.distance_to(b) / 1.7))
		var narrow := n >= BENDS.size()
		for i in steps + 1:
			var p := Vector2i(path_point(a, b, n, float(i) / steps, scale)) + MARGIN
			var idx := p.y / 3 * stride + p.x / 3
			if ground[idx] == WATER:
				continue
			# The subcell coastline can cut a few pixels into a land tile.
			# Do not paint a dirt trail across that open water.
			var base := img.get_pixelv(p)
			if base.b > base.r + .13:
				continue
			clear[idx] = 2
			if narrow:
				var tone := base.lerp(Color("c4a46b"), r.randf_range(.56, .83))
				img.fill_rect(Rect2i(p - Vector2i.ONE, Vector2i(2, 2)), tone)
			else:
				img.fill_rect(Rect2i(p - Vector2i.ONE, Vector2i(3, 3)), Color("ad8e5c"))
				img.fill_rect(
					Rect2i(p - Vector2i.ONE, Vector2i(2, 2)),
					Color("d0af73") if r.randf() > .13 else Color("c9a668")
				)
	for i in sites.size():
		var site := Vector2i(sites[i]) + MARGIN
		var middle := site.y / 3 * stride + site.x / 3
		var radius := 9 if i == 20 or (scale == 1 and i % 5 == 0) else 7
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if x * x + y * y <= radius * radius:
					var cell := middle + y * stride + x
					clear[cell] = maxi(1, clear[cell])
		if i == 20:
			continue
		for sign_x in [-1, 1]:
			var corner := site + Vector2i(sign_x * r.randi_range(20, 33) - 6, r.randi_range(1, 14))
			var farmland := true
			for dy in [-3, 0, 4, 8]:
				for dx in range(0, 20, 3):
					var id: int = (corner.y + dy) / 3 * stride + (corner.x + dx) / 3
					if ground[id] not in [GRASS, FOREST] or clear[id] == 2:
						farmland = false
			if not farmland:
				continue
			for col in 13:
				var p := corner + Vector2i(col, -col / 4)
				for row in 6:
					img.set_pixelv(p + Vector2i(row, row), Color("b78642") if col % 2 else Color("dfa951"))
					clear[(p.y + row) / 3 * stride + (p.x + row) / 3] = 2
				if col % 2 == 0:
					img.set_pixelv(p, Color("efc670"))


static func _tree(rows: Array, colors: PackedColorArray, scale: int) -> Image:
	var img := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in img.get_width():
			var k: int = rows[y].unicode_at(x) - 97
			if k >= 0:
				img.set_pixel(x, y, colors[k])
	img.resize(scale, roundi(float(scale) * img.get_height() / img.get_width()), Image.INTERPOLATE_NEAREST)
	return img


static func _peak(w: int, snow: bool, r: RandomNumberGenerator) -> Image:
	return Ridges.carve(w, snow, r, Forest.Rows.GUARD)


# Blit each opaque RGB sprite with its own small alpha mask. No alpha channel
# or temporary RGBA copy is needed for the full-size terrain.
static func _cutout(src: Image) -> Array:
	var rgb := src.duplicate() as Image
	rgb.convert(Image.FORMAT_RGB8)
	return [rgb, src, Rect2i(Vector2i.ZERO, src.get_size())]


static func _plant(
	img: Image,
	tiles: PackedByteArray,
	ground: PackedByteArray,
	clear: PackedByteArray,
	noise: FastNoiseLite,
	r: RandomNumberGenerator,
	stride: int,
	scale: int
):
	var trees := []
	var forest := Forest.Rows.new(img.get_width())
	var peaks := Ridges.new(noise.seed, _peak)
	for i in CROWNS.size():
		var palette := PackedColorArray()
		for hex in CROWNS[i]:
			palette.append(Color(hex))
		for size in [8, 10, 13]:
			var image := _tree(SPECIES[i], palette, size)
			var stamp := _cutout(image)
			stamp.append(Forest.Rows.depth_stamp(image, i))
			trees.append(stamp)
	# Visit candidate trees directly, instead of scanning millions of empty
	# locations. Back-to-front rows give neighbouring tree crowns some overlap.
	var rates := [0., .13, .195, .038, 0., .045]
	for row in H:
		forest.advance((PAD + row * scale) * 3)
		for col in W:
			var kind := tiles[row * W + col]
			if kind == WATER or kind == SAND:
				continue
			var x := PAD + col * scale
			var y := PAD + row * scale
			if kind == GRASS and noise.get_noise_2d(x * .57, y * .7) < .32:
				continue
			var density: float = rates[kind]
			if kind == FOREST:
				# Break the continuous canopy into copses with room for clearings.
				var thicket := noise.get_noise_2d(x * .9 + 956., y * .8 + 258.)
				density *= .25 + .7 * smoothstep(-.34, .20, thicket)
			var count := floori(density * scale * scale + r.randf())
			for k in count:
				var i := x + r.randi_range(0, scale - 1)
				var j := y + (k * scale + r.randi_range(0, scale - 1)) / count
				var idx := j * stride + i
				if clear[idx] or not ground[idx - 1] or not ground[idx + 1] or not ground[idx + stride]:
					continue
				if clear[idx - 1] or clear[idx + 1] or clear[idx + stride] or clear[idx - stride]:
					continue
				var stamp: Array
				if kind == ROCK or (kind == SNOW and r.randf() < .33):
					peaks.plant(img, ground, clear, stride, i, j, scale, kind == SNOW, forest)
					continue
				else:
					var crown := 4 if kind == SNOW else r.randi_range(0, 1)
					if kind != SNOW and r.randf() < .21:
						crown = 3 if r.randf() < .13 else 5 if (i + 3 * j) % 4 == 0 else 2
					stamp = trees[crown * 3 + r.randi_range(0, 2)]
				var size: Vector2i = stamp[2].size
				var pos := Vector2i(i * 3 + r.randi_range(0, 2) - size.x / 2, j * 3 - size.y + 2)
				img.blit_rect_mask(stamp[0], stamp[1], stamp[2], pos)
				forest.strip.blit_rect_mask(stamp[3], stamp[1], stamp[2], pos - Vector2i(0, forest.top))
	forest.finish(img)
	if peaks.mask.get_size().x:
		img.set_meta(Ridges.TAG, peaks.mask)
