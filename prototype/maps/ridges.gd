extends RefCounted
## Native pixel relief for Landscape's one-shot, CPU-only terrain bake.
## Each bake owns its RNG, stamps and occupancy. No mutable global resources.
const RADII := [7, 9, 11, 13, 15, 17, 19, 21, 24, 26, 28, 31, 33, 35, 37, 40]
const PAD := 3
const BIN := 18
const FOREST := 2
const ROCK := 3
const SNOW := 5
const TAG := &"ridge_cells"
# Eight skylines in a 64 x 36 reference frame. Each pair contains the
# horizontal positions and the corresponding heights along one crest.
# The short shelves alternate with long shoulders and broken cirque walls.
const PROFILES := [
	[
		[0, 5, 9, 13, 15, 21, 24, 26, 31, 36, 40, 43, 48, 51, 54, 60, 64],
		[0, 8, 10, 11, 22, 25, 34, 35, 32, 36, 35, 24, 22, 21, 10, 5, 0],
	],
	[
		[0, 8, 12, 16, 20, 23, 27, 33, 39, 42, 44, 49, 50, 55, 61, 64],
		[0, 9, 11, 29, 32, 24, 22, 27, 36, 35, 24, 18, 12, 14, 4, 0],
	],
	[
		[0, 4, 8, 13, 21, 26, 28, 31, 36, 41, 44, 50, 52, 54, 61, 64],
		[0, 4, 14, 17, 32, 36, 35, 20, 16, 21, 28, 31, 24, 13, 5, 0],
	],
	[
		[0, 4, 8, 10, 15, 23, 29, 35, 38, 46, 49, 50, 54, 57, 62, 64],
		[0, 7, 8, 15, 19, 18, 28, 29, 32, 36, 35, 24, 22, 11, 6, 0],
	],
	[
		[0, 5, 8, 11, 15, 18, 24, 26, 33, 37, 42, 44, 48, 51, 56, 61, 64],
		[0, 5, 20, 25, 24, 30, 31, 27, 25, 29, 32, 36, 36, 19, 15, 3, 0],
	],
	[
		[0, 7, 14, 16, 22, 25, 27, 30, 35, 39, 41, 46, 51, 54, 59, 64],
		[0, 12, 19, 28, 34, 36, 33, 25, 26, 20, 21, 12, 15, 13, 6, 0],
	],
	[
		[0, 6, 10, 15, 18, 21, 26, 29, 32, 35, 43, 46, 49, 54, 57, 61, 64],
		[0, 7, 9, 18, 18, 25, 31, 29, 22, 25, 36, 35, 23, 18, 9, 7, 0],
	],
	[
		[0, 7, 14, 20, 26, 30, 31, 34, 36, 38, 45, 50, 56, 59, 64],
		[0, 8, 9, 22, 23, 27, 32, 36, 36, 24, 22, 14, 12, 6, 0],
	],
]
const STONE := [
	Color("293d40"),
	Color("364c51"),
	Color("475d5d"),
	Color("5c6e71"),
	Color("777f79"),
	Color("8f8b7c"),
	Color("a99982"),
	Color("c2aa89"),
	Color("d3bd92"),
	Color("e9d29c")
]
const FROST := [
	Color("516e79"),
	Color("60818f"),
	Color("76969e"),
	Color("8fafb6"),
	Color("a0bdbf"),
	Color("b3cbc8"),
	Color("c6d9d3"),
	Color("dbe5d8"),
	Color("edeedb"),
	Color("faf2d9")
]
const MOSS := [
	Color("2a4036"),
	Color("384d35"),
	Color("49603a"),
	Color("657437"),
	Color("84934a"),
	Color("a7ae57")
]
const SHADE := Color("142934")
var _shapes := {}
var _placed := {}
var _tree_line := {}
var _spans := {}
var mask := BitMap.new()
var _seed: int
var _factory: Callable
var _rng := RandomNumberGenerator.new()


