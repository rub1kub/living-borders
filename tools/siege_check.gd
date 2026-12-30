extends SceneTree
## godot --headless --path prototype --script ../tools/siege_check.gd -- --silent
## Routes and timber are fixtures. All sieges, fort projects, upgrades and
## militia orders go through the same rules as a player or the host.
const Game = preload("res://game.gd")
const W = Game.Works
const NORTH := Vector2(169, 114)
const SOUTH := Vector2(191, 174)
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL siege: ", label)
	return ok


func arena():
	var g = Game.new(123)
	g.s.t = 60
	g.s.next = 180
	g.s.who[2] = 0
	for i in [8, 7, 3]:
		g.s.who[i] = 1
	for seat in g.seats:
		g.s.f[seat].u = g.cap(seat)
		g.s.f[seat].w = 48
	check(g.act(1, Game.TREATY, 0, g.treaties.WAR), "declare before the siege")
	return g


func advance(g, until: int):
	for _i in range(g.s.t, until):
		g.tick([])


func budget(g) -> Vector3i:
	var p = g.s.f[0]
	return Vector3i(p.g, p.w, p.u)


func standing_orders():
	var g = arena()
	check(g.s.f.all(func(p): return p.guard), "auto militia enabled for every player")
	g.s.f[0].u = 2
	check(g.act(1, Game.ATTACK, 2), "first threat to village")
	g.tick([])
	check(g.act(1, Game.ATTACK, 0), "later threat to capital")
	var plan = g.guard_plan([], 0)
	check(plan.size() == 1 and plan.has(0) and not plan.has(2), "preview never promises the same reserve twice")
	g.tick([])
	check(budget(g).z == 2, "hold the last pair for the newly threatened capital")
	g.tick([])
	check(
		(
			g.job_at(0).get("militia", false)
			and not g.job_at(2).get("militia", false)
			and budget(g).z == 0
			and g.s.log.count([63, "event.militia", [0]]) == 1
		),
		"only the capital spends the last two squads"
	)
	advance(g, 86)
	check(g.s.who[2] == 1 and g.alive(0) and not g.s.jobs, "capital saved while village falls")
	g = arena()
	var before := budget(g)
	check(g.act(0, Game.GUARD, 0, 0) and g.act(1, Game.ATTACK, 0), "manual mode during siege")
	advance(g, 68)
	check(before == budget(g) and not g.job_at(0).get("militia", false), "no automatic charge")
	check(g.act(0, Game.MILITIA, 0) and not g.act(0, Game.MILITIA, 0), "manual order paid once")
	check(g.act(0, Game.GUARD, 0, 1) and not g.act(0, Game.GUARD, 0, 2), "resume automation")
	advance(g, 74)
	check(
		before - budget(g) == Vector3i(0, 0, 2)
		and g.s.log == [[68, "event.militia", [0]], [60, "event.war", [g.capital(1), g.capital(0)]]],
		"no duplicate orders"
	)
	g = arena()
	check(g.act(1, Game.ATTACK, 0, 2), "overwhelming assault")
	before = budget(g)
	advance(g, 72)
	check(
		not g.job_at(0).get("militia", false) and budget(g) == before, "avoid futile mobilisation"
	)
	check(
		not g.act(0, Game.MILITIA, 0) and budget(g) == before,
		"stale manual order cannot spend squads on an unwinnable assault"
	)
	check(g.work(0, W.FORT, NORTH), "fort ordered while under attack")
	g.tick([])
	check(
		g.job_at(0).get("militia", false) and before.z - budget(g).z == 2,
		"reconsider when a pending fort makes militia decisive"
	)
	advance(g, 89)
	check(g.alive(0), "combined defence saved the capital")


