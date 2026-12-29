extends SceneTree
## godot --headless --path prototype --script ../tools/walls_check.gd -- --silent
const Game = preload("res://game.gd")
const Walls = preload("res://walls.gd")
const SEED := 12071
var checks := 0
var failures := 0


class View:
	const INKS := [Color.ORANGE, Color.TEAL]
	var model
	var visible_world := Rect2(0, 0, 840, 480)
	var overview := false
	var calls := 0

	func draw_texture(_tex: Texture2D, _pos: Vector2) -> void:
		calls += 1


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL walls: ", label)
	return ok


func _fort(g, pos: Vector2, index: int = 0) -> Dictionary:
	var b := {
		"kind": g.Works.FORT,
		"f": 0,
		"pos": pos,
		"home": index,
		"start": 0,
		"end": 10,
		"upgrade_end": 0,
		"launch": pos
	}
	g.s.works.append(b)
	return b


func _links() -> void:
	var view := View.new()
	var g = Game.new(SEED)
	view.model = g
	var w = Walls.new()
	var grid = g.frontier.grid
	# Use a flat test patch. Never write into the shared classic coast mask.
	grid._sites = grid._sites.duplicate()
	grid._sites.fill(1)
	g.s.land.fill(1)
	g.s.t = 10
	var a := _fort(g, Vector2(91.5, 100.5))
	var b := _fort(g, a.pos + Vector2(168, 0))
	_fort(g, Vector2(185, 87)).kind = g.Works.STORE
	_fort(g, Vector2(145, 82)).f = -1
	b.end = 11
	w.draw(view)
	check(w._forts.size() == 1 and view.calls == 1, "only finished occupied forts")
	g.s.t = 11
	w.draw(view)
	check(w._links.size() == 1 and view.calls == 4, "include touching radii")
	b.pos.x += 1
	w.draw(view)
	check(w._links.is_empty(), "do not exceed combined range by a pixel")
	b.pos.x += 20
	a.upgrade_end = 23
	g.s.t = 22
	w.draw(view)
	check(w._links.is_empty(), "unfinished upgrade")
	g.s.t = 23
	w.draw(view)
	check(w._links.size() == 1 and w._forts[0].rank == 2, "mixed level range")
	b.pos.x += 21
	w.draw(view)
	check(w._links.is_empty(), "only one level II")
	b.upgrade_end = 23
	w.draw(view)
	check(w._links.size() == 1, "both level II")
	b.f = 1
	w.draw(view)
	check(w._links.is_empty(), "owner change without a clock tick")
	a.f = 1
	g.s.land.fill(2)
	g.s.land_rev += 1
	w.draw(view)
	check(w._links.size() == 1, "new owner can reconnect")
	var middle: int = grid.index_of(a.pos.lerp(b.pos, .5))
	for value in [0, 1]:
		g.s.land[middle] = value
		g.s.land_rev += 1
		w.draw(view)
		check(w._links.is_empty(), "single neutral or enemy cell %d" % value)
	g.s.land[middle] = 2
	grid._sites[middle] = 0
	g.s.land_rev += 1
	w.draw(view)
	check(w._links.is_empty(), "water breaks the link even if painted")
	grid._sites[middle] = 1
	var gate: int = grid.index_of(a.pos.round() + Vector2(0, 14))
	g.s.land[gate] = 1
	g.s.land_rev += 1
	w.draw(view)
	check(w._links.size() == 1 and not (w._forts[0].mask & 256), "clip occupied gate")
	g.s.works.clear()
	w.draw(view)
	check(w._forts.is_empty() and w._links.is_empty(), "removed forts leave no walls")
	g.s.land.fill(1)
	g.s.land_rev += 1
	for p in [Vector2(90, 90), Vector2(180, 180), Vector2(90, 180), Vector2(180, 90)]:
		_fort(g, p)
	w.draw(view)
	check(w._links.size() == 3, "connected square has no cycles")
	for pair in w._links:
		var diff: Vector2 = w._forts[pair.x].pos - w._forts[pair.y].pos
		check(diff.length() == 90., "short sides before diagonals")
	var edges: Array = w._links.duplicate()
	view.calls = 0
	view.visible_world = Rect2(125, 85, 12, 12)
	w.draw(view)
	check(view.calls == 1, "visible wall with both forts beyond the viewport")
	check(w._links == edges, "zooming into the wall keeps its neighbours")
	view.visible_world = Rect2(-555, -555, 100, 100)
	view.calls = 0
	w.draw(view)
	check(view.calls == 0, "nothing drawn off screen")
	view.visible_world = Rect2(0, 0, 840, 480)
	w.draw(view)
	check(w._links == edges, "returning to the forts restores the same links")
	# The only available segments are the two diagonals. Never draw both.
	for p in [Vector2(135, 90), Vector2(180, 135), Vector2(135, 180), Vector2(90, 135)]:
		g.s.land[grid.index_of(p)] = 0
	g.s.land_rev += 1
	w.draw(view)
	check(w._links.size() == 1, "reject intersecting diagonals")


