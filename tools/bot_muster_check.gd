extends "fleet_check.gd"
## godot --headless --path prototype --script ../tools/bot_muster_check.gd
## -- --matches runs full games. Add --compare for the same seeds with manual orders disabled.
const AI = preload("res://bots.gd")
const M = Game.Muster


class Council:
	extends AI
	var enabled := true
	var elapsed := 0

	func _muster(g, f: int, style: int):
		if enabled:
			var start := Time.get_ticks_usec()
			super._muster(g, f, style)
			elapsed += Time.get_ticks_usec() - start


class Audit:
	extends Game
	var orders := Vector3i.ZERO
	var delivered := Vector3i.ZERO
	var committed := 0
	var upgrades := 0
	var lowest := Vector3i(9999, 9999, 9999)
	var spent := Vector3i.ZERO
	var invalid := 0

	func stock(f: int) -> Vector3i:
		var p = s.f[f]
		return Vector3i(p.g, p.w, p.gold)

	func act(f, kind, i, opt = 0, terms := PackedInt64Array()):
		if kind != MUSTER:
			var guns: int = s.f[f].artillery
			var ok = super.act(f, kind, i, opt, terms)
			committed += guns - s.f[f].artillery
			upgrades += int(kind == TRAIN and ok)
			return ok
		var before := stock(f)
		var line = s.f[f].production[i]
		if opt != M.ADD or line.quantity or line.repeat:
			invalid += 1
		if not super.act(f, kind, i, opt, terms):
			invalid += 1
			return false
		var after := stock(f)
		if (before - after != Vector3i(M.FOOD[i], M.WOOD[i], M.GOLD[i])
				or line.quantity != 1 or line.end != s.t + M.SECONDS[i] or line.repeat
				or after.x < AI.FOOD_RESERVE or after.y < AI.WOOD_RESERVE or after.z < AI.GOLD_RESERVE):
			invalid += 1
		orders[i] += 1
		spent += before - after
		lowest = lowest.min(after)
		return true


func camp():
	var g = Game.new(97)
	var p = g.s.f[0]
	g.s.beacon = false
	g.s.next = 500
	p.g = 30
	p.w = 50
	p.gold = 30
	for kind in [W.BARRACKS, W.BATTERY]:
		var point = W.suggest(g, 0, g.capital(0), kind)
		check(point.is_finite() and g.work(0, kind, point), "build a supplied facility")
	g.s.t = 181
	g.planner._setup(g)
	return g


func reserves():
	var g = camp()
	var p = g.s.f[0]
	p.g = 9
	p.gold = 3
	p.w = 10
	g.planner._muster(g, 0, AI.WARDEN)
	check(p.g == 9 and p.gold == 3, "keep food for settlement and defence")
	p.g = 10
	g.s.t = 187
	g.planner._muster(g, 0, AI.WARDEN)
	check(not p.production[M.SQUAD].quantity, "income before delivery covers the shortage")
	g.s.t = 196
	g.planner._muster(g, 0, AI.WARDEN)
	check(p.production[M.SQUAD].quantity == 1 and p.g == 8 and p.gold == 2, "order one squad")
	p.g = 30
	p.gold = 30
	g.planner._muster(g, 0, AI.WARDEN)
	check(p.production[M.SQUAD].quantity == 1 and p.gold == 30, "do not stack paid orders")
	for i in M.SECONDS[M.SQUAD]:
		g.tick([])
	check(p.u == 4 and not p.production[M.SQUAD].quantity, "paid squad delivered on time")


func sieges():
	for style in [AI.PIONEER, AI.WARDEN]:
		var g = camp()
		var p = g.s.f[0]
		p.u = 5
		g.s.build[5] = 3
		g.s.who[8] = 0
		g.planner._muster(g, 0, style)
		check(not p.production[M.ARTILLERY].quantity, "a disconnected road cannot supply a siege")
		g.s.who[3] = 0
		g.s.truce[g.edge(0, 1)] = 300
		g.planner._muster(g, 0, style)
		check(not p.production[M.ARTILLERY].quantity, "respect truce")
		g.s.truce.clear()
		# The graph still has a direct road, but it now crosses a third border.
		var cell: int = g.frontier.grid.index_of(g.positions[8].lerp(g.positions[5], 0.5))
		var towns = g.connected(0)
		g.frontier.place(g.s, cell, 2)
		g.planner._muster(g, 0, style)
		check(g.route(0, 5) < 0 and g.planner._nearest(g, 0, towns, 5) > 1
			and p.production == M.create(), "a blocked approach is not a front")
		g.frontier.place(g.s, cell, -1)
		check(g.planner._nearest(g, 0, towns, 5) == 1, "an open road restores the approach")
		g.planner._muster(g, 0, style)
		if style == AI.WARDEN:
			check(p.production[M.SQUAD].quantity == 1, "warden first replenishes defenders")
			continue
		check(p.production[M.ARTILLERY].quantity == 1, "pioneer prepares for the fortified capital")
		for i in M.SECONDS[M.ARTILLERY]:
			g.tick([])
		check(p.artillery == 1, "artillery delivered")
		p.u = g.cap(0)
		g.planner._plan(g, 0, style, g.planner._memory[0])
		check(g.job_at(5).get("opt", -1) == Game.SIEGE and p.artillery == 0, "spend artillery on a siege")