func fort_area():
	var g = arena()
	check(
		(
			W.covers(g, g.positions[0] + Vector2(84, 0), 0)
			and not W.covers(g, g.positions[0] + Vector2(84.1, 0), 0)
			and W.covers(g, g.positions[0] + Vector2(105, 0), 0, 2)
			and not W.covers(g, g.positions[0] + Vector2(105.1, 0), 0, 2)
		),
		"boundary included at both levels"
	)
	for scale in [3, 6, 9]:
		var world := {"map_data": {"scale": scale}}
		check(
			W.fort_radius(world) == 132. and W.fort_radius(world, 2) == 165., "large world radius"
		)
	if not check(g.work(0, W.FORT, SOUTH), "first fort"):
		return
	var b = g.s.works[0]
	check(not W.upgrade(g, 0, 0) and not W.defended(g, 0), "unfinished fort is inactive")
	advance(g, b.end)
	check(W.fort_bonus(g, 0) == 2 and not W.defended(g, 2), "second town outside initial range")
	check(
		not W.upgrade(g, 1, 0) and not W.upgrade(g, 0, -1) and not W.upgrade(g, 0, 1),
		"foreign and invalid upgrade orders rejected"
	)
	g.s.f[0].w = 8
	check(not W.upgrade(g, 0, 0) and budget(g).y == 8, "insufficient timber")
	g.s.f[0].w = 40
	var before := budget(g)
	var q = W.upgrade_quote(g, 0, 0)
	if not check(not q.err and q.w == 9 and q.time == 12 and W.upgrade(g, 0, 0), "upgrade quote"):
		return
	check(
		(
			b.upgrade_end == g.s.t + 12
			and not W.upgrade(g, 0, 0)
			and before - budget(g) == Vector3i(0, 9, 0)
		),
		"one upgrade, one payment"
	)
	advance(g, b.upgrade_end - 1)
	check(
		(
			W.level(g, b) == 1
			and W.fort_bonus(g, 0) == 2
			and W.fort_bonus(g, 2) == 0
			and W.fort_bonus(g, 2, b.upgrade_end) == 3
		),
		"old protection while upgrading"
	)
	g.tick([])
	check(
		(
			W.level(g, b) == 2
			and W.fort_bonus(g, 0) == 3
			and W.fort_bonus(g, 2) == 3
			and W.upgrade_quote(g, 0, 0).level == 3
		),
		"upgraded radius reaches another town"
	)
	check(g.work(0, W.FORT, NORTH) and not g.work(0, W.FORT, NORTH), "overlap without co-location")
	advance(g, g.s.t + W.TIME[W.FORT])
	g.s.works.reverse()
	check(
		W.fort_bonus(g, 0) == 3 and W.fort_bonus(g, 2) == 3 and W.active(g, 2, W.FORT),
		"strongest covering fort wins independently of order"
	)
	g.frontier.place(g.s, g.frontier.grid.index_of(b.pos), -1)
	g.tick([])
	check(W.fort_bonus(g, 2) == 2 and W.fort_bonus(g, 0) == 2, "lost land disables stronger fort")
	g.s.who[2] = 1
	check(not W.defended(g, 2) and not W.defended(g, Game.BEACON), "own towns only")


func walls():
	var g = Game.new(9)
	var grid = g.frontier.grid
	var a := Vector2(136.5, 148.5)
	var b := Vector2(310.5, 148.5)
	g.s.f[0].w = 50
	for x in range(136, 351, 3):
		g.frontier.place(g.s, grid.index_of(Vector2(x, a.y)), 0)
	check(
		(
			W.can_link(g, 0, a, b)
			and W.can_link(g, 0, b, a)
			and not W.can_link(g, 1, a, b)
			and not W.can_link(g, 0, a, Vector2.INF)
		),
		"continuous owned land in both directions"
	)
	check(
		g.work(0, W.FORT, a) and not g.work(0, W.FORT, b),
		"empty radius needs a finished connection"
	)
	advance(g, 10)
	check(not g.work(0, W.FORT, b) and W.upgrade(g, 0, 0), "both radii must intersect")
	advance(g, 22)
	var cut: int = grid.index_of(Vector2(268, a.y))
	for owner in [-1, 1]:
		g.frontier.place(g.s, cut, owner)
		check(
			not W.can_link(g, 0, a, b) and not W.can_link(g, 0, b, a) and not g.work(0, W.FORT, b),
			"single missing or hostile cell blocks wall"
		)
	g.frontier.place(g.s, cut, 0)
	check(g.work(0, W.FORT, b), "larger radius allows wall extension")
	advance(g, 32)
	check(
		W.quote(g, 0, W.FORT, Vector2(349.5, a.y)).err == Game.L.t("plot.far"),
		"wall does not bypass town supply distance"
	)
	var p := Vector2(157.5, 139.5)
	var q := Vector2(187.5, 169.5)
	check(W.can_link(g, 0, p, q), "diagonal on owned land")
	g.frontier.place(g.s, grid.index_of(p) + 1, 1)
	check(not W.can_link(g, 0, p, q) and not W.can_link(g, 0, q, p), "no diagonal corner shortcut")
	# The two shorelines are ours. Keep the water in the channel untouched.
	for y in range(148, 353, 3):
		var site: int = grid.index_of(Vector2(169, y))
		if grid.site(site) >= 0:
			g.frontier.place(g.s, site, 0)
	check(
		(
			g.s.land[grid.index_of(Vector2(169, 349))] == 1
			and not W.can_link(g, 0, Vector2(169, 148), Vector2(169, 349))
		),
		"no wall across a channel"
	)


