extends SceneTree
## godot --headless --path prototype --script ../tools/bot_land_check.gd [-- --extended]
## Compare the same game with and without civilian surveying, including the
## regular council, diplomacy, construction and income in both runs. Add
## --late to repeat the sixteen-seat comparison after seven minutes.
const Game = preload("res://game.gd")
const World = preload("res://maps/world.gd")
const SEED := 12071
var failures := 0


class QuotedFrontier:
	extends "res://frontier.gd"
	var quote := {}
	var quotes := 0

	func preview(g, f, points):
		quotes += 1
		quote = super.preview(g, f, points)
		return quote


class TrackedGame:
	extends Game
	var founded := 0

	func _init(value, world = null):
		frontier = QuotedFrontier.new()
		super(value, world)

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

	func turn(g, f: int) -> void:
		if not enabled:
			return
		var s = g.s
		var p = s.f[f]
		var ferry := 2 if s.beacon and s.t < g.open_at else 0
		var reserve := 4
		if g.timers[f] >= s.t + g.INCOME - s.t % g.INCOME:
			reserve = 2
		elif not p.settled and g.timers[f] - s.t >= g.INCOME / 2 and g.count(f) >= 3:
			# The only early exception allows a one-unit starter plot.
			reserve = clampi(mini(p.g, p.w - ferry) - 1, 2, 4)
		var quotes: int = g.frontier.quotes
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
		if s.jobs.size() != jobs or s.land_rev != rev or g.rng.state != state:
			errors += 1
		if n == s.claims.size():
			if p.g != g0 or p.w != w0 or p.u != u0:
				errors += 1
			return
		var order = s.claims.back()
		if s.t == last_time or s.t < 2 * g.INCOME or order.f != f or s.claims.size() != n + 1:
			errors += 1
		var q = g.frontier.quote
		if g.frontier.quotes != quotes + 1 or q.err or q.foreign or q.u < 1 or p.u != u0 - q.u or p.u < 2 or q.g != q.w or q.g <= 0:
			errors += 1
		if p.g < reserve or p.w < reserve + ferry or g0 - p.g != q.g or w0 - p.w != q.w:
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
	budget()
	gap()
	narrow_road()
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


func budget():
	var g = Game.new(SEED)
	for t in 55:
		g.tick([])
	var home: Vector2 = g.positions[g.capital(0)]
	var path := PackedVector2Array([home, home - Vector2(60, 0)])
	var q = g.frontier.preview(g, 0, path)
	if q.err or q.g < 1 or q.cells.is_empty():
		check(false, "civilian budget setup")
		return
	for foreign in [false, true]:
		var limit: int = q.g - 1
		if foreign:
			g.frontier.place(g.s, q.cells[0], 1)
			q = g.frontier.preview(g, 0, path)
			check(not q.err and q.foreign and q.u >= 1 and Array(q.cells).all(func(cell): return g.s.land[cell] == 0), "foreign cells excluded")
			limit = q.g
		var before = g.s.f[0].duplicate(true)
		check(not g.frontier.order(g, 0, path, PackedInt64Array(), limit), "reject civilian order")
		check(before == g.s.f[0] and g.s.claims.is_empty(), "no charge on rejection")
	check(g.claim(0, path), "ordinary player order unaffected")


func gap():
	# Purchase a C-shaped field against the capital, leaving a dry pocket.
	# Neither the pocket nor the resources are planted directly in game state.
	var g = TrackedGame.new(SEED)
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


func narrow_road():
	# Both roads out of the capital are developed. The first road on
	# each village's list leads home, hiding the thin 2–3 connection.
	var g := Game.new(SEED)
	g.s.beacon = false
	g.s.f[0].g = 40
	g.s.f[0].w = 40
	check(g.act(0, Game.SETTLE, 2) and g.act(0, Game.SETTLE, 3), "settle the two branches")
	for tick in 20:
		g.tick([])
	var home: Vector2 = g.positions[0]
	var a: Vector2 = g.positions[2]
	var b: Vector2 = g.positions[3]
	for path in [g.frontier.sector(home.lerp(b, .5)), g.frontier.sector(home.lerp(a, .5)), PackedVector2Array([a, b])]:
		check(g.claim(0, path), "prepare the three roads with paid patrols")
		for tick in 12:
			g.tick([])
	var mid := a.lerp(b, .5)
	var radius := 28.5
	var side := a.direction_to(b).orthogonal() * radius * .6
	var left: int = g.frontier.grid.index_of(mid + side)
	var right: int = g.frontier.grid.index_of(mid - side)
	check(not g.s.land[left] and not g.s.land[right], "both fields are open")
	var probe := Survey.new()
	var target := probe._target(g, 0, g.connected(0), 0, PI / 8., radius, 0, 0)
	if target != mid:
		check(false, "inspect the next road when the first is already wide")
		return
	var outline := probe._contour(g, 0, target, radius, PI / 8., 0)
	check(g.frontier.order(g, 0, outline, PackedInt64Array(), 10), "one ordinary patrol along the connector")
	for tick in 16:
		g.tick([])
	check(g.s.land[left] == 1 and g.s.land[right] == 1, "one order widened both sides")


func placed_town():
	var g = TrackedGame.new(SEED)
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
	check(result.outskirts > base.outskirts, "develop the outskirts")
	check(result.thin < base.thin, "widen the roads")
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
	var result := shape(g)
	result.outskirts = outskirts(g)
	result.towns = g.s.who.size() - g.s.who.count(-1) - int(g.s.who[g.BEACON] >= 0)
	result.per_town = result.cells / maxi(1, result.towns)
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


# Sample the dry ring beyond the town footprint. Count the actual owner's
# fields, including only land that has finished changing hands.
func outskirts(g) -> float:
	var grid = g.frontier.grid
	var radius := 32. if g.map_data.scale == 1 else 49.
	var owned := 0
	var total := 0
	for i in g.s.who.size():
		var f: int = g.s.who[i]
		if f < 0 or i == g.BEACON:
			continue
		for n in 48:
			var dir := Vector2.from_angle(TAU * n / 48.)
			for r in [1.2, 1.55, 1.9]:
				var idx: int = grid.index_of(g.positions[i] + dir * (radius * r))
				if idx >= 0 and grid.site(idx) >= 0:
					total += 1
					owned += int(g.s.land[idx] == f + 1)
	return snappedf(100. * owned / maxi(1, total), .01)


func shape(g) -> Dictionary:
	var land: PackedByteArray = g.s.land
	var grid = g.frontier.grid
	var width: int = grid.W
	var d := 7 if g.map_data.scale == 1 else 11
	var diagonal := roundi(d * .707)
	var offsets := PackedInt32Array([d, width * d, (width - 1) * diagonal, (width + 1) * diagonal])
	var thin := 0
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
		# Neutral dry land on opposite sides at two thirds of a town radius.
		# Do not count natural peninsulas or contested borders as narrow.
		if idx < width * d or idx >= land.size() - width * d or idx % width < d or idx % width >= width - d:
			continue
		for off in offsets:
			if land[idx + off] or land[idx - off]:
				continue
			if grid.site(idx + off) >= 0 and grid.site(idx - off) >= 0:
				thin += 1
				break
	return {
		"cells": cells,
		"edge_density": snappedf(100. * edges / cells, .01),
		"thin": snappedf(100. * thin / cells, .01)
	}
