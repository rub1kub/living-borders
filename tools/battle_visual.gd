extends "battle_check.gd"
## godot --path prototype --script ../tools/battle_visual.gd -- --silent
## BATTLE_PREVIEW optionally points to an existing directory for filmstrips.
## Add --fronts to also run a two-front bot campaign at six camera sizes.
var builder = preload("res://ui/construction.gd").new()
var spectating := false
var popup := ""
var sketching := false
var quote := {}
var observed := {}


func run():
	sea.setup(self)
	sea.model = game
	routes()
	districts()
	blocked_origin()
	for nation in sea.INKS.size():
		var ordinary: Texture2D = painter._wagon(sea, nation, false)
		var artillery: Texture2D = painter._wagon(sea, nation, true)
		check(ordinary.get_size() == Vector2(24, 14) and artillery.get_size() == Vector2(28, 20), "siege and support")
		check(ordinary != artillery and painter._wagon(sea, nation, true) == artillery, "cached silhouettes")
	var j := battle(1, 0, 0)
	pending_fort(j)
	volley_clock()
	if DisplayServer.get_name() != "headless":
		view = SubViewport.new()
		view.size = Vector2i(size)
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(view)
		view.add_child(sea)
		await frame(4.9)
		check(painter._fields[j.b].lead < 0., "guard holds with fort ready at the deadline")
		check(painter._fields[j.b].raised < 0., "no invented militia")
		await continuity()
		await siege()
		await reinforcement()
		await verdict()
		await volleys()
		await meeting()
		await colours()
		await patrols()
		if OS.has_environment("BATTLE_PREVIEW"):
			backdrop = true
			await strip(0, 3, 1, "advance")
			await strip(0, 3, 1, "artillery", false, 3.15, true)
			await strip(1, 0, 0, "defence", true)
			await strip(3, 20, -1, "harbour")
			await strip(8, 13, 1, "bend", true)
			await strip(4, 19, 1, "guard", true, 1.8)
		if "--fronts" in OS.get_cmdline_user_args():
			await fronts()
	sea.free()
	print("Battle animation: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func battle(a: int, b: int, owner: int) -> Dictionary:
	game = Game.new(51)
	game.s.t = 300
	sea.model = game
	var approach := 3 if b == Game.BEACON else 19 if b == game.capital(owner) else 9
	var j := encounter(a, b, owner, approach)
	j.units = j.power
	j.opt = 0
	return j


func routes():
	for r in sea.paths.values():
		for a in [r.from, r.to]:
			var b: int = r.to if a == r.from else r.from
			var j := {"a": a, "b": b, "start": 0}
			var field: Dictionary = painter._layout(sea, j, sea.sites[b], game.s.who[b])
			check(painter._column(sea, j, field, r, 0.) == sea.sites[a], "own gate")
			var at: Vector2 = painter._column(sea, j, field, r, 1.)
			check(at == field.assembly, "march joins deployed column")
			var origin: Vector2 = sea.sites[a]
			var travel := (at - origin).dot(origin.direction_to(sea.sites[b]))
			check(travel > 0., "march advances on road %d towards %d" % [r.index, b])
			check((field.center - at).dot(field.axis) > 0., "march ends ahead of contact")
			check((field.gate - field.center).dot(field.axis) > 0., "guard starts on city side")


func districts():
	for pair in [[0, 3, 1], [3, 0, 0]]:
		var j := battle(pair[0], pair[1], pair[2])
		# Town 3 is supplied by 5 via 8. An isolated attacker at 1 would
		# correctly be cancelled by the host before capturing the capital.
		if j.a == 3:
			game.s.who[8] = 1
		check(game.route(j.f, j.b) == j.a, "district has a supplied approach")
		var a := {"me": j.f, "page": "", "spectating": false, "hidden_hud": false,
			"builder": {"active": false}, "popup": "", "quote": {}, "sketching": false,
			"claim_preview": PackedInt32Array()}
		var context := {"model": game, "app": a, "active": j.b}
		var copy: Dictionary = game.s.duplicate(true)
		var cells: PackedInt32Array = painter.preview(context)
		check(not cells.is_empty() and game.s == copy, "district shown without changing ownership")
		a.me = pair[2]
		check(painter.preview(context) == cells, "same district for both sides")
		a.claim_preview = PackedInt32Array([17])
		check(painter.preview(context) == a.claim_preview, "freehand border keeps priority")
		a.claim_preview.clear()
		a.popup = "army"
		check(painter.preview(context).is_empty(), "no outline behind menus")
		a.popup = ""
		game.s.t = j.end
		game.finish(j)
		var captured := true
		for id in cells:
			captured = captured and game.s.land[id] == j.f + 1
		check(captured and game.s.who[j.b] == j.f, "victory transfers the highlighted district")
		var area := []
		for _f in game.seats:
			area.append([0, 0])
		var land: PackedByteArray = game.s.land
		for idx in land.size():
			if land[idx]:
				area[land[idx] - 1][game.frontier.yields[idx]] += 1
		check(area == game.s.area, "capture and supply corridor credit each cell once")


func blocked_origin():
	var j := battle(0, 3, 1)
	game.s.jobs.clear()
	game.s.who[1] = 0
	if 1 not in game.adj[3]:
		game.adj[3].append(1)
		game.adj[1].append(3)
	var road: PackedInt32Array = game.front_access._road(game, 0, 3)
	var bypass: PackedInt32Array = game.front_access._road(game, 1, 3)
	for cell in road:
		if cell >= 0 and not cell in bypass and not game.s.land[cell]:
			game.frontier.place(game.s, cell, 2)
			break
	check(game.route(0, 3) == 1 and not game.front_access.allows(game, 0, 0, 3),
		"an alternate road is open, the capital road is blocked")
	var a := {"me": j.f, "page": "", "spectating": false, "hidden_hud": false,
		"builder": {"active": false}, "popup": "", "quote": {}, "sketching": false,
		"claim_preview": PackedInt32Array(), "march_origin": -1}
	var context := {"model": game, "app": a, "active": j.b}
	var cells: PackedInt32Array = painter.preview(context)
	check(not cells.is_empty(), "automatic routing can take the open flank")
	a.march_origin = 0
	check(painter.preview(context).is_empty(), "blocked origin after release hides district")
	a.march = {"target": 3, "source": 1}
	check(painter.preview(context) == cells, "new drag takes priority over earlier selection")
	a.march.source = 0
	check(painter.preview(context).is_empty(), "blocked drag cannot use another road")
	a.march.target = -1
	a.march_origin = 1
	check(painter.preview(context) == cells, "released valid source restores district")


func pending_fort(j: Dictionary):
	var p: Vector2 = sea.sites[j.b]
	game.s.works.append({
		"kind": Game.Works.FORT, "pos": p, "f": 0, "home": j.b,
		"start": game.s.t - 4, "end": j.end, "launch": Vector2.ZERO
	})
	var outlook: Dictionary = game.forecast(j.b, j.power, j.end)
	check(j.power > game.defence(j.b) and outlook.fort_due and not outlook.wins, "fort changes forecast")
	camera(4.)


func continuity():
	var j := battle(0, 3, 1)
	camera(5.)
	var saved: Dictionary = game.s.duplicate(true)
	backdrop = true
	await frame(-.25)
	check(painter._incoming.has(j.b), "march drawn before clash")
	var approaching: Dictionary = painter._incoming.get(j.b, {})
	await frame(.0)
	check(is_same(approaching, painter._fields[j.b]), "same formation at clash")
	backdrop = false
	var first := await frame(2.21)
	sea.clock += 60.
	var paused := await frame(2.21)
	check(first.get_data() == paused.get_data(), "paused poses, particles and cloth")
	check(saved == game.s, "no match mutations")
	check(painter._fields[j.b].raised < 0., "potential militia stays invisible")
	j.militia = true
	var called := await frame(2.21)
	check(first.get_data() == called.get_data(), "no teleport on call")
	await frame(3.9)
	check(painter._fields[j.b].raised > 2. and painter._fields[j.b].lead < 0., "call reverses lead")
	j.power = game.defence(j.b) + 1
	await frame(5.8)
	check(painter._fields[j.b].lead > 0., "stronger attack beats actual militia")


func reinforcement():
	var turn := Vector2.LEFT
	for step in 21:
		var amount := step * .05
		var bend := Vector2.LEFT.rotated((amount - .5) * .16)
		var axis: Vector2 = painter._watch._wheel(bend, Vector2.RIGHT, Vector2.LEFT, amount)
		check(is_equal_approx(axis.length(), 1.) and axis.distance_to(turn) < .20,
			"guard turning back along a road keeps formation")
		turn = axis
	check(turn.is_equal_approx(Vector2.RIGHT), "column faces the front at arrival")
	var j := battle(3, 0, 0)
	game.s.who[8] = 1
	game.s.who[1] = 0
	game.s.t = j.clash - 1
	var plan: Dictionary = Game.Relief.offer(game, 0, j.b)
	if not check_order(plan, j.b, 0):
		return
	var squad: Dictionary = j.relief[0]
	check(squad.source == 1 and squad.arrival == j.clash + 2, "guard's actual path and ETA")
	var troops: Array = j.relief
	for scale in [.17, .7, 2.4]:
		camera(scale)
		backdrop = false
		var original := await frame(.7)
		j.erase("relief")
		var missing := await frame(.7)
		check(original.get_data() != missing.get_data(), "visible column at zoom " + str(scale))
		j.relief = troops
		backdrop = true
		await frame(.88, "help_approach_" + str(roundi(100 * scale)))
	game.s.t = j.clash
	check(not game.forecast(j.b, j.power, j.end).wins and painter._balance(game, j).wins,
		"an order in transit changes the forecast, not the front")
	if not check_order(Game.Relief.offer(game, 1, j.b), j.b, 1):
		return
	camera(3.45)
	backdrop = true
	await frame(.43, "help_contact")
	check(painter._fields[j.b].lead > 0., "attacker advances before help")
	game.s.t = squad.arrival
	Game.Relief.advance(game, j)
	await frame(.0)
	await frame(.30, "help_join")
	await frame(.54, "help_defend")
	check(painter._fields[j.b].lead < 0. and painter._watch.surge(j, tick) < 0.,
		"guard turns the front on arrival")
	backdrop = false
	var snapshot: Dictionary = game.s.duplicate(true)
	var pause := await frame(.62)
	sea.clock += 41.
	check(pause.get_data() == (await frame(.62)).get_data() and snapshot == game.s,
		"paused columns do not move or mutate the orders")
	game.s.t = j.counter.arrival
	Game.Relief.advance(game, j)
	backdrop = true
	await frame(.0)
	await frame(.54, "help_counter")
	check(painter._fields[j.b].lead > 0. and painter._watch.surge(j, tick) > 0.,
		"counter turns the front back exactly when joined")
	# A two-leg journey has a slower strait before the dry, shorter road.
	var road := {"path": PackedInt32Array([8, 3, 0]), "start": 298, "arrival": 308,
		"strength": 2, "f": 0, "source": 8}
	var watch = painter._watch
	var first: Dictionary = watch._road(sea, road, 301.)
	check(first.pos == sea.point_on(sea.paths[sea.path_id(8, 3)], 8, .5)
		and not first.last and sea._water(Vector2i(first.pos)), "boat follows the first crossing")
	check(watch._road(sea, road, 304.).pos == sea.sites[3]
		and watch._road(sea, road, 308.).pos == sea.sites[0], "turn at the intermediate town")
	j = battle(1, 0, 0)
	j.start = 284
	j.clash = 303
	j.end = 309
	j.relief = [road]
	game.s.who[3] = 0
	game.s.who[8] = 0
	camera(4.)
	sea.focus = first.pos
	sea.visible_world = Rect2(sea.focus - size * .125, size * .25)
	backdrop = false
	check(not sea.visible_world.intersects(sea.paths[sea.path_id(1, 0)].bounds),
		"the main battle is out of frame")
	var boat := await frame(1., "help_boat")
	j.erase("relief")
	var ocean := await frame(1.)
	check(boat.get_data() != ocean.get_data(), "visible boat when the town is off screen")
	j.relief = [road]
	backdrop = true
	await frame(1., "help_strait")
	game.freeze(8, 3, 15)
	var crossing: Dictionary = watch._road(sea, road, 300.5)
	check(crossing.ice and crossing.pos == first.pos, "the same crossing can be walked on ice")
	backdrop = false
	var frozen := await frame(.5)
	check(frozen.get_data() != ocean.get_data() and frozen.get_data() != boat.get_data(),
		"walkers visible on ice without a ferry")
	backdrop = true
	await frame(.5, "help_ice")


func check_order(plan: Dictionary, town: int, side: int) -> bool:
	var ok: bool = not plan.is_empty() and game.act(side, Game.RELIEF, town, 0, plan.terms)
	check(ok, "host accepted support order from %d" % side)
	return ok


func siege():
	var j := battle(1, 0, 0)
	camera(4.)
	backdrop = false
	var march := await frame(-2.)
	j.guns = 2
	var no_siege := await frame(-2.)
	check(march.get_data() == no_siege.get_data(), "support never appears without a siege")
	j.guns = 0
	j.siege = 3
	j.opt = Game.SIEGE
	var timber := await frame(-2.)
	check(march.get_data() != timber.get_data(), "siege supplies travel behind the column")
	j.guns = 2
	j.siege += j.guns
	var saved: Dictionary = game.s.duplicate(true)
	var convoy := await frame(-2.)
	check(convoy.get_data() != timber.get_data(), "artillery has its own silhouette")
	var shell := await frame(.83)
	sea.clock += 40.
	var paused := await frame(.83)
	check(shell.get_data() == paused.get_data(), "artillery follows the paused battle clock")
	var hit := await frame(1.13)
	check(shell.get_data() != hit.get_data(), "volley and landing differ")
	check(game.s == saved, "volley has no simulation side effects")
	for scale in [.17, .6]:
		camera(scale)
		var approaching := await frame(-3.)
		var fighting := await frame(1.5)
		check(approaching.get_data() != fighting.get_data(), "direction and clash at country scale")


func _flash_center(img: Image) -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for y in range(50, img.get_height() - 50, 2):
		for x in range(10, img.get_width() - 10, 2):
			var c := img.get_pixel(x, y)
			if c.r > .98 and c.g > .65 and c.g < .70 and c.b < .35:
				sum += Vector2(x, y)
				count += 1
	return sum / count if count else Vector2.INF


func volley_clock():
	check(painter.VOLLEY_TIMES == [.45, 2.40, 4.35], "sound and picture use the agreed beats")
	for beat in painter.VOLLEY_TIMES:
		check(painter._volley_age(beat - .01) < 0., "no early shot")
		check(is_zero_approx(painter._volley_age(beat)), "flash starts on the beat")
		check(is_equal_approx(painter._volley_age(beat + .8), .8), "sparse frame still shows the landing")


func volleys():
	for pair in [[0, 3, 1], [3, 0, 0]]:
		var j := battle(pair[0], pair[1], pair[2])
		backdrop = false
		camera(4.)
		var plain := await frame(.49)
		j.guns = 2
		var quiet := await frame(.49)
		check(quiet.get_data() == plain.get_data(), "no effects without a siege")
		j.guns = 0
		j.siege = 3
		var cart := await frame(.49)
		check(not _flash_center(cart).is_finite(), "timber alone never fires")
		j.guns = 2
		j.opt = Game.SIEGE
		j.siege = 5
		j.power += 5
		var state: Dictionary = game.s.duplicate(true)
		var field: Dictionary = painter._fields[j.b]
		var middle: Vector2 = sea.screen(field.center)
		var heading: float = field.axis.x
		for beat in painter.VOLLEY_TIMES:
			var shot := await frame(beat + .04)
			var glow := _flash_center(shot)
			var offset: float = (middle.x - glow.x) * heading / sea.factor
			check(glow.is_finite() and offset > 20. and offset < 32., "flash on forward edge %s" % pair[0])
			sea.clock += 19.
			var paused := await frame(beat + .04)
			check(shot.get_data() == paused.get_data(), "paused flash")
			var landing := await frame(beat + .62)
			check(landing.get_data() != shot.get_data() and not _flash_center(landing).is_finite(),
				"brief flash, separate landing")
		check(state == game.s, "volley is visual only")
		j.end = j.clash + 3
		var fast := await frame(.25)
		check(_flash_center(fast).is_finite(), "flash follows the normalized clock")
		j.end = j.clash + 6
		backdrop = true
		var name := "volley_right" if heading > 0. else "volley_left"
		for zoom in [.17, .70, 1.35, 4.]:
			camera(zoom)
			await frame(.51, name + "_" + str(roundi(zoom * 100)))
		await frame(.76, name + "_smoke")
		await frame(1.08, name + "_landing")


func strip(a: int, b: int, owner: int, label: String, rally := false, scale := 4., guns := false):
	var j := battle(a, b, owner)
	camera(scale)
	var steps := [-minf(5., j.clash - j.start), -3.5 if j.b != Game.BEACON else -1.4, .0, .51,
		1.13, 2.29, 2.89, 3.5, 4.55, 5.14, 5.86, 6.]
	if guns:
		j.opt = Game.SIEGE
		j.siege = 5
		j.guns = 2
		j.power += j.siege
		steps = [-2., .42, .48, .56, .73, 1.09, 1.34, 2.43, 2.68, 3.04, 4.38, 5.05]
	var cell := Vector2i(636, 324) if guns else Vector2i(490, 300)
	var strip_img := Image.create(cell.x * 3, cell.y * 4, false, Image.FORMAT_RGBA8)
	for n in steps.size():
		var t: float = steps[n]
		if rally and n == 5:
			j.militia = true
		if not guns and n == steps.size() - 1:
			game.s.t = j.end
			game.s.jobs.erase(j)
			game.finish(j)
			t = .02
		var picture := await frame(t)
		var crop := Rect2i((view.size - cell) / 2, cell)
		strip_img.blit_rect(picture, crop, Vector2i(n % 3, n / 3) * cell)
	var path := OS.get_environment("BATTLE_PREVIEW").path_join("sequence_" + label + ".png")
	check(strip_img.save_png(path) == OK, label)


# Reciprocal orders share a road but have separate ranks and bearings.
func meeting():
	var j := battle(0, 3, 1)
	var k := j.duplicate(true)
	k.f = 1
	k.a = j.b
	k.b = j.a
	game.s.jobs.append(k)
	backdrop = true
	for scale in [.37, 1.6]:
		camera(scale)
		sea.focus = sea.sites[j.a].lerp(sea.sites[j.b], .5)
		await frame(-4.5, "front_pair_" + str(roundi(scale * 100)))
		var g: Dictionary = painter._guides
		check(g.size() == 2, "both orders remain visible")
		if g.size() != 2:
			return
		check(g[j.b].bearing.dot(g[k.b].bearing) < 0., "columns walk in opposite directions")
		check(g[j.b].point.distance_to(g[k.b].point) * scale > 7., "separate lanes")
		if scale > 1.:
			var out: Dictionary = painter._incoming[j.b]
			var back: Dictionary = painter._incoming[k.b]
			check(out.offset == -back.offset, "marching units use both lanes")


func verdict():
	var j := battle(0, 3, 1)
	camera(3.2)
	backdrop = true
	await frame(-3.92, "order_outbound")
	await frame(2.4, "order_push")
	await frame(5.86, "order_break")
	game.s.t = j.end
	game.s.jobs.erase(j)
	game.finish(j)
	check(game.s.who[j.b] == j.f and game.s.aftermath.size() == 1, "a real change of owner")
	if game.s.aftermath.is_empty():
		return
	var report: Dictionary = game.s.aftermath[0]
	var state: Dictionary = game.s.duplicate(true)
	var entry = painter._returning(sea, report, report.time + .2)
	check(entry and entry.flags.size() == 1 and entry.flags[0][1] == j.f, "the entering standard belongs to the victor")
	await frame(.58, "order_occupy")
	await frame(1.32, "order_enter")
	await frame(2.14, "order_held")
	check(game.s == state and painter._returning(sea, report, tick) == null, "no extra occupation or permanent flags")
	game.s.who[j.b] = report.defender
	check(painter._returning(sea, report, report.time + .5) == null, "no entry after the town changes hands")


func patrols():
	battle(0, 3, 1)
	var s = game.s
	s.jobs.clear()
	s.wars.clear()
	s.t = 98
	for cell in game.frontier.grid.disc(game.positions[3], 49.):
		game.frontier.place(s, cell, 1)
	s.land_rev += 1
	sea.focus = game.positions[0].lerp(game.positions[3], .5)
	sea.zoom = 3.8
	sea.change()
	var road: Dictionary = sea.paths[sea.path_id(0, 3)]
	check(road in sea._visible_roads and not road.water, "visible land road")
	# The isolated render contains only the units. A cached point alone
	# cannot pass this test if the visible road iterator misses the front.
	sea.measure_routes = true
	backdrop = false
	var blank := (await frame(.1)).get_data()
	check(game.act(0, Game.TREATY, 1, game.treaties.WAR), "open the land front")
	var guard := (await frame(.1)).get_data()
	check(guard != blank, "war puts patrols onto the actual map")
	options.day = true
	check((await frame(.1)).get_data() != guard, "night patrol carries a lantern")
	backdrop = true
	await frame(.1, "border_night")
	options.day = false
	await frame(.1, "border_day")
	backdrop = false
	var mid: int = game.frontier.grid.index_of(game.positions[0].lerp(game.positions[3], .5))
	var prior: int = s.land[mid] - 1
	game.frontier.place(s, mid, 2)
	s.land_rev += 1
	check((await frame(.1)).get_data() == blank, "a third country blocks a road behind its line")
	game.frontier.place(s, mid, prior)
	s.land_rev += 1
	check((await frame(.1)).get_data() == guard, "reopened front reuses the correct side")
	s.who[3] = 0
	s.who[8] = 1
	check((await frame(.1)).get_data() == blank, "no guard on a road to a friendly town after a transfer")
	var ferry: Dictionary = sea.paths[sea.path_id(3, 8)]
	sea.focus = game.positions[3].lerp(game.positions[8], .5)
	sea.change()
	check(ferry in sea._visible_roads and ferry.water and (await frame(.1)).get_data() == blank,
		"no patrol across water")
	sea.focus = game.positions[0].lerp(game.positions[3], .5)
	sea.change()
	s.who[3] = 1
	s.who[8] = -1
	check(game.act(0, Game.TREATY, 1, game.treaties.PEACE)
		and game.act(1, Game.TREATY, 0, game.treaties.ACCEPT)
		and (await frame(.1)).get_data() == blank, "a peace treaty withdraws the patrols")
	# Temporary guards answer to the capture clock, independently of a
	# patrol on the border. No earlier rendered battle is required.
	s.who[3] = 0
	for cell in game.frontier.grid.disc(game.positions[3], 49.):
		game.frontier.place(s, cell, 0)
	s.land_rev += 1
	var v = s.villages[3]
	v.watch_owner = 0
	v.watch_until = s.t + 15
	v.watch = 1
	var one := (await frame(.1)).get_data()
	v.watch = 2
	var two := (await frame(.1)).get_data()
	check(one != blank and two != one, "an occupied gate displays the real defence bonus")
	sea.clock += 80.
	check((await frame(.1)).get_data() == two, "paused match preserves the watch")
	sea.clock -= 80.
	sea.Heraldry.apply(game, PackedInt32Array([143, 1]), [])
	sea.sync_identity(game)
	check((await frame(.1)).get_data() != two, "even a custom dye reaches the sentries")
	s.who[3] = 1
	check((await frame(.1)).get_data() == blank, "a new owner never inherits the former guard")
	s.who[3] = 0
	s.t = v.watch_until - 1
	check((await frame(.3)).get_data() != blank, "guards still visible as they return inside")
	s.t = v.watch_until
	check((await frame(.0)).get_data() == blank, "guards leave at the public deadline")
	sea.measure_routes = false
	backdrop = true


func colours():
	var j := battle(0, 3, 1)
	var flag := PackedByteArray()
	for y in sea.Heraldry.HEIGHT:
		for x in sea.Heraldry.WIDTH:
			var mark := absi(x - 6) + absi(y - 5)
			flag.append(1 if mark <= 2 else 4 if mark <= 4 else 3 if y < 8 else 11)
	backdrop = false
	camera(4.)
	var original := await frame(1.34)
	sea.Heraldry.apply(game, PackedInt32Array([6, 10]), [])
	sea.sync_identity(game)
	var swapped := await frame(1.34)
	check(original.get_data() != swapped.get_data(), "costumes follow seat colours after a swap")
	sea.Heraldry.apply(game, game.s.colors, [flag])
	sea.sync_identity(game)
	var saved: Dictionary = game.s.duplicate(true)
	var customised := await frame(1.34)
	check(customised.get_data() != swapped.get_data(), "army raises the custom flag")
	backdrop = true
	await frame(1.34, "profile_army")
	check(saved == game.s, "display does not alter identity")
	check(sea.banners[j.f].get_size() == Vector2(20, 12), "profile flag dimensions")


# Find a real attack in the bot campaign. Issue the second through the
# ordinary host API if the bots haven't committed to a second front.
func _other_attack(j: Dictionary, owner: int) -> Dictionary:
	for k in game.s.jobs:
		if k.kind != Game.ATTACK or game.s.who[k.b] != owner or k.end <= j.end:
			continue
		if game.forecast(k.b, k.power, k.end).gap > 2 and k.b != game.capital(owner):
			return k
	for town in game.connected(owner):
		if town == game.capital(owner) or game.job_at(town):
			continue
		for source in game.adj[town]:
			var f: int = game.s.who[source]
			if f < 0 or f == owner:
				continue
			for opt in [2, Game.SIEGE]:
				var offer: Dictionary = game.rate(f, town, Game.ATTACK, opt)
				var end: int = game.s.t + offer.time
				if offer.err or end <= j.end or game.job_at(offer.a):
					continue
				if game.forecast(town, offer.power, end).gap <= 2:
					continue
				if not game.at_war(f, owner) and not game.act(f, Game.TREATY, owner, game.treaties.WAR):
					continue
				if game.act(f, Game.ATTACK, town, opt):
					print("Added a legal second order on the existing front")
					return game.job_at(town)
	return {}


func _two_fronts() -> Array:
	var bots := range(game.seats)
	while game.s.t < 270 and game.s.winner < 0:
		game.tick(bots)
		for j in game.s.jobs:
			if j.kind == Game.ATTACK and j.start == game.s.t:
				observed[j.b] = j.duplicate(true)
			if game.s.t < 170 or j.kind != Game.ATTACK or j.clash < game.s.t + 3:
				continue
			var owner: int = game.s.who[j.b]
			if owner < 0 or game.s.f[owner].u < 2 or not game.forecast(j.b, j.power, j.end).militia:
				continue
			var second := _other_attack(j, owner)
			if second:
				return [j, second]
	return []


func fronts():
	var world := Game.World.new()
	var tiles := Game.World.make_tiles("random", 12071, 55)
	world.configure("random", 12071, "", tiles, [], 9, 16)
	game = Game.new(12071, world)
	game.s.beacon = false
	var orders := _two_fronts()
	check(orders.size() == 2, "two-front campaign")
	if orders.is_empty():
		return
	var job: Dictionary = orders[0]
	var second: Dictionary = orders[1]
	me = game.s.who[job.b]
	print("Two fronts at t=%d, targets %d and %d" % [game.s.t, job.b, second.b])
	backdrop = true
	page = ""
	sea.setup(self)
	sea.model = game
	sea.sync_identity(game)
	sea.sync_plots(game)
	while game.s.t < job.clash - 3:
		game.tick([])
	var saved: Dictionary = game.s.duplicate(true)
	var target: Vector2 = game.positions[job.b]
	var source: Vector2 = game.positions[job.a]
	for dim in [Vector2(1440, 810), Vector2(960, 540)]:
		size = dim
		view.size = Vector2i(size)
		for scale in [.17, .6, .85, 1.65]:
			sea.focus = target.lerp(source, .42)
			sea.zoom = world.scale * scale
			sea.change()
			await frame(.0)
			await frame(.15, "front_%d_%d" % [size.x, roundi(scale * 100)])
			var guides: Dictionary = painter._guides
			for j in [job, second]:
				var road: Dictionary = sea.paths[sea.path_id(j.a, j.b)]
				if not road.bounds.intersects(sea.visible_world):
					continue
				check(guides.has(j.b), "keep visible threats highlighted")
				if not guides.has(j.b):
					continue
				var front: Dictionary = guides[j.b]
				check(front.guard == me and front.incoming and front.src == j.a, "right owner and source")
				check(front.home == sea.sites[j.b] and front.bearing.is_normalized(), "right destination")
				if not front.small:
					var u: float = (tick - j.start) / (j.clash - j.start)
					var at: Vector2 = painter._column(sea, j, painter._incoming[j.b], road, u)
					check(at == front.point, "trail meets marching column")
			check(guides.size() <= (4 if size.x < 1000 else 6), "no web of distant wars")
			if scale == .85 and size.x == 1440:
				await cost("tactical map, %d contested roads," % painter._watch._lines.size())
	sea.active = job.b
	await frame(.15, "front_selected")
	check(painter._guides.has(job.b), "selection keeps the attack")
	sea.active = -1
	check(saved == game.s, "routes never alter the match")
	while game.s.t < job.clash + 1:
		game.tick([])
	await scales(job)
	while game.s.t < job.end - 1:
		game.tick([])
	await frame(.8, "front_held")
	game.tick([])
	await frame(.52, "front_back")
	var reports: Array = game.s.f[me].reports.filter(func(r): return r.target == job.b and r.time == job.end)
	check(reports.size() == 1 and reports[0].militia and not reports[0].won, "watch and militia hold the town")
	if reports.is_empty():
		return
	var report: Dictionary = reports[0]
	var start = painter._returning(sea, report, job.end + .1)
	var finish = painter._returning(sea, report, job.end + 1.)
	check(start != null and finish != null and start.units.size() > 4, "militia walks home with the guard")
	if start and finish:
		var gate: Vector2 = painter._fields[job.b].gate
		check(start.units[0][0].distance_to(gate) > finish.units[0][0].distance_to(gate), "walk back towards gate")
	check(painter._returning(sea, report, job.end + 2.1) == null, "watch disappears inside")
	sea.focus = game.positions[second.b]
	sea.change()
	while game.s.t < second.end:
		await frame(.9, "front_taken_0")
		game.tick([])
	await frame(.52, "front_taken_1")
	var loss: Array = game.s.f[me].reports.filter(func(r): return r.target == second.b and r.time == second.end)
	check(loss.size() == 1 and loss[0].get("won", false) and game.s.who[second.b] == loss[0].attacker,
		"second battle result")
	if loss:
		var force = painter._returning(sea, loss[0], tick)
		check(force and force.units.all(func(unit):
			return unit.size() == 1 or (unit[1] == loss[0].attacker and not unit[5])
		), "victors alone enter after a capture")
	await frame(2.1, "front_gone")


func scales(job: Dictionary):
	# Emulate project.godot's expanded 1440x840 canvas in a 960x540 window.
	size = Vector2(1494, 840)
	view.size = Vector2i(960, 540)
	view.size_2d_override = Vector2i(size)
	view.size_2d_override_stretch = true
	var factor := minf(size.x / (sea.world_size.x + 72.), size.y / (sea.world_size.y + 36.))
	var target: Vector2 = game.positions[job.b]
	for zoom in [1., 1.55, .46 / factor, .70 / factor, .91 / factor, .94 / factor, 1.45 / factor, 3.6 / factor]:
		sea.focus = target
		sea.zoom = zoom
		sea.change()
		await frame(.01)
		var pos := Vector2i(sea.screen(target) * Vector2(view.size) / size)
		var label := "scale_%03d" % roundi(sea.factor * 100.)
		print(label, " city ", pos, " stretch ", snappedf(sea.get_viewport_transform().x.x, .001))
		await frame(.25, label)
		var field: Dictionary = painter._fields[job.b]
		var stage: Dictionary = painter._stage(sea, job, field)
		var pixel: float = sea.factor * stage.unit * sea.get_viewport_transform().x.x
		check(pixel >= .64, "formation remains visible " + label)
		if zoom == 1.:
			await cost("live")
			# A separate rendering stress sample. Align the clocks of up to
			# 16 different recorded assaults, without ticking a modified game.
			var current: Array = game.s.jobs
			var sample := []
			for j in observed.values():
				if not sea.paths.has(sea.path_id(j.a, j.b)) or game.s.who[j.b] < 0:
					continue
				var order: Dictionary = j.duplicate()
				order.start = game.s.t - 13
				order.clash = game.s.t - 1
				order.end = game.s.t + 5
				sample.append(order)
				if sample.size() >= 16:
					break
			game.s.jobs = sample
			await cost("stress")
			game.s.jobs = current
			painter._fields.clear()
			painter._incoming.clear()
			await frame(.25)
	sea.zoom = 1.65 / factor
	sea.focus = target
	sea.change()


func cost(label: String):
	# Measure only CPU command generation, not map painting, GPU work or
	# screenshot readback. Warm up the sprite and geometry caches first.
	var count := 0
	for j in game.s.jobs:
		if j.kind == Game.ATTACK:
			count += 1
	var samples := PackedInt64Array()
	backdrop = false
	sea.measure_routes = true
	for n in 20:
		tick = game.s.t + n * .042
		sea.queue_redraw()
		await RenderingServer.frame_post_draw
		if n > 3:
			samples.append(sea.paint_us)
	samples.sort()
	print("Battle paint CPU, %s %d orders: median %d us, max %d us" % [label, count, samples[8], samples[-1]])
	sea.measure_routes = false
	backdrop = true
