extends SceneTree
## godot --headless --path prototype --script ../tools/ridges_check.gd -- --silent
const Landscape = preload("res://maps/landscape.gd")
const Forest = preload("res://forest.gd")
const Ridges = preload("res://maps/ridges.gd")
const Rules = preload("res://match_rules.gd")
const World = preload("res://maps/world.gd")
const SEED := 1229
var checks := 0
var failures := 0


class Canopy:
	var coverage: Image
	var stamps := 0

	func _init(size: Vector2i) -> void:
		coverage = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)

	func clear_peak(sprite: Image, box: Rect2i, corner: Vector2i) -> void:
		coverage.blit_rect_mask(sprite, sprite, box, corner)
		stamps += 1


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ridges: ", label)


func _relief() -> void:
	var peaks := Ridges.new(SEED, Landscape._peak)
	var ice := [0, 0]
	var detail := true
	var reused := true
	for climate in 2:
		for slot in Ridges.RADII.size():
			var sprite := peaks._get_peak(slot, bool(climate))
			reused = reused and sprite == peaks._get_peak(slot, bool(climate))
			var shadows := {}
			var max_light := 0.
			var min_light := 1.
			var opaque := 0
			for y in sprite.get_height():
				for x in sprite.get_width():
					var c := sprite.get_pixel(x, y)
					if c.a >= .98:
						max_light = maxf(max_light, c.get_luminance())
						min_light = minf(min_light, c.get_luminance())
						opaque += 1
						if c.b > .76 and c.g > .79:
							ice[climate] += 1
					elif c.a > 0. and c.a < .4:
						shadows[c.a8] = true
			detail = detail and shadows.size() > 6 and max_light - min_light > .19 and opaque > 8
	check(reused and peaks._shapes.size() == Ridges.RADII.size() * 2, "one cache per bake")
	check(detail, "varied lit faces, stone and translucent shadows at every size")
	check(
		ice[1] > ice[0] and ice[0] > 0, "snowfields on the high crests and stronger in polar biomes"
	)
	var same := Ridges.new(SEED, Landscape._peak)
	var other := Ridges.new(SEED + 1, Landscape._peak)
	var last := Ridges.RADII.size() - 1
	var sample := peaks._get_peak(last, true).get_data()
	check(
		same._get_peak(last, true).get_data() == sample, "seeded shape independent of lookup order"
	)
	check(other._get_peak(last, true).get_data() != sample, "different world changes the ridges")


func _outline() -> void:
	# This corner is part of the sprite rectangle but not the silhouette.
	const STRIDE := 12
	var ground := PackedByteArray()
	ground.resize(STRIDE * STRIDE)
	ground.fill(Landscape.ROCK)
	var clear := PackedByteArray()
	clear.resize(ground.size())
	var sprite := Image.create(15, 12, false, Image.FORMAT_RGBA8)
	sprite.fill_rect(Rect2i(6, 1, 3, 6), Color.WHITE)
	sprite.set_pixel(2, 9, Color(0., 0., 0., .15))
	var offset := Vector2i(5, 5)
	var peaks := Ridges.new(SEED, Landscape._peak)
	var rows := peaks._outline(sprite, offset)
	clear[STRIDE + 1] = 2
	check(Ridges._fits(ground, clear, STRIDE, offset, rows), "road through transparent corner")
	ground[4 * STRIDE + 2] = Landscape.WATER
	check(not Ridges._fits(ground, clear, STRIDE, offset, rows), "shadow cannot darken water")
	ground[4 * STRIDE + 2] = Landscape.ROCK
	clear[2 * STRIDE + 3] = 1
	check(not Ridges._fits(ground, clear, STRIDE, offset, rows), "rock over a reserved site")


