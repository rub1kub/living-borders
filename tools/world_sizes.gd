extends SceneTree
## Every terrain at each size, with deterministic roads and no isolated towns.
const World = preload("res://maps/world.gd")
const Rules = preload("res://match_rules.gd")
const Grid = preload("res://land_grid.gd")
var failed := 0
var checks := 0
var worlds := 0
var longest := 0


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failed += 1
		if failed <= 30:
			printerr("FAIL ", label)
	return ok


func inspect(kind: String, size_scale: int, value: int, land: int):
	var terrain := World.make_tiles(kind, value, land)
	var label := "%s x%d seed %d" % [kind, size_scale, value]
	var seats := Rules.capacity(size_scale)
	var world = World.new()
	var before := Time.get_ticks_msec()
	if not check(world.configure(kind, value, "", terrain, [], size_scale, seats), label + " placement"):
		return
	var duration := Time.get_ticks_msec() - before
	longest = maxi(longest, duration)
	var grid := Grid.new(world)
	if not check(grid.COUNT == 44800 * size_scale * size_scale, label + " extent"):
		return
	check(
		world.sites.size() == Rules.towns(size_scale) + 1 and world.capitals.size() == seats,
		label + " towns and nations"
	)
	var seen := {}
	var adjacent := []
	for i in world.sites.size():
		var idx := grid.index_of(world.sites[i])
		var expected: int = -1 if i == 20 else i
		if not check(idx >= 0 and grid.site(idx) == expected and not seen.has(idx), label + " site %d" % i):
			return
		seen[idx] = true
		adjacent.append([])
	var routes := {}
	for pair in world.edges:
		var a = pair[0]
		var b = pair[1]
		var id := World.edge(a, b)
		if not check(a != b and not routes.has(id), label + " road %s" % str(pair)):
			return
		routes[id] = true
		adjacent[a].append(b)
		adjacent[b].append(a)
	var reached := {0: true}
	var queue := [0]
	var head := 0
	while head < queue.size():
		var at = queue[head]
		head += 1
		for other in adjacent[at]:
			if other == 20 or reached.has(other):
				continue
			reached[other] = true
			queue.append(other)
	check(reached.size() == world.sites.size() - 1 and adjacent[20].size() >= 2, label + " road connectivity")
	for id in world.capitals:
		check(id in reached and world.capitals.count(id) == 1, label + " valid capitals")
	var starts := World.Starts.new(world.sites, world.tiles, size_scale, kind, world.edges, world.waterways)
	for n in range(2, seats + 1):
		var seats_preview = starts.pick(n)
		check(seats_preview.size() == n and 20 not in seats_preview, label + " player count %d" % n)
		if n == seats:
			check(seats_preview == world.capitals, label + " same lobby and game")
		if kind == "wall" and n % 2 == 0:
			for j in range(0, n, 2):
				var first = world.sites[seats_preview[j]]
				var second = world.sites[seats_preview[j + 1]]
				check(
					first.y == second.y and first.x + second.x == 840 * size_scale,
					label + " mirrored seat %d" % j
				)
		if n == 2 and size_scale >= 6:
			var lo: int = starts._cost[seats_preview[0]]
			var hi: int = starts._cost[seats_preview[1]]
			check(absi(lo - hi) <= 12, label + " duel journey costs %d/%d" % [lo, hi])
	if kind == "wall":
		var reflected = World.Routes.mirrors(world.sites, size_scale)
		for route in world.edges:
			var mirror = World.edge(reflected[route[0]], reflected[route[1]])
			if not check(routes.has(mirror), label + " mirrored route %s" % str(route)):
				break
	var wire := world.to_wire()
	check(World.valid_wire(wire), label + " accepted")
	if value == 12071 and kind == "random":
		var copy := World.new()
		check(
			(
				copy.load_wire(wire)
				and copy.regions == world.regions
				and copy.edges == world.edges
				and copy.capitals == world.capitals
			),
			label + " reconstruct"
		)
		for key in ["scale", "kind", "capitals", "sites", "tiles"]:
			var bad := wire.duplicate(true)
			match key:
				"scale":
					bad.scale = 999
				"kind":
					bad.kind = "invalid"
				"capitals":
					bad.capitals[0] = 20
				"sites":
					bad.sites[-1] = bad.sites[0]
				"tiles":
					bad.tiles[10] = 255
			check(not World.valid_wire(bad), label + " reject " + key)
	worlds += 1
	print(label, ": ", duration, "ms, ", world.edges.size(), " roads, ", grid.COUNT, " cells")


func _init():
	for size_scale in Rules.SCALES:
		for kind in World.TYPES:
			if kind != "classic" or size_scale > 1:
				inspect(kind, size_scale, 12071, 55)
	for seed_value in [0, 773, 999999999]:
		for kind in ["islands", "wall", "anthill", "random", "japan"]:
			inspect(kind, 9, seed_value, 30)
	print("World sizes: %d maps, %d checks, %d failures, max %dms" % [worlds, checks, failed, longest])
	quit(int(failed > 0))