func _init(map_seed: int, factory: Callable) -> void:
	_seed = map_seed
	_factory = factory
	_rng.seed = map_seed ^ 0x653b


# Drop the skyline into a height profile. Reverse the rock, never the lighting.
static func _crest(profile: Array, w: int, height: int, backwards: bool) -> PackedFloat32Array:
	var sky := PackedFloat32Array()
	var knots: Array = profile[0]
	var heights: Array = profile[1]
	var i := 1
	for x in 2 * w + 1:
		var u := float(x) * 32. / w
		while u > knots[i]:
			i += 1
		var t := inverse_lerp(float(knots[i - 1]), float(knots[i]), u)
		sky.append(lerpf(heights[i - 1], heights[i], t) * height / 36.)
	if backwards:
		sky.reverse()
	return sky


static func _shadow(img: Image, w: int, base: int, foot: int) -> void:
	var center := Vector2(PAD + w * 1.24, base + foot * .11)
	var axes := Vector2(w * 1.22, foot * 1.31)
	for y in range(maxi(0, base - foot * 2), img.get_height()):
		var dy := (y - center.y) / axes.y
		for x in img.get_width():
			var dx := (x - center.x) / axes.x - dy * .11
			var shade := 1. - dy * dy - dx * dx
			if shade > 0.:
				img.set_pixel(x, y, Color(SHADE, .38 * smoothstep(0., .85, shade)))


static func carve(w: int, snow: bool, rng: RandomNumberGenerator, guard: int) -> Image:
	var rise := .79 if w < 24 else .98
	var foot := roundi(w * .22) + 2
	# The summit must stay within the portion of the wind mask still editable.
	var height := clampi(roundi(w * rise * rng.randf_range(.86, 1.18)), 5, guard - 2 * foot)
	var base := height + PAD
	var img := Image.create(ceili(2.5 * w) + PAD * 2, base + 2 * foot, false, Image.FORMAT_RGBA8)
	_shadow(img, w, base, foot)
	# Use a different skyline for each size in a cluster.
	var profile: Array = PROFILES[posmod(RADII.find(w) + int(rng.seed & 7), PROFILES.size())]
	var sky := _crest(profile, w, height, rng.randi() & 1 == 1)
	var n := FastNoiseLite.new()
	n.seed = rng.randi()
	n.frequency = .18
	n.fractal_octaves = 2
	var drift := rng.randf_range(.18, .36) * (-1. if rng.randi() & 1 else 1.)
	var summit := 0
	for x in sky.size():
		if sky[x] > sky[summit]:
			summit = x
	var snowline := rng.randf_range(.36, .50) if snow else rng.randf_range(.65, .74)
	var frost := snow or w >= 26
	var bowl := summit - signf(drift) * w * .11
	var spread := maxi(2, w / 7)
	var width := w * 2
	for x in range(1, width):
		var a := PAD + x
		var chip := n.get_noise_2d(x, 0.)
		var top := base - roundi(sky[x] + chip * 2.)
		var toe := (
			base + roundi(foot * (.6 - absf(float(x - w) / w) + n.get_noise_2d(x * .7, 87.) * .75))
		)
		var bank := n.get_noise_2d(x * .46, 54.)
		for y in range(top, toe + 1):
			var t := float(y - top) / maxf(1., toe - top)
			var altitude := float(base - y) / height
			# Fan cuts down from the arête. The dark face holds cooler layers,
			# the sunny side catches a narrow rim of warm, exposed rock.
			var depth := y - top
			var rough := n.get_noise_2d(x * .72, y * .59)
			var gain := depth * (.63 + .37 * t)
			var seam := x + (drift + .36 * (summit - x) / w) * gain + rough * 1.38
			var u := clampi(roundi(seam), 1, width - 1)
			var tilt := (sky[u + 1] - sky[u - 1]) * .5
			var face := (sky[mini(width, u + spread)] - sky[maxi(0, u - spread)]) / (spread * 2.)
			var crag := n.get_noise_2d(seam * 1.41, y * .28 + 47.)
			var grain := n.get_noise_2d(seam, y * .26)
			var sun := .49 + .141 * clampf(face, -1.6, 1.6) + .073 * clampf(tilt, -1.8, 1.8)
			sun += rough * .10 + crag * .12 + grain * .19
			if absf(crag) < .09:
				sun += .04
			if crag < -.34 and y > top + 3:
				sun -= .07
			var ledge := posmod(y + floori(x * .23 + bank * 2. + rough), 7)
			if ledge == 0:
				sun += .055
			if ledge == 1:
				sun -= .078
			var idx := clampi(roundi((sun - .13 * t * t) * 9.), 0, 9)
			var c: Color = STONE[idx]
			var hollow := (sky[mini(width, u + 3)] + sky[maxi(0, u - 3)]) * .5 - sky[u]
			var cover := (
				altitude + .029 * maxf(hollow, 0.) + crag * .21 + rough * .098 + grain * .115
			)
			# Snow persists in a winding gully below the main snowline.
			if frost:
				var bank_width := maxf(1., w * .105)
				var tongue := 1. - absf(seam + grain * 1.8 - bowl) / bank_width
				cover += maxf(0., tongue) * .23
			if frost and (cover > snowline or altitude > .914):
				c = FROST[clampi(idx + 2 - int(cover < snowline + .06), 0, 9)]
			elif t > .53 + grain * .21 and not snow:
				c = c.lerp(MOSS[clampi(idx / 2, 0, 5)], smoothstep(.55, 1., t + bank * .26) * .9)
			if y == top:
				c = c.lightened(.08) if face >= 0 else c.darkened(.19)
			if y == toe:
				c = c.darkened(.17)
				c.a = .65
			img.set_pixel(a, y, c)
	_benches(img, w, base, foot, rng)
	_scree(img, w, base, foot, snow, rng)
	return img


