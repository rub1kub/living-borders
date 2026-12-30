extends RefCounted
## The editor and generator share a terrain grid. All randomness is local to the map seed.
const W := 280
const H := 160
const SIZE := W * H
const Landforms = preload("res://maps/landforms.gd")
enum { WATER, MEADOW, WOODS, ROCK, SAND, SNOW }


static func make(kind: String, seed_value: int, land_percent: int = 55) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var land := PackedByteArray()
	land.resize(SIZE)
	if kind in Landforms.TYPES:
		# Reusing a displayed seed on another template should not repeat
		# its outer coastline, rivers, or resource clusters.
		var terrain_seed := seed_value ^ kind.hash()
		rng.seed = terrain_seed
		Landforms.shape(kind, rng, land, _field(rng.randi(), .014, 3),
			_field(rng.randi(), .015, 3), _field(rng.randi(), .052, 3))
		var terrain := biomes(land, terrain_seed)
		if kind == "passes":
			for i in SIZE:
				if land[i] == ROCK and terrain[i] != SNOW:
					terrain[i] = ROCK
		return terrain
	match kind:
		"anthill", "islands":
			_chambers(land, rng, kind == "anthill")
		"wall":
			_strait(land, rng)
		_:
			_continents(land, rng, clampi(land_percent, 30, 80))
	var result := biomes(land, seed_value)
	if kind == "wall":
		# Both banks have identical resources as well as matching coastlines.
		for y in H:
			for x in W / 2:
				result[y * W + W - x - 1] = result[y * W + x]
	return result


static func _field(value: int, frequency: float, octaves: int) -> PackedByteArray:
	var noise := FastNoiseLite.new()
	noise.seed = value & 0x7fffffff
	# The shortest useful band spans several cells. Interpolate between
	# half-size samples to keep the generator responsive in the editor.
	noise.frequency = frequency * 2.0
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.fractal_octaves = octaves
	noise.fractal_gain = 0.48
	var field := noise.get_image(W / 2, H / 2)
	field.resize(W, H, Image.INTERPOLATE_BILINEAR)
	return field.get_data()


static func _continents(land: PackedByteArray, rng: RandomNumberGenerator, percent: int):
	var relief := _field(rng.randi(), 0.011, 4)
	var height := PackedFloat32Array()
	height.resize(SIZE)
	# Wind two drowned valleys in from opposite shores. The raised banks
	# around them give the player a choice of narrow and broad crossings.
	var north := rng.randf_range(76.0, 204.0)
	var phase := rng.randf_range(0.0, TAU)
	for y in H:
		var edge := mini(y, H - y - 1)
		var river := north + 14.0 * sin(phase + y * 0.06) + 4.0 * sin(y * 0.21)
		var branch := W - river + 12.0 * sin(phase + y * 0.15)
		for x in W:
			var i := y * W + x
			var coast := mini(edge, mini(x, W - x - 1))
			var edge_fade := maxi(0, 14 - coast)
			var h := relief[i] - 1.5 * edge_fade * edge_fade
			if y < 95 and absf(x - river) < 12.0:
				h -= maxf(0, 12.0 - y * 0.11 - absf(x - river)) * 16.0
			if y > 64 and absf(x - branch) < 12.0:
				h -= maxf(0, 12.0 - (H - y) * 0.11 - absf(x - branch)) * 16.0
			height[i] = h if coast > 1 else -1000.0
	# Select sea level by area so a given slider position has the same
	# meaning for every seed. Higher settings flood fewer lowlands.
	var sorted := height.duplicate()
	sorted.sort()
	var water := SIZE * (100 - percent) / 100
	var level := sorted[water]
	var ties := sorted.bsearch(level, false) - water
	for i in SIZE:
		if height[i] > level:
			land[i] = MEADOW
		elif ties > 0 and height[i] == level:
			land[i] = MEADOW
			ties -= 1


