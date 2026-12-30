extends "fleet_check.gd"
## Authoritative ordering, capacity and private production state in a real harbour.
const M = Game.Muster


func _initialize():
	var g = _bay()
	var p: Dictionary = g.s.f[0]
	g.s.t = 62
	g.s.next = 200
	p.gold = 50
	p.g = 20
	p.w = 35
	for kind in M.PLANTS.size():
		check(not g.act(0, Game.MUSTER, kind, M.ADD), "Missing facility")
	for kind in [W.BARRACKS, W.BATTERY]:
		g.s.works.append({"kind":kind, "f":0, "home":g.capital(0), "pos":g.positions[g.capital(0)], "start":0, "end":1})
	_dock(g, 0, W.SHIPYARD, 237, 37)
	g.fleet.tick(g)
	for bad in [[-1,0],[3,0],[0,-1],[0,4],[1,99]]:
		check(not g.act(0, Game.MUSTER, bad[0], bad[1]), "Invalid commands leave stock alone")
	for k in 3:
		check(g.act(0, Game.MUSTER, k), "Order a unit " + str(k))
		check(p.production[k].end == g.s.t + M.SECONDS[k], "Order timer " + str(k))
	check(p.gold == 42 and p.g == 18 and p.w == 25, "All three charged once")
	check(not g.act(0, Game.MUSTER, 2), "One extra berth per shipyard")
	check(g.act(0, Game.MUSTER, 1) and not g.act(0, Game.MUSTER, 1), "Stockroom for two artillery units")
	check(g.act(0, Game.MUSTER, 1, M.CANCEL) and p.gold == 42 and p.w == 25, "Cancel refunds only the last order")
	check(g.act(0, Game.MUSTER, 0) and g.act(0, Game.MUSTER, 0) and not g.act(0, Game.MUSTER, 0), "Three training orders")
	var initial: int = p.u
	for i in range(1,25):
		g.s.t += 1
		g.fleet.tick(g)
		M.tick(g, 0)
		check(p.u == initial + int(i / 8), "One squad per eight seconds")
		check(p.artillery == int(i >= 18), "Artillery delivered exactly once")
		check(g.fleet.extra_count(g,0) == int(i == 24), "Ship delivery time")
		check(M.valid(p.production) and g.fleet.valid(g.s.fleet, g, g.s.works), "Valid reconnect data")
	check(g.s.fleet.size() == 2, "Base vessel and paid warship")
	check(p.production[0].finished == g.s.t, "Completion for visible production effect")
	check(not g.act(0, Game.MUSTER, 0, M.CANCEL), "Delivered order cannot be refunded")
	check(g.act(0, Game.MUSTER, 1, M.AUTO_ON), "Opt in to continuous production")
	p.gold = 4
	M.tick(g, 0)
	check(p.gold == 4 and not p.production[1].quantity, "Replenishment leaves an emergency reserve")
	p.gold = 8
	M.tick(g, 0)
	check(p.gold == 5 and p.production[1].quantity == 1, "Replenishment resumes")
	check(g.act(0, Game.MUSTER, 1, M.AUTO_OFF), "Disable repeat")
	check(p.production[1].quantity == 1, "Current paid job preserved")
	g.s.works[1].f = 1
	M.tick(g, 0)
	check(not p.production[1].quantity and p.gold == 8, "Interrupted supply refunds the queue")
	check(not g.s.f[1].artillery and not g.s.f[1].production[1].quantity, "No queue transfer to a new owner")
	check(g.act(0, Game.MUSTER, 0), "Last paid squad")
	p.u = g.cap(0)
	g.s.t += 8
	M.tick(g, 0)
	check(p.u == g.cap(0) and p.production[0].quantity == 1, "No overflow at capacity")
	p.u -= 1
	M.tick(g, 0)
	check(p.u == g.cap(0) and not p.production[0].quantity, "Waiting squad takes the free place")
	check(not M.valid({}) and not M.valid([{}, {}, {}]), "Corrupt private data")
	_siege()
	print("Production: %d checks, %d failures" % [checks, errors])
	quit(int(errors > 0))


func _siege():
	var g := Game.new(143)
	var p = g.s.f[0]
	g.s.t = 64
	p.u = 9
	p.w = 50
	p.g = 50
	var target: int = g.adj[g.capital(0)].filter(func(i): return i != Game.BEACON)[0]
	g.s.who[target] = 1
	p.artillery = 1
	check(g.act(0, Game.TREATY, 1, g.treaties.WAR), "Declare war on the target owner")
	var order: Dictionary = g.rate(0, target, Game.ATTACK, Game.SIEGE)
	var terms := g.march_terms(target, order)
	check(not order.err and order.guns == M.SUPPORT and order.mobile == 1, "Mobile siege forecast")
	check(not g.rate(0, target, Game.ATTACK).has("mobile") and p.artillery == 1, "Normal march never commits artillery")
	p.artillery = 0
	check(not g.act(0, Game.ATTACK, target, Game.SIEGE, terms), "Changed forecast refused")
	p.artillery = 1
	check(g.act(0, Game.ATTACK, target, Game.SIEGE, terms), "Confirmed siege")
	check(p.artillery == 0 and g.job_at(target).power == order.power, "Spend once and honor the forecast")
	check(not g.act(0, Game.ATTACK, target, Game.SIEGE, terms) and p.artillery == 0, "Duplicate order refused")
