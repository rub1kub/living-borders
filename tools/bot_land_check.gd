extends SceneTree
## godot --headless --path prototype --script ../tools/bot_land_check.gd [-- --extended]
## Compare the same game with and without civilian surveying, including the
## regular council, diplomacy, construction and income in both runs. Add
## --late to repeat the sixteen-seat comparison after seven minutes.
const Game = preload("res://game.gd")
const World = preload("res://maps/world.gd")
const SEED := 12071
var failures := 0


class TrackedGame:
	extends Game
	var founded := 0

	func finish(job):
		var vacant: bool = s.who[job.b] < 0
		super.finish(job)
		if job.kind == SETTLE and vacant and s.who[job.b] == job.f:
			founded += 1


class Survey:
	extends "res://bot_land.gd"
	var enabled := false
	var errors := 0
	var orders := 0
	var buyers := {}
	var last_time := -1
	var tick_us := 0
	var price := -1

	func _civilian(g, f: int, points: PackedVector2Array, surplus: int) -> bool:
		if not super._civilian(g, f, points, surplus):
			return false
		var q = g.frontier.preview(g, f, points)
		price = q.g
		if q.err or q.w != price or q.u or price <= 0:
			errors += 1
		return true

	func turn(g, f: int) -> void:
		if not enabled:
			return
		var s = g.s
		var p = s.f[f]
		var g0: int = p.g
		var w0: int = p.w
		var u0: int = p.u
		var n: int = s.claims.size()
		var jobs: int = s.jobs.size()
		var rev: int = s.land_rev
		var state: int = g.rng.state
		var start := Time.get_ticks_usec()
		super.turn(g, f)
		tick_us += Time.get_ticks_usec() - start
		if s.jobs.size() != jobs or s.land_rev != rev or p.u != u0 or g.rng.state != state:
			errors += 1
		if n == s.claims.size():
			if p.g != g0 or p.w != w0:
				errors += 1
			return
		var order = s.claims.back()
		if s.t == last_time or s.t < 2 * g.INCOME or order.f != f or s.claims.size() != n + 1:
			errors += 1
		if p.g < 6 or p.w < 6 or g0 - p.g != price or w0 - p.w != price:
			errors += 1
		for idx in order.cells:
			if s.land[idx] or g.frontier.grid.site(idx) < 0:
				errors += 1
				break
		orders += 1
		buyers[f] = true
		last_time = s.t


func check(ok: bool, label: String):
	if not ok:
		printerr("FAIL bot land ", label)
		failures += 1


func _initialize():
	gap()
	placed_town()
	compare(World.new(), 150)
	var cases := [["random", SEED, 9, 16]]
	if OS.get_cmdline_user_args().has("--extended"):
		cases += [["islands", 3041, 3, 8], ["world", 623, 6, 8], ["random", 1229, 9, 8]]
	for spec in cases:
		var world := World.new()
		var tiles := World.make_tiles(spec[0], spec[1], 55)
		if not world.configure(spec[0], spec[1], "", tiles, [], spec[2], spec[3]):
			check(false, "setup %s" % [spec])
			continue
		compare(world, 180)
		if spec[3] == 16 and OS.get_cmdline_user_args().has("--late"):
			compare(world, 420)
	print("bot_land failures=", failures)
	quit(1 if failures else 0)


func gap():
	# Purchase a C-shaped field against the capital, leaving a dry pocket.
	# Neither the pocket nor the resources are planted directly in game state.
	var g = Game.new(SEED)
	var home: Vector2 = g.positions[g.capital(0)]
	var path := PackedVector2Array()
	for v in [
		Vector2(-18, -30),
		Vector2(-75, -30),
		Vector2(-75, 30),
		Vector2(-18, 30),
		Vector2(-18, 10),
		Vector2(-56, 10),
		Vector2(-56, -10),
		Vector2(-18, -10),
		Vector2(-18, -30)
	]:
		path.append(home + v)
	var idx: int = g.frontier.grid.index_of(home - Vector2(47, 0))
	check(g.claim(0, path), "gap setup")
	for t in 15:
		g.tick([])
	check(g.frontier.grid.site(idx) >= 0 and not g.s.land[idx], "free pocket")
	var probe := Survey.new()
	probe.enabled = true
	for t in 100:
		g.tick([])
		probe.turn(g, 0)
	check(g.s.land[idx] == 1 and not probe.errors, "pocket closed via ordinary orders")