func _corridor() -> void:
	const STRIDE := 184
	var ground := PackedByteArray()
	ground.resize(STRIDE * STRIDE)
	ground.fill(Landscape.ROCK)
	var clear := PackedByteArray()
	clear.resize(ground.size())
	# A one-cell strait, a road and a reserved village in otherwise solid rock.
	for j in STRIDE:
		ground[j * STRIDE + 83] = Landscape.WATER
		clear[j * STRIDE + j] = 2
		for i in range(105, 120):
			if j > 60 and j < 75:
				clear[j * STRIDE + i] = 1
	var labels := ground.duplicate()
	var claims := clear.duplicate()
	var img := Image.create(STRIDE * 3, STRIDE * 3, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	var mountains := Ridges.new(SEED, Landscape._peak)
	var canopy := Canopy.new(img.get_size())
	for j in range(50, STRIDE - 50, 3):
		for i in range(50, STRIDE - 50, 6):
			mountains.plant(img, ground, clear, STRIDE, i, j, 9, false, canopy)
	check(ground == labels and clear == claims, "ground and clearance masks remain read-only")
	check(canopy.stamps > 8, "mountain footprints sent to the forest")
	var violations := 0
	var visible := 0
	var pixels := img.get_data()
	for y in range(150, img.get_height() - 150):
		for x in range(150, img.get_width() - 150):
			var cell := (y / 3) * STRIDE + x / 3
			if pixels[3 * (y * img.get_width() + x)] == 255:
				continue
			if not labels[cell] or claims[cell] or not canopy.coverage.get_pixel(x, y).a:
				violations += 1
			visible += 1
	check(visible > 2000, "visible rock and shadow coverage")
	check(violations == 0, "water, road, village and forest masking")
	var stamp_count := canopy.stamps
	mountains.plant(img, ground, clear, STRIDE, 83, 81, 9, false, canopy)
	check(canopy.stamps == stamp_count, "rejected stamp leaves forest unchanged")


func _fringe() -> void:
	const STRIDE := 144
	var ground := PackedByteArray()
	ground.resize(STRIDE * STRIDE)
	ground.fill(Landscape.ROCK)
	var clear := PackedByteArray()
	clear.resize(ground.size())
	var img := Image.create(STRIDE * 3, STRIDE * 3, false, Image.FORMAT_RGB8)
	var mountains := Ridges.new(SEED, Landscape._peak)
	mountains.plant(img, ground, clear, STRIDE, 72, 72, 9, false)
	check(mountains._tree_line.is_empty(), "bare summit away from forest")
	var bare := img.get_data()
	ground[72 * STRIDE + 81] = Landscape.FOREST
	var edge := Ridges.new(SEED, Landscape._peak)
	img.fill(Color.BLACK)
	edge.plant(img, ground, clear, STRIDE, 72, 72, 9, false)
	check(edge._tree_line.size() == 1 and bare != img.get_data(), "fir fringe next to woods")
	var polar := Ridges.new(SEED, Landscape._peak)
	polar.plant(img, ground, clear, STRIDE, 72, 72, 9, true)
	check(polar._tree_line.is_empty(), "no green fringe on the glacier")


func _wind() -> void:
	# Force the tallest crests onto the first editable line of a new strip.
	const STRIDE := 172
	var canopy := Forest.Rows.new(STRIDE * 3)
	var j := ceili((Forest.BLOCK + Forest.Rows.GUARD) / 3.)
	canopy.advance(j * 3)
	canopy.strip.fill(Color8(45, 0, 0))
	var ground := PackedByteArray()
	ground.resize(STRIDE * STRIDE)
	ground.fill(Landscape.ROCK)
	var clear := PackedByteArray()
	clear.resize(ground.size())
	var img := Image.create(STRIDE * 3, STRIDE * 3, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	var peaks := Ridges.new(SEED, Landscape._peak)
	peaks.plant(img, ground, clear, STRIDE, 80, j, 9, false, canopy)
	var hidden := 0
	var leaked := 0
	for y in range(j * 3 - Forest.Rows.GUARD, j * 3):
		for x in range(170, 320):
			var c := img.get_pixel(x, y)
			var depth := canopy.strip.get_pixel(x, y - canopy.top).r8
			if c != Color.WHITE:
				hidden += 1
				if depth == 45:
					leaked += 1
	var tallest := 0
	for slot in Ridges.RADII.size():
		tallest = maxi(tallest, peaks._get_peak(slot, false).get_height() - Ridges.PAD)
	check(tallest <= Forest.Rows.GUARD, "crest stays within editable forest rows")
	check(hidden > 100 and leaked == 0, "wind does not redraw covered branches over the rock")


func _world(scale: int) -> void:
	var world := World.new()
	var tiles := World.make_tiles("random", SEED, 56)
	var count := Rules.towns(scale)
	var ready := world.configure("random", SEED, "", tiles, [], scale, Rules.capacity(scale))
	check(ready and world.sites.size() == count + 1, "%d towns and the Beacon" % count)
	if not ready:
		return
	var original := tiles.duplicate()
	var sites := world.sites.duplicate()
	var edges := world.edges.duplicate(true)
	var thread := Thread.new()
	var job := Landscape.bake.bind(tiles, world.sites, SEED, scale, world.edges)
	var start := Time.get_ticks_usec()
	if thread.start(job) != OK:
		check(false, "start worker")
		return
	var img: Image = thread.wait_to_finish()
	var ms := (Time.get_ticks_usec() - start) * .001
	var target := Rules.grid(scale) * Rules.CELL + Landscape.MARGIN * 2
	check(
		img != null and img.get_size() == target and img.get_format() == Image.FORMAT_RGB8,
		"%d-town RGB bake" % count
	)
	if scale == 1 and img:
		var second: Image = job.call()
		check(img.get_data() == second.get_data(), "identical worker and main thread pixels")
	check(
		tiles == original and sites == world.sites and edges == world.edges,
		"map topology unchanged"
	)
	print("%d towns, %d rock tiles, bake %.1f ms" % [count, tiles.count(Landscape.ROCK), ms])


func _initialize() -> void:
	_relief()
	_outline()
	_corridor()
	_fringe()
	_wind()
	for scale in Rules.SCALES:
		_world(scale)
	print("ridges: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