# Interrupt long faces with outward steps in the strata.
static func _benches(img: Image, w: int, base: int, foot: int, r: RandomNumberGenerator) -> void:
	for i in w / 2:
		var x := r.randi_range(3, w * 2 - 1)
		var y := r.randi_range(base / 2, base - 1)
		var c := img.get_pixel(x, y)
		if c.a < .85 or c.b > .65:
			continue
		var length := r.randi_range(3, mini(8, w))
		var slope := -1 if r.randf() < .65 else 1
		var height := r.randi_range(1, 3)
		for j in length:
			var k := x + j
			var h := y + slope * (j / 3)
			if k >= w * 2 + PAD or h < 1:
				break
			var rock := img.get_pixel(k, h)
			if rock.a < .8 or rock.b > .65:
				continue
			var lip := rock.lightened(.15 if c.r > .41 else .08)
			if h > base - foot and r.randf() < .34:
				lip = lip.lerp(MOSS[3], .45)
			img.set_pixel(k, h, lip)
			for down in range(1, height + 1):
				if img.get_pixel(k, h + down).a < .85:
					break
				var side := rock.darkened(.25 if down == 1 else .11)
				if j == length - 1:
					side = side.darkened(.12)
				img.set_pixel(k, h + down, side)


# Talus collects in little fans below the gullies. A few wind-clipped bushes
# and patches of turf break up the toe where the rock turns into grass.
static func _scree(
	img: Image, w: int, base: int, foot: int, snow: bool, r: RandomNumberGenerator
) -> void:
	for i in maxi(1, w / 6):
		var cx := r.randi_range(5, w * 2)
		var cy := base + r.randi_range(-foot / 3, foot / 2)
		var green := not snow and r.randf() < .44
		for stone in r.randi_range(2, 5):
			var x := cx + r.randi_range(-4, 5)
			var y := cy + r.randi_range(-2, 3)
			var size := r.randi_range(1, 4)
			var tone := r.randi_range(0, 2)
			var dark: Color = MOSS[0] if green else STONE[1]
			var front: Color = MOSS[1 + tone] if green else STONE[2 + tone]
			var cap: Color = (
				MOSS[3 + tone] if green else FROST[6 + tone] if snow else STONE[5 + tone]
			)
			img.fill_rect(Rect2i(x + 1, y + 1, size, 1), Color(SHADE, .42))
			img.fill_rect(Rect2i(x, y, size, 1), dark)
			if size >= 3:
				img.fill_rect(Rect2i(x, y - 1, size, 1), front)
				img.fill_rect(Rect2i(x + 1, y - 2, size - 2, 1), cap)
				img.set_pixel(x, y - 1, cap)
			else:
				img.set_pixel(x, y - 1, front if size == 1 else cap)