func support():
	var g = _bay()
	var p = g.s.f[0]
	p.gold = 6
	p.g = 8
	p.w = 16
	g.s.t = 60
	_dock(g, 0, W.SHIPYARD, 237, 37)
	g.fleet.tick(g)
	g.planner._muster(g, 0, AI.PILOT)
	check(p.gold == 6, "no second ship on a quiet shore")
	_dock(g, 1, W.SHIPYARD, 237, 43)
	g.s.t += 2
	g.fleet.tick(g)
	check(g.s.fleet[0].hp == g.s.fleet[0].hull, "neutral ships do not trigger a battle")
	check(g.act(0, g.TREATY, 1, g.treaties.WAR), "war declared before naval contact")
	g.s.t += 2
	g.fleet.tick(g)
	check(g.s.fleet[0].hp < g.s.fleet[0].hull, "opposing ships in contact")
	g.planner._muster(g, 0, AI.PILOT)
	check(p.production[M.SHIP].quantity == 1 and p.w == 10 and p.gold == 2, "pay for a second hull")
	for i in M.SECONDS[M.SHIP]:
		g.tick([])
	check(g.fleet.extra_count(g, 0) == 1, "one paid hull launched")


func mixed_seats(squads: int, expected: int):
	var a = camp()
	var b = camp()
	b.s.f[1].u = 0
	b.s.f[1].artillery = 2
	b.s.f[1].gold = 100
	for g in [a, b]:
		g.s.t = 198
		g.s.who[3] = 0
		g.s.who[8] = 0
		g.s.build[5] = 3
		g.s.f[0].u = squads
		g.planner.styles[0] = AI.PIONEER
		g.timers[0] = 300
		for i in 6:
			g.tick([0])
		for f in [1, 2, 3]:
			check(g.s.f[f].production == M.create(), "do not order for a human seat")
	# A patrol leaves on tick 200 before the production decision at 204.
	check(a.s.claims.size() == 1 and a.s.f[0].u == squads - 1, "Account for the patrol in the field")
	check(a.s.f[0].production[expected].quantity == 1, "Replenish four squads or prepare a siege with five")
	check(a.s.f[0] == b.s.f[0], "identical orders despite different private enemy stocks")


func simulate(world, seed_value: int, beacon: bool, enabled: bool):
	var g = Audit.new(seed_value, world)
	g.planner = Council.new()
	g.planner.enabled = enabled
	g.s.beacon = beacon
	var bots := range(g.seats)
	var opening := Vector3i.ZERO
	var start := Time.get_ticks_msec()
	while g.s.winner < 0 and g.s.t < 3600:
		g.tick(bots)
		if g.s.t == 300:
			opening = Vector3i(g.s.works.size(), g.upgrades, g.spent.z)
		for p in g.s.f:
			for k in M.PLANTS.size():
				if p.production[k].get("finished", -1) == g.s.t:
					g.delivered[k] += 1
	print("MUSTER ", world.kind, "/", g.seats, " seed=", seed_value, " beacon=", beacon,
		" enabled=", enabled, " t=", g.s.t, " winner=", g.s.winner, " orders=", g.orders,
		" ready=", g.delivered, " guns_used=", g.committed, " paid=", g.spent,
		" min=", g.lowest if g.orders != Vector3i.ZERO else null,
		" works_upgrades_gold_at_300=", opening, " ms=", Time.get_ticks_msec() - start,
		" muster_us=", g.planner.elapsed, " ", g.s.reason)
	check(g.s.winner >= 0 and g.alive(g.s.winner), "finish within test budget")
	check(g.invalid == 0 and g.committed <= g.delivered.y, "valid prices, queues and reserves")
	if not enabled:
		check(g.orders == Vector3i.ZERO, "control group")
	return g.orders


func _initialize():
	reserves()
	sieges()
	support()
	mixed_seats(5, M.SQUAD)
	mixed_seats(6, M.ARTILLERY)
	var args := OS.get_cmdline_user_args()
	if "--matches" in args:
		var total := Vector3i.ZERO
		for spec in [["random", 8, 12071, false], ["islands", 16, 623, false],
				["islands", 16, 1229, false], ["islands", 8, 12071, false],
				["wall", 8, 12071, false], ["random", 8, 12071, true]]:
			var world := World.new()
			var tiles := World.make_tiles(spec[0], spec[2], 55)
			if not check(world.configure(spec[0], spec[2], "", tiles, [], 9, spec[1]), "world"):
				continue
			if "--compare" in args:
				simulate(world, spec[2], spec[3], false)
			total += simulate(world, spec[2], spec[3], true)
		check(total.x > 0 and total.y > 0 and total.z > 0, "all production lines used")
	print("Bot muster: %d checks, %d failures" % [checks, errors])
	quit(int(errors > 0))
