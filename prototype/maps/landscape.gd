extends RefCounted
## One terrain bake per match. The simulation's 280 × 160 cells each contain
## scale × scale independent detail samples. Every sample covers 3 × 3 pixels.
const M = preload("res://basin.gd")
const W := 280
const H := 160
const PAD := 50
const MARGIN := Vector2i(150, 150)
const WATER := 0
const GRASS := 1
const FOREST := 2
const ROCK := 3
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

# Three light directions on each hand-drawn crown. Lower branches cast short shadows.
const PINE := [
	".....e.....",
	".....d.....",
	"....dcb....",
	"....dcb....",
	"...edcba...",
	"....ccba...",
	"...dccbb...",
	"..edccbaa..",
	"...cccba...",
	"..dcccbba..",
	".edcccbbba.",
	"..ccbabb...",
	"..baa.aaa..",
	"....afa....",
	"...aaaaaa.."
]
const OAK := [
	"....eee....",
	"..eedddd...",
	"..edddccb..",
	".edccdcbbb.",
	"edddddcbbba",
	"dccdccbbbba",
	"bcccccbbba.",
	".bbcbbbbba.",
	"..aabaaa...",
	".....f.....",
	"...aaaaaa.."
]
const CROWNS := [
	["233d30", "294d35", "3c643b", "648943", "92ae55", "4e3a27"],
	["1a3733", "234738", "2d5c43", "487849", "77a853", "47392b"],
	["2a422f", "354f2c", "597437", "82a344", "adb954", "59472d"],
	["53482c", "74552c", "9e742d", "c0973a", "dcaf4b", "644223"],
	["36534e", "46726a", "648f86", "b2cec1", "e1e9d8", "67543a"]
]

# A rematch can reuse the active texture, without pinning an old world in VRAM.
static var _last_input: Array = []
static var _last_terrain: WeakRef


static func paint(
	tiles: PackedByteArray, sites: Array, seed_value: int, scale: int = 1, edges: Array = M.EDGES
) -> ImageTexture:
	var key := [seed_value, scale, tiles, sites, edges]
	if _last_terrain and key == _last_input:
		var cached: ImageTexture = _last_terrain.get_ref()
		if cached:
			return cached
	var stride := W * scale + PAD * 2
	var rows := H * scale + PAD * 2
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var noise := FastNoiseLite.new()
	noise.seed = int(seed_value & 0x7fffffff)
	noise.fractal_octaves = 4
	# Upsample terrain IDs once, not the finished pixel art. The 150-pixel sea
	# margin and the scale of houses, forests and roads stay constant.
	var terrain := Image.create_from_data(W, H, false, Image.FORMAT_L8, tiles)
	if scale != 1:
		terrain.resize(W * scale, H * scale, Image.INTERPOLATE_NEAREST)
	var mask := Image.create(stride, rows, false, Image.FORMAT_L8)
	mask.blit_rect(terrain, Rect2i(Vector2i.ZERO, terrain.get_size()), Vector2i(PAD, PAD))
	var ground := mask.get_data()
	if scale >= 3:
		_bevel_coast(ground, stride, scale)
	var depth := _depth(ground, stride)
	var palette: Array[PackedColorArray] = []
	var packed := PackedInt32Array()
	for hexes in PALETTES:
		for hue in hexes:
			packed.append(Color(hue).to_abgr32())
	for hexes in CROWNS:
		var colors := PackedColorArray()
		for hue in hexes:
			colors.append(Color(hue))
		palette.append(colors)
	# Sample both fields in native code, with a horizontal stretch for ripples.
	noise.frequency = .108
	var pattern := noise.get_image(stride / 2, rows / 2, false, false, false)
	pattern.resize(stride, rows, Image.INTERPOLATE_BILINEAR)
	var relief := pattern.get_data()
	pattern = noise.get_image(stride * 3 / 10, rows * 6 / 5, false, false, false)
	pattern.resize(stride, rows, Image.INTERPOLATE_BILINEAR)
	var wind := pattern.get_data()
	noise.frequency = .054
	var colors := PackedInt32Array()
	colors.resize(ground.size())
	for idx in ground.size():
		var kind := ground[idx]
		var shade: int
		if kind == WATER:
			shade = roundi(6.6 - minf(5.5, depth[idx] * .14) + (wind[idx] - 127) * .012)
		else:
			shade = roundi(3.3 + (relief[idx] - 127) * .035 + rng.randf_range(-.35, .35))
		colors[idx] = packed[kind * 8 + clampi(shade, 0, 7)]
	var surface := Image.create_from_data(stride, rows, false, Image.FORMAT_RGBA8, colors.to_byte_array())
	surface.resize(stride * 3, rows * 3, Image.INTERPOLATE_BILINEAR)
	_shore(surface, ground, depth, rng, stride, rows)
	var clear := PackedByteArray()
	clear.resize(ground.size())
	_roads(surface, sites, edges, ground, clear, rng, stride)
	_plant(surface, ground, depth, clear, noise, palette, rng, stride, rows)
	var texture := ImageTexture.create_from_image(surface)
	_last_input = key.duplicate(true)
	_last_terrain = weakref(texture)
	return texture