static func _strait(land: PackedByteArray, rng: RandomNumberGenerator):
	var noise := _field(rng.randi(), 0.022, 2)
	var bend := rng.randf_range(0.0, TAU)
	for y in range(6, H - 6):
		var corner := maxi(0, 30 - mini(y, H - y - 1))
		var left := 5 + int(noise[y * W + 15] / 17.0) + int(corner * corner * 0.095)
		var width := 7 + int(noise[y * W + 125] / 13.0) + roundi(3.0 * sin(y * 0.15 + bend))
		var crossing := mini(absi(y - 80), mini(absi(y - 37), absi(y - 122)))
		var channel := clampi((crossing - 4) * 3, 0, width)
		for x in range(left, W / 2 - channel - corner):
			land[y * W + x] = MEADOW


static func _chambers(land: PackedByteArray, rng: RandomNumberGenerator, tunnels: bool):
	var noise := _field(rng.randi(), 0.032, 3)
	var columns := 6 if tunnels else 4
	var rows := 4 if tunnels else 3
	var sx := W / float(columns)
	var sy := H / float(rows)
	var prev := PackedVector2Array()
	for y in rows:
		var row := PackedVector2Array()
		for x in columns:
			var p := Vector2((x + 0.5) * sx + rng.randf_range(-4, 4), (y + 0.5) * sy + rng.randf_range(-3, 3))
			row.append(p)
			var radius := Vector2(sx * rng.randf_range(0.32, 0.39), sy * rng.randf_range(0.31, 0.40))
			if not tunnels:
				radius *= rng.randf_range(0.73, 1.05)
			_oval(land, p, radius, noise, int(sx * 0.42))
			if not tunnels:
				continue
			if x > 0:
				_passage(land, row[x - 1], p, rng)
			if y > 0 and ((x + y) % 2 == 0 or rng.randf() < 0.25):
				_passage(land, prev[x], p, rng)
		prev = row


static func _oval(land: PackedByteArray, p: Vector2, radius: Vector2, noise: PackedByteArray, limit: int):
	# Bend each bank independently, but keep a common spine in every
	# scanline. Even the thinnest headland stays connected to the chamber.
	var cx := floori(p.x)
	for y in range(maxi(3, ceili(p.y - radius.y)), mini(H - 3, ceili(p.y + radius.y))):
		var dy := (y - p.y) / radius.y
		var dx := int(radius.x * sqrt(maxf(0.0, 1.0 - dy * dy)))
		var sample := y * W + cx
		var left := floori(dx * (0.49 + noise[sample - dx] / 258.0))
		var right := floori(dx * (0.49 + noise[sample + dx] / 258.0))
		for x in range(maxi(3, cx - mini(left, limit)), mini(W - 3, cx + mini(right, limit) + 1)):
			land[y * W + x] = MEADOW


static func _passage(land: PackedByteArray, a: Vector2, b: Vector2, rng: RandomNumberGenerator):
	var elbow := (a + b) * 0.5 + a.direction_to(b).orthogonal() * rng.randf_range(-13, 13)
	var r := rng.randi_range(3, 5)
	for j in 33:
		var pos := Vector2i(a.bezier_interpolate(elbow, elbow, b, j / 32.0).round())
		for y in range(-r, r + 1):
			var dx := floori(sqrt(r * r - y * y))
			for x in range(-dx, dx + 1):
				land[(pos.y + y) * W + pos.x + x] = MEADOW


static func biomes(mask: PackedByteArray, seed_value: int) -> PackedByteArray:
	# The climate never changes the outline, including one-cell islands.
	if mask.size() != SIZE:
		return PackedByteArray()
	var tiles := mask.duplicate()
	var rain := _field(seed_value ^ 0x3269, 0.032, 2)
	var rock := _field(seed_value ^ 0x74ba, 0.016, 3)
	for y in H:
		var pole := mini(y, H - y - 1)
		for x in W:
			var i := y * W + x
			if not mask[i]:
				continue
			var ridge := absi(rock[i] - 133)
			if pole * 7 + rain[i] < 184 or (ridge < 5 and rain[i] > 180):
				tiles[i] = SNOW
			elif ridge < 11 and rain[i] > 94:
				tiles[i] = ROCK
			elif rain[i] > 151:
				tiles[i] = WOODS
			elif rain[i] < 75 and pole > 28:
				tiles[i] = SAND
			else:
				tiles[i] = MEADOW
	return tiles