func timing(upgrade: bool, delay: int):
	var g = arena()
	if upgrade:
		check(g.work(0, W.FORT, NORTH), "existing fort before siege")
		advance(g, 70)
	# The extra squad against a new fort creates an exact tie. Against an
	# existing fort the normal attack needs only one extra point to be stopped.
	g.act(0, Game.GUARD, 0, 0)
	var extra := 0 if upgrade else 1
	if not check(g.act(1, Game.ATTACK, 0, extra), "attack before project starts"):
		return
	var job = g.job_at(0)
	advance(g, job.end - (W.UPGRADE_TIME if upgrade else W.TIME[W.FORT]) + delay)
	if not check(
		W.upgrade(g, 0, 0) if upgrade else g.work(0, W.FORT, NORTH), "start timed project"
	):
		return
	var predicted = g.forecast(0, job.power, job.end)
	var on_time := delay <= 0
	check(
		(
			predicted.fort_due == on_time
			and predicted.wins != on_time
			and predicted.gap == job.power - predicted.defence
			and predicted.militia != on_time
		),
		"forecast includes projects completed on the last tick"
	)
	# The same public state is sufficient after the network hides reserves.
	var guest = Game.new(0, g.map_data)
	guest.s = g.s.duplicate(true)
	guest.s.f[0].erase("guard")
	guest.s.f[0].u = 0
	check(guest.forecast(0, job.power, job.end) == predicted, "no private state in battle forecast")
	if on_time:
		g.act(0, Game.GUARD, 0, 1)
		var before := budget(g)
		check(
			not g.act(0, Game.MILITIA, 0) and budget(g) == before,
			"a delayed manual order cannot duplicate an adequate defence"
		)
	advance(g, job.end - 1)
	check(not job.get("militia", false) and g.alive(0), "no duplicate defence before resolution")
	g.tick([])
	check(g.alive(0) == on_time and not g.job_at(0), "forecast matches final outcome")
	if on_time:
		check(g.defence(0) == predicted.defence and predicted.gap == 0, "defender wins exact tie")
	else:
		check(g.s.defeats[0].defence == predicted.defence, "late fort cannot change recorded loss")


func bot_upgrade(wealthy: bool):
	var g = arena()
	check(g.work(0, W.FORT, NORTH), "bot takes over a fortified town")
	advance(g, 70)
	g.timers[0] = 300
	g.s.f[0].u = 0
	g.s.f[0].g = 30
	g.s.f[0].w = 40 if wealthy else 0
	if not check(g.act(1, Game.ATTACK, 0), "bot faces siege with no available militia"):
		return
	var job = g.job_at(0)
	var b = g.s.works[0]
	var deadline: int = job.end - W.UPGRADE_TIME
	while g.s.t < deadline and not b.get("upgrade_end", 0):
		var wood: int = g.s.f[0].w
		g.tick([0])
		if b.get("upgrade_end", 0):
			check(wood - g.s.f[0].w == W.UPGRADE_COST, "bot pays full cost from its own treasury")
	if not wealthy:
		check(not b.get("upgrade_end", 0), "bot preserves its timber reserve")
		return
	check(
		(
			b.get("upgrade_end", 0) > 0
			and b.upgrade_end <= job.end
			and not g.forecast(0, job.power, job.end).wins
		),
		"timely upgrade turns a losing defence into a hold"
	)
	while g.s.t < job.end:
		g.tick([0])
	check(
		g.alive(0) and not job.get("militia", false), "upgrade saved the capital without a call-up"
	)


func _initialize():
	standing_orders()
	fort_area()
	walls()
	bot_upgrade(true)
	bot_upgrade(false)
	for upgrade in [false, true]:
		for delay in [-1, 0, 1]:
			timing(upgrade, delay)
	print("Sieges: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
