extends "battle_check.gd"
## godot --path prototype --script ../tools/battle_visual.gd -- --silent
## BATTLE_PREVIEW optionally points to an existing directory for filmstrips.
## Add --fronts to also run a two-front bot campaign at six camera sizes.
var builder = preload("res://ui/construction.gd").new()
var spectating := false
var popup := ""
var sketching := false
var quote := {}


func run():
	sea.setup(self)
	sea.model = game
	routes()
	districts()
	for nation in sea.INKS.size():
		var ordinary: Texture2D = painter._wagon(sea, nation, false)
		var artillery: Texture2D = painter._wagon(sea, nation, true)
		check(ordinary.get_size() == artillery.get_size() and artillery.get_width() == 24., "siege convoy")
		check(ordinary != artillery and painter._wagon(sea, nation, true) == artillery, "cached silhouettes")
	var j := battle(1, 0, 0)
	pending_fort(j)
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
		await meeting()
		if OS.has_environment("BATTLE_PREVIEW"):
			backdrop = true
			await strip(0, 3, 1, "advance")
			await strip(1, 0, 0, "artillery", false, 3.15, true)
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
	var j := encounter(a, b, owner)
	j.units = j.power
	j.opt = 0
	j.start = j.clash - (3 if b == Game.BEACON else 19 if b == game.capital(owner) else 9)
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
	for pair in [[0, 3, 1], [1, 0, 0]]:
		var j := battle(pair[0], pair[1], pair[2])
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
	await frame(.0)
	check(painter._fields[j.b].deployed, "same formation at clash")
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


func siege():
	var j := battle(1, 0, 0)
	camera(4.)
	backdrop = false
	var march := await frame(-2.)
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


func strip(a: int, b: int, owner: int, label: String, rally := false, scale := 4., guns := false):
	var j := battle(a, b, owner)
	camera(scale)
	var steps := [-1.4, -.02, .0, .51, 1.06, 2.29, 2.89, 3.5, 4.55, 5.14, 5.86, 6.]
	if guns:
		j.opt = Game.SIEGE
		j.siege = 5
		j.guns = 2
		j.power += j.siege
		steps = [-2., -.02, .57, .74, .87, 1.11, 1.37, 2.29, 3.14, 3.5, 4.55, 5.86]
	var cell := Vector2i(490, 300)
	var strip_img := Image.create(cell.x * 3, cell.y * 4, false, Image.FORMAT_RGBA8)
	for n in steps.size():
		var t: float = steps[n]
		if rally and n == 5:
			j.militia = true
		if n == steps.size() - 1:
			game.finish(j)
		var picture := await frame(t)
		var crop := Rect2i((view.size - cell) / 2, cell)
		strip_img.blit_rect(picture, crop, Vector2i(n % 3, n / 3) * cell)
	var path := OS.get_environment("BATTLE_PREVIEW").path_join("sequence_" + label + ".png")
	check(strip_img.save_png(path) == OK, label)


# Reciprocal orders share a road, but neither their arrows nor their
# approaching columns should appear to be moving as one formation.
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
		check(g[j.b].bearing.dot(g[k.b].bearing) < 0., "arrows point in opposite directions")
		check(g[j.b].point.distance_to(g[k.b].point) * scale > 7., "separate lanes")
		if scale > 1.:
			var out: Dictionary = painter._incoming[j.b]
			var back: Dictionary = painter._incoming[k.b]
			check(out.offset == -back.offset, "marching units use both lanes")


# Reproduce a real two-front attack on the 540-site map. Stop issuing
# orders after the bots commit, letting only the real automatic defence act.
func fronts():
	var world := Game.World.new()
	var tiles := Game.World.make_tiles("random", 12071, 55)
	world.configure("random", 12071, "", tiles, [], 9, 16)
	game = Game.new(12071, world)
	game.s.beacon = false
	var bots := range(game.seats)
	while game.s.t < 150:
		game.tick(bots)
	me = 5
	backdrop = true
	page = ""
	sea.setup(self)
	sea.model = game
	sea.sync_identity(game)
	sea.sync_plots(game)
	sea.focus = game.positions[240]
	sea.zoom = world.scale * 1.65
	sea.change()
	await frame(.9, "front_taken_0")
	game.tick(bots)
	await frame(.52, "front_taken_1")
	var loss: Array = game.s.f[me].reports.filter(func(r): return r.target == 240 and r.time == game.s.t)
	check(loss.size() == 1 and loss[0].won and game.s.who[240] == loss[0].attacker
		and painter._returning(sea, loss[0], tick) == null, "no false return on defeat")
	while game.s.t < 158:
		game.tick(bots)
	sea.sync_plots(game)
	var job: Dictionary = game.job_at(407)
	var second: Dictionary = game.job_at(40)
	var ready: bool = (job.get("kind", -1) == Game.ATTACK and second.get("kind", -1) == Game.ATTACK
		and game.s.who[407] == me and game.s.who[40] == me)
	check(ready, "two-front campaign")
	if not ready:
		return
	while game.s.t < job.clash - 3:
		game.tick([])
	var saved: Dictionary = game.s.duplicate(true)
	var target: Vector2 = game.positions[job.b]
	var source: Vector2 = game.positions[job.a]
	for dim in [Vector2(1440, 810), Vector2(760, 420)]:
		size = dim
		view.size = Vector2i(size)
		for scale in [.17, .6, 1.65]:
			sea.focus = target.lerp(source, .42)
			sea.zoom = world.scale * scale
			sea.change()
			await frame(.0)
			await frame(.15, "front_%d_%d" % [size.x, roundi(scale * 100)])
			var guides: Dictionary = painter._guides
			check(guides.has(job.b) and guides.has(second.b), "keep both threats highlighted")
			check(guides.size() <= (4 if size.x < 1000 else 6), "no web of distant wars")
			for j in [job, second]:
				if not guides.has(j.b):
					continue
				var front: Dictionary = guides[j.b]
				check(front.guard == me and front.incoming and front.src == j.a, "right owner and source")
				check(front.home == sea.sites[j.b] and front.bearing.is_normalized(), "right destination")
				if not front.small:
					var road: Dictionary = sea.paths[sea.path_id(j.a, j.b)]
					var u: float = (tick - j.start) / (j.clash - j.start)
					var at: Vector2 = painter._column(sea, j, painter._incoming[j.b], road, u)
					check(at == front.point, "trail meets marching column")
	sea.active = job.b
	await frame(.15, "front_selected")
	check(painter._guides.has(job.b) and painter._guides.has(second.b), "selection keeps both orders")
	sea.active = -1
	check(saved == game.s, "routes never alter the match")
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
	await frame(2.1, "front_gone")
