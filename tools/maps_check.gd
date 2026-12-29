extends SceneTree
## godot --headless --path prototype --script ../tools/maps_check.gd
const World = preload("res://maps/world.gd")
const Canvas = preload("res://maps/canvas_model.gd")
const Game = preload("res://game.gd")
const MatchLink = preload("res://net.gd")
const SEED := 123
const SIZE := World.W * World.H
const TILE_STEP := 9
const LAND_WIDTH := World.W * 3
const LAND_HEIGHT := World.H * 3
const SITE_COUNT := 61
var checks := 0
var failures := 0
var expanded := false


func check(ok: bool, context: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL maps: ", context)
	return ok


func editor():
	var canvas := Canvas.new()
	var empty := canvas.tiles.duplicate()
	# The pointer jumps a hundred cells per event. Even a one-cell coast
	# must contain a flood fill and undo as a single stroke.
	canvas.begin_stroke(Vector2i(10, 10), Canvas.Terrain.MEADOW, 0)
	for corner in [Vector2i(110, 10), Vector2i(110, 60), Vector2i(10, 60), Vector2i(10, 10)]:
		canvas.stroke_to(corner)
	canvas.end_stroke()
	var shore := canvas.tiles.duplicate()
	check(shore.count(Canvas.Terrain.MEADOW) == 300, "continuous brush outline")
	canvas.fill(Vector2i(25, 25), Canvas.Terrain.FOREST)
	check(canvas.tiles.count(Canvas.Terrain.FOREST) == 99 * 49, "no leaks across the brush stroke")
	check(canvas.undo() and canvas.tiles == shore, "undo fill")
	check(canvas.undo() and canvas.tiles == empty, "undo stroke")
	check(canvas.redo() and canvas.tiles == shore, "redo stroke")


func match_on(kind: String):
	var tiles := World.make_tiles(kind, SEED, 55)
	if not check(tiles.size() == SIZE, kind + " dimensions"):
		return
	check(tiles == World.make_tiles(kind, SEED, 55), kind + " repeatable terrain")
	var world := World.new()
	if not check(world.configure(kind, SEED, "", tiles), kind + " configuration"):
		return
	if not check(world.scale == 3 and world.regions.size() == SIZE, kind + " scaled geography"):
		return
	var seen := {}
	for i in world.sites.size():
		var p: Vector2 = world.sites[i]
		var cell := floori(p.x / TILE_STEP) + World.W * floori(p.y / TILE_STEP)
		if not check(cell >= 0 and cell < SIZE and tiles[cell] > 0, kind + " site on land"):
			return
		if not check(world.regions[cell] == i + 1, kind + " site region %d" % i):
			return
		seen[cell] = true
	if not check(world.sites.size() == SITE_COUNT and seen.size() == SITE_COUNT, kind + " distinct sites"):
		return
	var peer := World.new()
	var wire: Dictionary = bytes_to_var(var_to_bytes(world.to_wire()))
	check(MatchLink._valid_world(wire), kind + " accepted by network")
	if kind == "wall":
		var malformed := wire.duplicate()
		malformed.sites = wire.sites.slice(0, 21)
		check(not MatchLink._valid_world(malformed), "reject truncated map")
		malformed.sites = wire.sites.duplicate()
		malformed.sites[-1] = Vector2(World.W * TILE_STEP, 0)
		check(not MatchLink._valid_world(malformed), "reject x outside map")
		malformed.sites[-1] = Vector2(0, World.H * TILE_STEP)
		check(not MatchLink._valid_world(malformed), "reject y outside map")
	if not check(peer.load_wire(wire), kind + " deserialize"):
		return
	check(peer.to_wire() == world.to_wire(), kind + " network round-trip")
	check(peer.scale == world.scale and peer.edges == world.edges, kind + " shared scale and roads")
	check(peer.regions == world.regions and peer.waterways == world.waterways, kind + " shared geography")
	var game := Game.new(SEED, world)
	var grid = game.frontier.grid
	if not check(grid.W == LAND_WIDTH and grid.H == LAND_HEIGHT and grid.STEP == 3, kind + " land grid"):
		return
	if not check(
		grid.COUNT == 9 * SIZE and game.s.land.size() == grid.COUNT, kind + " nine subcells per tile"
	):
		return
	if not check(
		game.s.who.size() == SITE_COUNT and game.s.villages.size() == SITE_COUNT, kind + " villages"
	):
		return
	for i in range(21, SITE_COUNT):
		var idx: int = game.frontier.grid.index_of(world.sites[i])
		check(game.frontier.grid.site(idx) == i and not game.adj[i].is_empty(), kind + " village %d" % i)
		check(game.s.who[i] == -1 and game.s.villages[i].n == 5, kind + " initial village %d" % i)
	for f in 4:
		var i: int = game.frontier.grid.index_of(world.sites[f * 5])
		check(game.alive(f) and game.s.land[i] == f + 1, kind + " capital %d" % f)
	for tick in 800:
		game.tick([0, 1, 2, 3])
		if not expanded and game.s.who.slice(21).max() >= 0:
			expanded = true
		if game.s.winner >= 0:
			break
	check(game.s.winner in range(4) and game.alive(game.s.winner), kind + " winner by 800 s")
	check(not game.s.reason.is_empty(), kind + " victory reason")
	for idx in grid.COUNT:
		if not game.s.land[idx]:
			continue
		var tile := floori((idx % LAND_WIDTH) / 3.0) + World.W * floori(idx / (LAND_WIDTH * 3.0))
		if not tiles[tile]:
			check(false, kind + " claimed water at %d" % idx)
			return
	print(kind, " winner=", game.s.winner, " t=", game.s.t, " ", game.s.reason)


func _initialize():
	editor()
	var classic := World.new()
	check(classic.scale == 1 and classic.sites.size() == 21, "classic layout")
	check(classic.to_wire().is_empty() and MatchLink._valid_world(classic.to_wire()), "classic wire")
	for density in [30, 55, 80]:
		var mask := World.make_tiles("random", SEED, density)
		check(SIZE - mask.count(0) == SIZE * density / 100, "land fraction %d%%" % density)
	for kind in World.TYPES:
		if kind != "classic":
			match_on(kind)
	check(expanded, "bots reached an outlying village")
	print("Maps: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
