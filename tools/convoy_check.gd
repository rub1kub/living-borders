extends SceneTree
## godot --path prototype --script ../tools/convoy_check.gd
## --headless checks the routes only. A renderer also checks actual GPU pixels.
## Append -- --maps to include generated roads on all four world sizes.
const Game = preload("res://game.gd")
const Basin = preload("res://basin.gd")
const KEYS = ["boat", "cart", "person0", "person1"]
var game = Game.new(51)
var tick := 0.
var arrived := false
var transfer := false
var checks := 0
var failures := 0
var sea := Preview.new()


class Preview extends "res://sea.gd":
	var recording := false
	var trips: Array = []
	var vehicles := []

	func sprite(k, pos, tint = Color.WHITE, left := false):
		if app.transfer:
			vehicles.append([k, pos])
		super.sprite(k, pos, tint, left)

	func _shuttle(i: int, home: int):
		if recording:
			trips.append([i, home])
		else:
			super._shuttle(i, home)

	func _draw():
		app.paint()


func now():
	return tick


func check(ok: bool, what: String):
	checks += 1
	if not ok:
		if failures < 8:
			printerr("FAIL ", what)
		failures += 1


func _initialize():
	run.call_deferred()


func check_route(r) -> int:
	var changes := 0
	var prev := sea._faces_left(r, r.from, 0.)
	for i in 257:
		var u := i / 256.
		var left := sea._faces_left(r, r.from, u)
		if left != prev:
			changes += 1
		prev = left
		check(left != sea._faces_left(r, r.to, 1. - u), "reverse %d at %f" % [r.index, u])
		var before := sea._path_point(r, maxf(0., u - .03))
		var after := sea._path_point(r, minf(1., u + .03))
		if absf(after.x - before.x) >= 2.:
			check(left == (after.x < before.x), "tangent %d at %f" % [r.index, u])
	return changes


func supply():
	var owners: Array = game.s.who.duplicate()
	sea.recording = true
	sea._visible_roads = sea.paths.values()
	for i in [2, 7, 8]:
		game.s.who[i] = 0
	sea._traffic(game.s)
	check(sea.trips.size() == 3 and [2, 0] in sea.trips and [7, 2] in sea.trips and [8, 7] in sea.trips,
		"Supply traffic follows each town upstream, including distant markets")
	sea.trips.clear()
	game.s.who[2] = -1
	sea._traffic(game.s)
	check(sea.trips.is_empty(), "No civilian traffic behind a broken crossing")
	game.s.who[2] = 0
	sea.moving[7] = true
	sea._traffic(game.s)
	check(sea.trips == [[2, 0]], "Towns on the move suspend both local trips")
	sea.trips.clear()
	sea.moving.clear()
	game.s.who[3] = 0
	sea._traffic(game.s)
	check(sea.trips.size() == 4 and [8, 3] in sea.trips, "New roads restore the shortest capital connection")
	sea._visible_roads.clear()
	sea.trips.clear()
	sea.recording = false
	game.s.who = owners