func _large() -> void:
	var world = Game.World.new()
	var tiles := PackedByteArray()
	tiles.resize(280 * 160)
	tiles.fill(1)
	var towns := []
	for y in 18:
		for x in 30:
			towns.append(Vector2(x * 9 + 4.5, y * 8 + 4.5) * 27.)
	towns.insert(Game.BEACON, Vector2(140.5, 154.5) * 27.)
	if not check(world.configure("custom", SEED, "", tiles, towns, 9, 16), "540-town world"):
		return
	var g = Game.new(SEED, world)
	g.s.land.fill(1)
	g.s.t = 30
	for i in g.positions.size():
		if i != Game.BEACON:
			g.s.who[i] = 0
			_fort(g, g.positions[i] + Vector2(33, 0), i)
	var view := View.new()
	view.model = g
	view.overview = true
	var w = Walls.new()
	w.draw(view)
	check(view.calls == 0 and w._forts.is_empty(), "no work in overview")
	view.overview = false
	var start := Time.get_ticks_usec()
	w.draw(view)
	var cold := Time.get_ticks_usec() - start
	var count: int = w._forts.size()
	check(count > 12 and count < 54 and w._links.size() == count - 1, "local network with margin")
	check(view.calls > 0 and view.calls < 30, "draw only nearby walls")
	var samples := PackedInt64Array()
	for i in 100:
		start = Time.get_ticks_usec()
		w.draw(view)
		samples.append(Time.get_ticks_usec() - start)
	samples.sort()
	start = Time.get_ticks_usec()
	g.s.land[0] = 2
	g.s.land_rev += 1
	w.draw(view)
	var refresh := Time.get_ticks_usec() - start
	check(w._links.size() == count - 1, "land change preserves the network")
	start = Time.get_ticks_usec()
	g.s.land[g.s.land.size() - 1] = 2
	g.s.land_rev += 1
	w.draw(view)
	var remote := Time.get_ticks_usec() - start
	check(w._links.size() == count - 1, "remote land change")
	var pair: Vector2i = w._links.front()
	var a: Vector2 = w._forts[pair.x].pos
	var b: Vector2 = w._forts[pair.y].pos
	g.s.land[g.frontier.grid.index_of(a.lerp(b, .5))] = 0
	g.s.land_rev += 1
	w.draw(view)
	check(not w._links.has(pair), "local change invalidates the cached corridor")
	check(w._links.size() == count - 1, "alternate route around a blocked corridor")
	start = Time.get_ticks_usec()
	view.visible_world.position = Vector2(6000, 2800)
	w.draw(view)
	var pan := Time.get_ticks_usec() - start
	check(w._forts[0].pos.x > 5400 and w._links.size() == w._forts.size() - 1, "move camera")
	print(
		(
			"540 towns / 540 forts (us): cold %d, p50 %d, p95 %d, local %d, remote %d, pan %d"
			% [cold, samples[49], samples[94], refresh, remote, pan]
		)
	)


func _initialize() -> void:
	_links()
	_large()
	print("walls: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