# Trim one detail sample at exposed corners and round off sheltered coves.
# The centre and all four side midpoints of each logical cell stay intact.
static func _bevel_coast(ground: PackedByteArray, stride: int, scale: int):
	for y in range(H + 1):
		var row := (PAD + y * scale) * stride + PAD
		for x in range(W + 1):
			var d := row + x * scale
			var a := d - stride - 1
			var b := d - stride
			var c := d - 1
			var west := ground[a] == WATER
			var east := ground[b] == WATER
			if west == east:
				if (ground[c] == WATER) == (ground[d] == WATER):
					continue
				if (ground[c] == WATER) == west:
					ground[d] = ground[a]
				else:
					ground[c] = ground[b]
			elif (ground[c] == WATER) == (ground[d] == WATER):
				if (ground[c] == WATER) == west:
					ground[b] = ground[c]
				else:
					ground[a] = ground[d]


# Two sweeps of an eight-neighbour distance field give sheltered coves and reefs.
static func _depth(ground: PackedByteArray, stride: int) -> PackedByteArray:
	var d := PackedByteArray()
	d.resize(ground.size())
	d.fill(48)
	for i in range(stride + 1, d.size() - stride - 1):
		if ground[i] != WATER:
			d[i] = 0
		else:
			d[i] = mini(
				d[i], mini(mini(d[i - 1], d[i - stride]) + 3, mini(d[i - stride - 1], d[i - stride + 1]) + 4)
			)
	for i in range(d.size() - stride - 2, stride, -1):
		if d[i]:
			d[i] = mini(
				d[i], mini(mini(d[i + 1], d[i + stride]) + 3, mini(d[i + stride + 1], d[i + stride - 1]) + 4)
			)
	return d


static func _shore(
	img: Image,
	ground: PackedByteArray,
	depth: PackedByteArray,
	r: RandomNumberGenerator,
	stride: int,
	rows: int
):
	for y in range(1, rows - 1):
		for x in range(1, stride - 1):
			var idx := y * stride + x
			var px := x * 3
			var py := y * 3
			if ground[idx] == WATER:
				if ground[idx - stride] != WATER:
					# South-facing cliffs reveal strata, then a band of reflected light.
					for col in 3:
						var h := r.randi_range(2, 4) if depth[idx + stride] > 0 else 1
						img.set_pixel(px + col, py, Color("ae9162"))
						for q in range(1, h):
							img.set_pixel(px + col, py + q, Color("79654b") if q < 2 else Color("474a41"))
						img.set_pixel(px + col, py + h, Color("a0c9ad"))
				elif depth[idx] <= 4 and r.randf() < .66:
					img.fill_rect(
						Rect2i(px, py + r.randi_range(0, 2), r.randi_range(1, 3), 1), Color("b4d6b0")
					)
				elif r.randf() < .09:
					var c := img.get_pixel(px, py).lightened(r.randf_range(.025, .13))
					img.fill_rect(Rect2i(px, py + 1, r.randi_range(1, 6), 1), c)
				continue
			if depth[idx - 1] or depth[idx + 1] or depth[idx - stride] or depth[idx + stride]:
				var rim := Color("ddc88b") if ground[idx] != SNOW else Color("d8e3d4")
				for q in 3:
					if depth[idx - stride]:
						img.set_pixel(px + q, py, Color("e8dbad"))
						img.set_pixel(px + q, py + 1, rim)
					if depth[idx + stride]:
						img.set_pixel(px + q, py + 2, Color("baa16c"))
					if depth[idx - 1]:
						img.set_pixel(px, py + q, rim)
					if depth[idx + 1]:
						img.set_pixel(px + 2, py + q, rim.darkened(.1))
			elif r.randf() < .31:
				var c := img.get_pixel(px, py)
				c = c.lightened(.12) if r.randf() < .5 else c.darkened(.13)
				img.fill_rect(Rect2i(px + r.randi_range(0, 1), py + 1, r.randi_range(1, 3), 1), c)
				if r.randf() < .24:
					img.set_pixel(px + 1, py, c)