# Pockets of dwarf fir, deliberately smaller than the forest canopy.
static func _copse(img: Image, x: int, y: int, r: RandomNumberGenerator) -> void:
	var shade := Color("1f3932")
	var leaf := Color("39613e")
	var rim := Color("769549")
	for i in r.randi_range(2, 4):
		var u := x + r.randi_range(-3, 5)
		var h := r.randi_range(5, 9)
		var v := y + i / 2
		img.fill_rect(Rect2i(u - 1, v, 5, 1), Color(SHADE, .52))
		img.fill_rect(Rect2i(u, v - h, 1, h), shade)
		img.set_pixel(u, v - h, rim)
		for line in range(2, h, 2):
			var radius := 2 if line >= 5 else 1
			img.fill_rect(Rect2i(u - radius, v + line - h, 2 * radius + 1, 2), shade)
			img.fill_rect(Rect2i(u - radius, v + line - h, radius + 1, 1), leaf)
			img.set_pixel(u - radius, v + line - h, rim if line < h - 2 else leaf)
			img.set_pixel(u, v + line - h - 1, leaf)
			if radius > 1:
				img.set_pixel(u - 1, v + line - h - 1, leaf)
				img.set_pixel(u - 1, v + line - h + 1, leaf)


# Only the forest fringe carries tight groups of small, wind-clipped firs.
# Keep the exposed rock version intact for high plateaus and barren slopes.
func _fringe(sprite: Image, slot: int) -> Image:
	if not _tree_line.has(slot):
		var w: int = RADII[slot]
		var foot := roundi(w * .22) + 2
		var base := sprite.get_height() - foot * 2
		var local := RandomNumberGenerator.new()
		local.seed = _seed ^ (slot * 8951)
		var patch := sprite.duplicate() as Image
		for i in range(1 + int(w > 31)):
			var x := local.randi_range(6, w * 2)
			_copse(patch, x, base + local.randi_range(0, foot / 2), local)
		_tree_line[slot] = patch
	return _tree_line[slot]


func _get_peak(slot: int, snow: bool) -> Image:
	var key := slot + (RADII.size() if snow else 0)
	if not _shapes.has(key):
		var local := RandomNumberGenerator.new()
		# Keep the same profile rotation in the low bits for every size.
		local.seed = _seed ^ ((key + 1) * 153856)
		_shapes[key] = _factory.call(RADII[slot], snow, local)
	return _shapes[key]


# Keep repeated silhouettes apart and reserve enough space for each backbone.
# Adjacent shoulders may overlap. Only the nearby bins can contain an obstacle.
func _space(i: int, j: int) -> Vector2i:
	var room := 100
	var used := 0
	for y in range(j / BIN - 1, j / BIN + 2):
		for x in range(i / BIN - 1, i / BIN + 2):
			var zone := Vector2i(x, y)
			if not _placed.has(zone):
				continue
			for p in _placed[zone]:
				var dx: int = (i - p.x) * 3
				var dy: int = (j - p.y) * 4
				var d := sqrt(float(dx * dx + dy * dy))
				room = mini(room, floori(d / .54) - RADII[p.z])
				used |= 1 << p.z
	return Vector2i(room, used)