func placed_town():
	var g = Game.new(SEED)
	var site: Vector2 = g.positions[g.capital(0)] + Vector2(90, -10)
	var plan = g.plot(0, site)
	if plan.err or not g.found(0, site):
		check(false, "custom town setup")
		return
	for t in plan.time:
		g.tick([])
	check(g.positions[plan.b] == site and site != g.map_data.sites[plan.b], "custom location")
	var owners: Array = g.s.who.duplicate()
	var fields := PackedInt32Array()
	for idx in g.frontier.grid.disc(site, 45.):
		if not g.s.land[idx]:
			fields.append(idx)
	var probe := Survey.new()
	probe.enabled = true
	for t in 180:
		g.tick([])
		probe.turn(g, 0)
	var bought := 0
	for idx in fields:
		bought += int(g.s.land[idx] == 1)
	check(bought > 0 and not probe.errors, "survey around custom town")
	check(owners == g.s.who and g.positions[plan.b] == site, "land does not settle or move towns")


func compare(world, seconds: int):
	var base := simulate(world, seconds, false)
	var result := simulate(world, seconds, true)
	print(
		"bot_land ", [world.kind, world.scale, world.capitals.size(), seconds], " base=", base, " on=", result
	)
	check(result.buyers >= world.capitals.size() / 2, "participation")
	check(result.cells > base.cells * (1.03 if world.scale == 1 else 1.15), "broad expansion")
	check(result.edge_density < base.edge_density, "compact borders")
	# Losing a capital can vacate dozens of towns in one tick. Compare
	# completed foundations separately from the surviving town count.
	check(result.founded >= base.founded * .9, "construction")
	if not base.vacated and not result.vacated:
		check(result.towns >= base.towns * .9, "settlement growth")


func simulate(world, seconds: int, enabled: bool) -> Dictionary:
	var g = TrackedGame.new(SEED, world)
	var probe := Survey.new()
	probe.enabled = enabled
	g.land_planner = probe
	var bots := range(g.seats)
	var times := PackedInt64Array()
	var total := 0
	while g.s.t < seconds and g.s.winner < 0:
		probe.tick_us = 0
		g.tick(bots)
		times.append(probe.tick_us)
		total += probe.tick_us
	check(not probe.errors, "orders, cost, reserves, neutrality, RNG and timing")
	var result := shape(g.s.land, g.frontier.grid.W)
	result.towns = g.s.who.size() - g.s.who.count(-1) - int(g.s.who[g.BEACON] >= 0)
	result.founded = g.founded
	result.vacated = g.seats + g.founded - result.towns
	result.alive = g.countries()
	if enabled:
		times.sort()
		result.orders = probe.orders
		result.buyers = probe.buyers.size()
		result.mean_us = total / times.size()
		result.p95_us = times[floori(times.size() * .95)]
		result.max_us = times[-1]
	return result


func shape(land: PackedByteArray, width: int) -> Dictionary:
	# Shared borders count once on each side. Thin corridors have many
	# exposed sides per cell. Measure after the timing sample.
	var cells := 0
	var edges := 0
	for idx in land.size():
		var f := land[idx]
		if not f:
			continue
		cells += 1
		edges += int(idx < width or land[idx - width] != f)
		edges += int(idx + width >= land.size() or land[idx + width] != f)
		edges += int(idx % width == 0 or land[idx - 1] != f)
		edges += int(idx % width == width - 1 or land[idx + 1] != f)
	return {"cells": cells, "edge_density": snappedf(100. * edges / cells, .01)}