static func _roads(
	img: Image,
	sites: Array,
	edges: Array,
	ground: PackedByteArray,
	clear: PackedByteArray,
	r: RandomNumberGenerator,
	stride: int
):
	for n in edges.size():
		var e = edges[n]
		var a: Vector2 = sites[e[0]]
		var b: Vector2 = sites[e[1]]
		var steps := maxi(1, roundi(a.distance_to(b)))
		var curved := n < BENDS.size()
		for i in steps + 1:
			var u := float(i) / steps
			var point := a.lerp(b, u)
			if curved:
				point = (point + Vector2(.5, 1) * (sin(PI * u) * BENDS[n] + sin(3. * PI * u) * 2.)).floor()
			var p := Vector2i(point.round()) + MARGIN
			var idx := p.y / 3 * stride + p.x / 3
			if ground[idx] == WATER:
				continue
			clear[idx] = 2
			img.fill_rect(Rect2i(p - Vector2i.ONE, Vector2i(3, 3)), Color("ad8e5c"))
			img.fill_rect(
				Rect2i(p - Vector2i.ONE, Vector2i(2, 2)),
				Color("d0af73") if r.randf() > .13 else Color("c9a668")
			)
	for i in sites.size():
		var site := Vector2i(sites[i]) + MARGIN
		var middle := site.y / 3 * stride + site.x / 3
		var radius := 9 if i <= 20 and i % 5 == 0 else 6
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
	var h := roundi(w * r.randf_range(1.15, 1.55))
	var img := Image.create(w * 2 + 1, h + 3, false, Image.FORMAT_RGBA8)
	var top := w + r.randi_range(-w / 3, w / 4)
	for y in h + 1:
		var f := float(y) / h
		var ridge := top + roundi(f * (w - top) + sin(f * 7.) * 1.5)
		var lo := maxi(0, roundi(lerpf(top, 0, f) + sin(f * 8.) * 1.5))
		var hi := mini(w * 2, roundi(lerpf(top, 2 * w, f) + sin(f * 5.2) * 1.4))
		for x in range(lo, hi + 1):
			var side := x - ridge
			var c := Color("4f605c") if side > 0 else Color("928973")
			if side < -y * .28:
				c = Color("bfaf87")
			if absi(side) < 2 or absf(side - y * .39) < .8:
				c = Color("79827a")
			if x < ridge and absf(side + y * .45 + sin(f * 9.)) < 1.:
				c = Color("d0bd8d")
			if x == hi or x == lo or y == h:
				c = Color("394a44")
			if (
				(snow or w > 12)
				and y < (h * (.43 if snow else .28) + sin(x * 2.3) * 1.7 + cos(x * 1.8) * 1.4)
			):
				c = Color("ece4c1") if side <= 0 else Color("b2c4ba")
			img.set_pixel(x, y, c.darkened(r.randf_range(0., .07)))
	for q in w * 2:
		img.set_pixel(r.randi_range(0, 2 * w), h + r.randi_range(-3, 2), Color("656944"))
	return img


static func _clear_slope(
	idx: int, sprite: Image, clear: PackedByteArray, depth: PackedByteArray, stride: int
) -> bool:
	var radius := sprite.get_width() / 6
	var height := sprite.get_height() / 3
	for row in height:
		var span := radius * (height - row) / height
		for x in range(-span, span + 1):
			var cell := idx - row * stride + x
			if clear[cell] or (row < 2 and depth[cell]):
				return false
	return true


static func _plant(
	img: Image,
	ground: PackedByteArray,
	depth: PackedByteArray,
	clear: PackedByteArray,
	noise: FastNoiseLite,
	palette: Array[PackedColorArray],
	r: RandomNumberGenerator,
	stride: int,
	rows: int
):
	var trees: Array[Image] = []
	var peaks: Array[Image] = []
	for i in CROWNS.size():
		for size in [7, 9, 11]:
			trees.append(_tree(PINE if i in [0, 1, 4] else OAK, palette[i], size))
	for snow in [false, true]:
		for size in [7, 9, 12, 15, 17, 20]:
			peaks.append(_peak(size, snow, r))
	for y in range(PAD, rows - PAD):
		for x in range(PAD, stride - PAD):
			var idx := y * stride + x
			var kind := ground[idx]
			if kind == WATER or kind == SAND or clear[idx]:
				continue
			var v := r.randf()
			if kind == GRASS and (v > .16 or noise.get_noise_2d(x + 45, y * 1.4) < .31):
				continue
			if kind == FOREST and v > .24:
				continue
			if kind == ROCK and v > .055:
				continue
			if kind == SNOW and v > .06:
				continue
			if (
				depth[idx + 1]
				or depth[idx - 1]
				or depth[idx + stride]
				or clear[idx - 1]
				or clear[idx + 1]
				or clear[idx + stride]
				or clear[idx - stride]
			):
				continue
			var sprite: Image
			if kind == ROCK or (kind == SNOW and v < .022):
				var family := 6 if kind == SNOW else 0
				sprite = peaks[r.randi_range(0, 5) + family]
				if not _clear_slope(idx, sprite, clear, depth, stride):
					sprite = peaks[family]
					if not _clear_slope(idx, sprite, clear, depth, stride):
						continue
			else:
				var crown := 4 if kind == SNOW else r.randi_range(0, 1)
				if kind != SNOW and r.randf() < .21:
					crown = 3 if r.randf() < .13 else 2
				sprite = trees[crown * 3 + r.randi_range(0, 2)]
			var pos := Vector2i(
				x * 3 + r.randi_range(0, 2) - sprite.get_width() / 2, y * 3 - sprite.get_height() + 2
			)
			img.blit_rect_mask(sprite, sprite, Rect2i(Vector2i.ZERO, sprite.get_size()), pos)
