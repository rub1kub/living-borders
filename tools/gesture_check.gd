extends SceneTree
## godot --headless --path prototype --script ../tools/gesture_check.gd
const Grid = preload("res://land_grid.gd")
var failures := 0
var checks := 0


func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		if failures <= 10:
			printerr("FAIL ", label)


func flat_map(scale: int) -> Grid:
	var regions := PackedInt32Array()
	regions.resize(Grid.BASE_W * Grid.BASE_H)
	regions.fill(1)
	# One coastal strip plus a tile occupied by the Beacon.
	for y in Grid.BASE_H:
		regions[y * Grid.BASE_W + 36] = 0
	regions[32 * Grid.BASE_W + 22] = 21
	return Grid.new({"classic": false, "regions": regions, "scale": scale, "capitals": [0, 1]})


func sampled(path: PackedVector2Array, divisions: int) -> PackedVector2Array:
	var points := PackedVector2Array([path[0]])
	for i in range(1, path.size()):
		for step in range(1, divisions + 1):
			points.append(path[i - 1].lerp(path[i], float(step) / divisions))
	return points


# Independent oracle: the centre must lie within the radius of some segment.
func reference(grid: Grid, path: PackedVector2Array, radius: float) -> PackedInt32Array:
	var cells := PackedInt32Array()
	for y in 84:
		for x in 84:
			var idx := y * grid.W + x
			if grid.site(idx) < 0:
				continue
			var q := grid.center(idx)
			for i in range(1, path.size()):
				var near := Geometry2D.get_closest_point_to_segment(q, path[i - 1], path[i])
				if near.distance_squared_to(q) <= radius * radius:
					cells.append(idx)
					break
	return cells


func strokes(grid: Grid):
	var paths := [
		[Vector2(31.5, 97.5), Vector2(181.5, 97.5)],
		[Vector2(91.5, -10), Vector2(91.5, 216)],
		[Vector2(10, 8), Vector2(202, 152)],
		[Vector2(21, 169), Vector2(14, 77), Vector2(85, 22), Vector2(165, 36)],
		[Vector2(12, 20), Vector2(60, 45), Vector2(165, 16), Vector2(144, 90), Vector2(210, 163)],
		[Vector2(25, 79), Vector2(176, 79), Vector2(25, 79)]
	]
	for points in paths:
		var path := PackedVector2Array(points)
		var cells := grid.outline(path, 12.)
		check(grid.is_stroke(path, 12.), "open gesture %s" % [path])
		check(cells == reference(grid, path, 12.), "round tip and coast %s" % [path])
		check(cells == grid.outline(sampled(path, 21), 12.), "event frequency %s" % [path])
		path.reverse()
		check(cells == grid.outline(path, 12.), "direction %s" % [path])
	var random := RandomNumberGenerator.new()
	random.seed = 7041
	for trial in 40:
		var a := Vector2(random.randf_range(-12, 209), random.randf_range(-12, 209))
		var b := Vector2(random.randf_range(-12, 209), random.randf_range(-12, 209))
		var path := PackedVector2Array([a, b])
		var radius := random.randf_range(2., 26.)
		check(grid.outline(path, radius) == reference(grid, path, radius), "diagonal %d" % trial)
	# A 3:4 diagonal has cell centres lying exactly on both tangent lines.
	var diagonal := PackedVector2Array([Vector2(31.5, 61.5), Vector2(151.5, 151.5)])
	var edge := grid.outline(diagonal, 15.)
	for n in 11:
		for side: int in [-1, 1]:
			var point := diagonal[0] + Vector2(12, 9) * n + Vector2(-9, 12) * side
			var idx := grid.index_of(point)
			check((idx in edge) == (grid.site(idx) >= 0), "exact tangent")
	for count in [3, 15, 71, 191]:
		var filled := grid.outline(sampled(diagonal, count), 15.)
		check(
			edge == filled,
			"tangent at %d divisions (%d / %d)" % [count, edge.size(), filled.size()]
		)


func loops(grid: Grid):
	for points in [
		[Vector2(31.5, 61.5), Vector2(151.5, 151.5), Vector2(48, 172), Vector2(31.5, 61.5)],
		[Vector2(45, 45), Vector2(51, 45), Vector2(51, 48), Vector2(45, 48), Vector2(45, 45)],
		[Vector2(45, 25), Vector2(160, 25), Vector2(160, 140), Vector2(45, 140)],
		[Vector2(20, 20), Vector2(160, 20), Vector2(160, 130), Vector2(20, 130), Vector2(20, 26)]
	]:
		var path := PackedVector2Array(points)
		var cells := grid.polygon(path)
		check(not grid.is_stroke(path, 18.), "loop")
		check(not cells.is_empty() and grid.outline(path, 18.) == cells, "exact loop fill")
		check(grid.outline(sampled(path, 35), 18.) == cells, "densely sampled loop")