# Record the occupied interval in each three-pixel row, including soft shadow.
# A road through a transparent corner should not erase the whole peak. All
# positions for one sprite differ by multiples of three in both directions.
func _outline(sprite: Image, corner: Vector2i) -> Array[Vector2i]:
	if not _spans.has(sprite):
		var rows: Array[Vector2i] = []
		var offset := corner % 3
		var size := sprite.get_size()
		for y in range(-offset.y, size.y, 3):
			var top := maxi(0, y)
			var part := Rect2i(0, top, size.x, mini(y + 3, size.y) - top)
			var used := sprite.get_region(part).get_used_rect()
			if used.has_area():
				rows.append(
					Vector2i((offset.x + used.position.x) / 3, (offset.x + used.end.x + 2) / 3)
				)
			else:
				rows.append(Vector2i.ZERO)
		_spans[sprite] = rows
	return _spans[sprite]


static func _fits(
	ground: PackedByteArray,
	clear: PackedByteArray,
	stride: int,
	corner: Vector2i,
	rows: Array[Vector2i]
) -> bool:
	var start := (corner.y / 3) * stride + corner.x / 3
	for row in rows:
		for k in range(start + row.x, start + row.y):
			if not ground[k] or clear[k]:
				return false
		start += stride
	return true


func plant(
	img: Image,
	ground: PackedByteArray,
	clear: PackedByteArray,
	stride: int,
	i: int,
	j: int,
	scale: int,
	snow: bool,
	forest = null
) -> void:
	var idx := j * stride + i
	if not ground[idx] or clear[idx]:
		return
	var core := 0
	var woods := false
	for d in [-scale, scale, -stride * scale, stride * scale]:
		if ground[idx + d] == ROCK or ground[idx + d] == SNOW:
			core += 1
		elif ground[idx + d] == FOREST:
			woods = true
	var limit := mini(RADII.size() - 1, 9 + core * 2)
	var choice := _rng.randi_range(maxi(0, limit - 8), limit)
	var space := _space(i, j)
	if space.x < RADII[choice]:
		return
	# Try lower outcrops near roads and shores. Prefer an unused profile
	# among similar heights, including when the broadest one did not fit.
	for trial in range(choice, -1, -3):
		var slot: int = trial
		for jump in [0, -1, 1, -2]:
			var alt: int = slot + jump
			if alt >= 0 and alt <= limit and RADII[alt] <= space.x and not (space.y & (1 << alt)):
				slot = alt
				break
		var sprite := _get_peak(slot, snow)
		if woods and not snow and RADII[slot] >= 15:
			sprite = _fringe(sprite, slot)
		var size := sprite.get_size()
		var corner := Vector2i(i * 3 + 1 - RADII[slot] - PAD, j * 3 - size.y + PAD)
		var rows := _outline(sprite, corner)
		if not _fits(ground, clear, stride, corner, rows):
			if scale > 3:
				continue
			# On small maps, settle a little lower if a road clips the crest.
			corner.y += maxi(1, size.y / 12) * 3
			if not _fits(ground, clear, stride, corner, rows):
				continue
		var zone := Vector2i(i / BIN, j / BIN)
		if not _placed.has(zone):
			_placed[zone] = []
		_placed[zone].append(Vector3i(i, j, slot))
		# A painted ridge can overhang a non-rock tile. Reuse the exact
		# clearance spans, one bit per 3x3 block, for subsequent town plans.
		if not mask.get_size().x:
			mask.create(img.get_size() / 3)
		var top := corner / 3
		for span in rows:
			if span.y > span.x:
				mask.set_bit_rect(Rect2i(top.x + span.x, top.y, span.y - span.x, 1), true)
			top.y += 1
		# Blend a small patch so the soft shadow follows the colour of the
		# terrain. The full map remains RGB8, including on the 540-town map.
		var chunk := img.get_region(Rect2i(corner, size))
		chunk.convert(Image.FORMAT_RGBA8)
		var box := Rect2i(Vector2i.ZERO, size)
		chunk.blend_rect(sprite, box, Vector2i.ZERO)
		chunk.convert(Image.FORMAT_RGB8)
		img.blit_rect(chunk, box, corner)
		if forest != null:
			forest.clear_peak(sprite, box, corner)
		return