func run():
	sea.app = self
	sea.model = game
	sea.edges = Basin.EDGES
	sea.sites = Basin.SITES
	for i in sea.edges.size():
		sea.cache_path(i)
	supply()
	for r in sea.paths.values():
		check(check_route(r) <= 3, "jitter on road %d" % r.index)
	var road = {
		"a": Vector2(90, 0), "b": Vector2(90, 280),
		"index": 27, "steps": 280, "from": 0, "to": 1
	}
	check(check_route(road) == 0, "vertical ferry")
	sea.classic = false
	sea.world_scale = 3
	road.erase("turns")
	road.index = 14
	check(check_route(road) == 3, "three turns on winding road")
	transfers()
	var bend = {
		"a": Vector2(1251, 1125), "b": Vector2(1269, 927),
		"index": 23, "steps": 199, "from": 0, "to": 1
	}
	check(check_route(bend) == 2, "two-pixel turn near destination")
	if "--maps" in OS.get_cmdline_user_args():
		check_maps()
	if DisplayServer.get_name() != "headless":
		await check_render()
	sea.frontier.free()
	sea.districts.free()
	sea.free()
	print("Convoys: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func waterway(width: int) -> Dictionary:
	sea._tiles.resize(sea.GRID.x * sea.GRID.y)
	sea._tiles.fill(1)
	for y in 18:
		for x in range(20, 20 + width):
			sea._tiles[y * sea.GRID.x + x] = 0
	return {"a": Vector2(12, 24), "b": Vector2(176, 24),
		"steps": 164, "index": 14, "from": 0, "to": 1, "water": true}


func transfers():
	var road := waterway(24)
	var plan := sea.Freight.plan(sea, road)
	check(plan.runs == [Vector3i(0, 47, 0), Vector3i(48, 119, 1), Vector3i(120, 164, 0)],
		"Two wagons and a boat have separate stretches")
	check(is_same(plan, sea.Freight.plan(sea, road)), "Repeated deliveries share the same quay positions")
	for j in plan.runs.size():
		var from: float = plan.stops[j * 2]
		var to: float = plan.stops[j * 2 + 1]
		for k in 51:
			var p := Vector2i(sea._path_point(road, lerpf(from, to, k / 50.)))
			check(sea._water(p) == (j == 1), "Vehicle stays on its surface")
	var brook := sea.Freight.plan(sea, waterway(5))
	check(brook.runs.size() == 1 and brook.bridges == [Vector2i(47, 63)], "Short brook gets a timber bridge")
	var inland := sea.Freight.plan(sea, waterway(0))
	check(inland.runs.size() == 1 and inland.bridges.is_empty(), "No bridge on a dry road")


func check_maps():
	var world = Game.World.new()
	var tiles = Game.World.make_tiles("random", 12071, 55)
	for scale in Game.World.Rules.SCALES:
		var ready := world.configure("random", 12071, "", tiles, [], scale, 4)
		check(ready, "world scale %d" % scale)
		if not ready:
			continue
		sea.world_scale = scale
		sea.map_data = world
		sea.sites = world.sites
		sea.edges = world.edges
		sea.paths.clear()
		for i in sea.edges.size():
			sea.cache_path(i)
		for r in sea.paths.values():
			check(check_route(r) <= 3, "jitter on generated road %d" % r.index)
		print("Scale %d, %d routes" % [scale, sea.paths.size()])


func check_render():
	var view := SubViewport.new()
	view.size = Vector2i(192, 116)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	sea.world_scale = 3
	sea.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for key in KEYS:
		sea.load_sprite(key)
	sea.visible_world = Rect2(-100, -100, 500, 500)
	sea._tiles.resize(sea.GRID.x * sea.GRID.y)
	sea.map_data = game.map_data
	sea.sync_identity(game)
	sea.frontier.setup(sea.terrain, sea.INKS)
	sea.districts.setup(sea)
	sea.forest.setup(sea)
	sea.frontier.position = Vector2.ZERO
	sea.frontier.scale = Vector2.ONE
	sea.paths[game.edge(0, 1)] = {
		"a": Vector2(10, 40), "b": Vector2(110, 40), "index": 14,
		"steps": 100, "from": 0, "to": 1, "bounds": sea.visible_world
	}
	view.add_child(sea)
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	for side in 2:
		var left := side == 1
		for i in KEYS.size():
			check_sprite(image, KEYS[i], 24 + side * 48, 26 * (i + 1), left)
		# Check attached flags do not shift the sprites. Skip the covered rows.
		var x := 120 + side * 48
		check_sprite(image, "boat", x, 30, left, 5)
		check_sprite(image, "cart", x, 52, left, 3)
		check_sprite(image, "cart", x, 88, left)
		check_sprite(image, "boat", x, 112, left)
	# The real-time clock advances while the simulation is paused.
	sea.clock += 19.
	sea.queue_redraw()
	await RenderingServer.frame_post_draw
	var paused := view.get_texture().get_image()
	var trips := Rect2i(96, 79, 96, 37)
	check(image.get_region(trips).get_data() == paused.get_region(trips).get_data(), "paused trips")
	# The same order switches to a building site on arrival. A second
	# travelling sprite would appear on top of the new settlement.
	arrived = true
	sea.queue_redraw()
	await RenderingServer.frame_post_draw
	var after := view.get_texture().get_image()
	var region := after.get_region(Rect2i(96, 0, 96, 58))
	var blank := region.duplicate()
	blank.fill(after.get_pixel(0, 0))
	check(region.get_data() == blank.get_data(), "settlers stop travelling on arrival")
	if OS.has_environment("CONVOY_PREVIEW"):
		image.resize(1152, 696, Image.INTERPOLATE_NEAREST)
		image.save_png(OS.get_environment("CONVOY_PREVIEW"))
	transfer = true
	var island := ColorRect.new()
	island.size = view.size
	island.color = Color("a5ae5d")
	view.add_child(island)
	view.move_child(island, 0)
	var channel := ColorRect.new()
	channel.size = Vector2(72, 116)
	channel.position.x = 60
	channel.color = Color("256276")
	island.add_child(channel)
	sea.queue_redraw()
	await RenderingServer.frame_post_draw
	if OS.has_environment("CONVOY_PREVIEW"):
		var relay := view.get_texture().get_image()
		relay.resize(1152, 696, Image.INTERPOLATE_NEAREST)
		relay.save_png(OS.get_environment("CONVOY_PREVIEW").get_basename() + "_transfer.png")


func check_sprite(image: Image, key: String, x: int, y: int, left: bool, skip_top := 0):
	var src: Image = sea.sprites[key].get_image()
	x -= floori(src.get_width() * .5)
	y -= src.get_height()
	for j in range(skip_top, src.get_height()):
		for i in src.get_width():
			var expected := src.get_pixel(i, j)
			if expected.a == 1.:
				var col := src.get_width() - 1 - i if left else i
				var actual := image.get_pixel(x + col, y + j)
				check(actual.to_rgba32() == expected.to_rgba32(), key + " at " + str(x, ",", y))


func _offset(p: Vector2):
	# Carts use the same separate, depth-tested actor layer as woodland
	# wildlife. Move both canvases when comparing opposite directions.
	sea.draw_set_transform(p)
	RenderingServer.canvas_item_add_set_transform(sea.forest._actors.get_canvas_item(), Transform2D(0., p))


func paint():
	sea.forest.begin(sea)
	if transfer:
		var road := waterway(24)
		sea.paths[game.edge(0, 1)] = road
		for n in 4:
			_offset(Vector2(0, n * 29))
			sea.vehicles.clear()
			tick = [1.4, 4.0, 7.0, 18.2][n]
			sea._shuttle(0, 1)
			check(sea.vehicles.size() == 3, "Both carts remain at the landings while the boat travels")
			for actor in sea.vehicles:
				check(sea._water(Vector2i(actor[1])) == (actor[0] == "boat"), "Vehicles did not switch type")
		return
	for i in KEYS.size():
		sea.sprite(KEYS[i], Vector2(24, 26 * (i + 1)))
		sea.sprite(KEYS[i], Vector2(72, 26 * (i + 1)), Color.WHITE, true)
	var r = sea.paths[game.edge(0, 1)]
	for side in 2:
		var x := 120 + side * 48
		var p = sea.point_on(r, side, .5)
		# Army sprite sequences are covered separately in battle_visual.gd.
		var order := {"a": side, "b": 1 - side, "f": 0, "kind": Game.SETTLE, "start": 2, "end": 12}
		var stop := sea._arrival(order)
		check(stop > order.start and stop < order.end, "founding includes travel and building")
		tick = stop if arrived else (order.start + stop) * .5
		for row in 2:
			sea._tiles.fill(row)
			_offset(Vector2(x, 29 + 23 * row) - p)
			sea.convoy(order)
		# The regular delivery makes a return journey on either land or
		# water. Advance halfway along the moving part of each 15s leg.
		tick = 15. * (side + .93 * .5)
		for row in 2:
			sea._tiles.fill(1 - row)
			_offset(Vector2(x, 88 + 24 * row) - p)
			sea._shuttle(0, 1)