func curves_and_coasts(grid: Grid):
	var path := PackedVector2Array()
	var centre := Vector2(52, 53)
	for i in 31:
		path.append(centre + Vector2.from_angle(deg_to_rad(i * 10)) * 32.)
	var sweep := path.slice(0, 19)
	check(grid.is_stroke(sweep, 9.), "open semicircle")
	check(grid.index_of(centre) not in grid.outline(sweep, 9.), "no closing chord")
	check(not grid.is_stroke(path, 9.), "near-complete circle")
	check(grid.index_of(centre) in grid.outline(path, 9.), "fill near-complete circle")
	var a := Vector2(31.5, 97.5)
	var b := Vector2(181.5, 97.5)
	var cells := grid.outline(PackedVector2Array([a, b]), 12.)
	check(grid.outline(PackedVector2Array([a, a, b, b]), 12.) == cells, "duplicate events")
	var land := PackedByteArray()
	land.resize(grid.COUNT)
	land[grid.index_of(a)] = 1
	var adjacent := grid.touching(cells, land, 0)
	check(not adjacent.is_empty() and adjacent.size() < cells.size(), "coast clips the route")
	check(grid.index_of(b) not in adjacent, "no leap across the channel")


# The town flood uses only a slice of the world mask. Seeds near the
# edges must keep the same left/right/up/down order, with no row wrap.
func district(grid: Grid):
	var land := PackedByteArray()
	land.resize(grid.COUNT)
	for seed in [0, grid.W - 1, grid.COUNT - grid.W, grid.COUNT - 1, grid.W * 10 + 8]:
		var expected := PackedInt32Array([seed])
		var cells := PackedInt32Array([-1, seed, seed, grid.COUNT])
		for offset in [-1, 1, -grid.W, grid.W]:
			var idx: int = seed + offset
			cells.append(idx)
			if grid.site(idx) >= 0 and absi(idx % grid.W - seed % grid.W) <= 1:
				expected.append(idx)
		cells.append(seed + (4 if seed % grid.W == 0 else -4))
		cells.reverse()
		check(grid.touching(cells, land, 0, seed) == expected, "ordered district from %d" % seed)
	check(grid.touching(PackedInt32Array([-1, grid.COUNT]), land, 0, 0).is_empty(), "no valid district cells")


func invalid(grid: Grid):
	var p := Vector2(72, 72)
	for points in [
		[], [p], [p, p, p], [p, p + Vector2(.5, .3)], [p, Vector2.INF], [p, Vector2(1e17, 0)]
	]:
		var path := PackedVector2Array(points)
		check(
			not grid.is_stroke(path, 12.) and grid.outline(path, 12.).is_empty(), "no click capture"
		)
	var segment := PackedVector2Array([p, p + Vector2(80, 10)])
	for radius in [0., -1., NAN, INF, 1e12]:
		check(grid.outline(segment, radius).is_empty(), "invalid radius")
	check(grid.outline(sampled(segment, 192), 10.).is_empty(), "too many points")
	check(grid.outline(sampled(segment, 191), 10.) == grid.outline(segment, 10.), "192 samples")
	var zigzag := PackedVector2Array()
	for i in 192:
		zigzag.append(Vector2((i % 2) * 800, i))
	check(grid.outline(zigzag, 12.).is_empty(), "excessive travel")


func _init():
	var grid := flat_map(1)
	strokes(grid)
	loops(grid)
	curves_and_coasts(grid)
	invalid(grid)
	var huge := flat_map(9)
	district(grid)
	district(huge)
	var path := PackedVector2Array([Vector2(5, 7), Vector2(7505, 4210)])
	var dense := sampled(path, 191)
	var start := Time.get_ticks_usec()
	var cells := huge.outline(dense, 18.)
	var elapsed := Time.get_ticks_usec() - start
	check(cells.size() > 30000 and cells[-1] < huge.COUNT, "giant diagonal")
	check(cells == huge.outline(path, 18.), "giant sparse vs dense")
	var rng := RandomNumberGenerator.new()
	rng.seed = 821
	for i in 40:
		var b := Vector2(rng.randi_range(3200, 7554), rng.randi_range(500, 4000))
		var start_point := Vector2(rng.randi_range(25, 3180), rng.randi_range(500, 4000))
		var straight := PackedVector2Array([start_point, b])
		var precise := huge.outline(straight, 18.)
		var scattered := huge.outline(sampled(straight, 191), 18.)
		check(
			precise == scattered,
			"sparse diagonal %d (%d / %d)" % [i, precise.size(), scattered.size()]
		)
	print(
		(
			"Gesture QA: %d checks, %d failures, giant %d cells in %d us"
			% [checks, failures, cells.size(), elapsed]
		)
	)
	quit(int(failures != 0))
