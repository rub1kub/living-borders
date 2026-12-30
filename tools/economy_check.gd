extends SceneTree
## Fixed 5:32 economy audit. Never reads a player save. Keep two countries
## alive, buy seven adjacent colonies over time and let residents work.
const Game = preload("res://game.gd")
const World = preload("res://maps/world.gd")
var failed := 0

func check(ok: bool, title: String):
	if not ok:
		failed += 1
		printerr("FAIL ", title)

func split_shipments():
	var rng := RandomNumberGenerator.new()
	rng.seed = 1229
	for k in 1000:
		var batch := {"gold": rng.randi_range(0, 135), "carry": [0,0,rng.randi_range(0, Game.Economy.UNIT - 1)], "civic": k % 8}
		var singles := batch.duplicate(true)
		var gross := rng.randi_range(1, 140)
		var limit := rng.randi_range(30, 70)
		var estimate := Game.Economy.amount(batch, 2, gross, limit)
		check(batch == singles, "preview is read-only")
		batch.gold += Game.Economy.amount(batch, 2, gross, limit, true)
		check(batch.gold == singles.gold + estimate, "preview matches credited shipment")
		for _n in gross:
			singles.gold += Game.Economy.amount(singles, 2, 1, limit, true)
		check(batch == singles, "splitting shipments must not affect stocks or science")
	var rich := {"gold": 865, "carry": [0,0,0], "civic": 0}
	check(Game.Economy.amount(rich, 2, 10000, 34) > 0, "no hidden hard cap on gold")


func milestones():
	var g = Game.new(3)
	var p = g.s.f[0]
	for k in 8:
		p.civic += 1
		check(Game.Chronicle.rate(g, 0) == 2 + int(k == 7), "eight small shipments produce a discovery")
		Game.Chronicle.advance(g, 0)
		check(p.civic == (k + 1) % 8, "save fractional discovery")
	p.era = 0
	for k in 32:
		p.tech = Game.Chronicle.threshold(p.era) - 1
		Game.Chronicle.advance(g, 0)
		check(p.era == k + 1 and p.tech == 1, "carry research past era " + str(k))
		check(Game.Chronicle.perk(p, "defense") == (k+1)/8, "benefit persists through cycles")


func changed_land():
	var g = Game.new(3)
	var p = g.s.f[0]
	var home: Vector2 = g.positions[g.capital(0)]
	var strip := PackedVector2Array([home + Vector2(23, 0), home + Vector2(52, 0)])
	g.s.t = 49
	var raw = g.frontier.preview(g, 0, strip)
	if raw.cells.is_empty():
		check(false, "start strip available")
		return
	var agreed = g.frontier.terms(raw)
	var money := Vector3i(p.g, p.w, p.u)
	var contested: int = raw.cells[-1]
	g.frontier.place(g.s, contested, 1)
	g.s.t = 50
	check(g.act(0, Game.TREATY, 1, g.treaties.WAR), "war declared while confirming the strip")
	var current = g.frontier.preview(g, 0, strip)
	check(not raw.err and not current.err and current.foreign and current.u == 1
		and contested not in current.cells and current.cells.size() < raw.cells.size(),
		"newly occupied parcel leaves the patrol order even during war")
	check(not g.claim(0, strip, agreed), "expired land price")
	check(money == Vector3i(p.g, p.w, p.u) and g.s.claims.is_empty(), "no mutation on rejection")
	check(g.claim(0, strip, g.frontier.terms(current)), "fresh price accepted")
	check(Vector3i(p.g, p.w, p.u) == money - Vector3i(current.g, current.w, current.u),
		"charge only for the accepted neutral land")
	for tick in current.time:
		g.tick([])
	check(p.u == money.z, "patrol returned after occupation")
	check(g.s.land[contested] == 2 and g.s.land[current.cells[0]] == 1, "enemy parcel stays occupied")


func surplus_reserve():
	var g = Game.new(3)
	g.s.who[3] = 0
	g.s.who[8] = 1
	g.s.t = 60
	var p = g.s.f[1]
	p.u = 10
	p.w = 30
	g.s.f[0].skills[2] = 6
	check(g.act(1, Game.TREATY, 0, g.treaties.WAR), "declare before using excess squads")
	var offer = g.rate(1, 3, Game.ATTACK)
	check(offer.err == "" and g.cap(1) < offer.u and offer.u < p.u and offer.siege == 0, "use excess squads from a lost barracks")
	check(offer.w >= 0 and g.act(1, Game.ATTACK, 3) and p.w == 30 - offer.w, "a march cannot generate timber")


func forecasts():
	for scenario in ["hire", "lean", "mine", "barter", "barter_hire", "full", "guilds", "tax", "bell", "academy", "watch", "shifts"]:
		var g = Game.new(1229)
		g.s.next = 1000
		var p: Dictionary = g.s.f[0]
		p.u = 3
		p.g = 10
		p.w = 12
		p.gold = 10
		var due := 15
		match scenario:
			"lean":
				p.g = 0
			"mine", "academy", "bell":
				var kind: int = {"mine": g.Works.MINE, "academy": g.Works.ACADEMY, "bell": g.Works.BARRACKS}[scenario]
				if kind != g.Works.MINE:
					due = 30
					g.s.t = due - g.Works.TIME[kind]
				var point: Vector2 = g.Works.suggest(g, 0, g.capital(0), kind)
				check(point.is_finite() and g.work(0, kind, point), scenario + " under construction")
			"barter", "barter_hire":
				p.era = 1
				p.charters = PackedByteArray([Game.Chronicle.BARTER])
				p.g = 3
				p.w = 18
				if scenario == "barter":
					p.u = g.cap(0)
			"full":
				p.u = g.cap(0)
				p.civic = 8
				p.gold = 60
				p.w = 80
			"guilds":
				p.tech = Game.Chronicle.threshold(0) - 1
				p.u = g.cap(0)
			"tax":
				p.era = 3
				p.tech = Game.Chronicle.threshold(3) - 1
			"watch":
				p.era = 2
				p.charters = PackedByteArray([0, Game.Chronicle.WATCH])
			"shifts":
				p.era = 5
				p.charters = PackedByteArray([0, 2, 4, 6, Game.Chronicle.SHIFTS])
				var point: Vector2 = g.Works.suggest(g, 0, g.capital(0), g.Works.BARRACKS)
				check(g.work(0, g.Works.BARRACKS, point), "barracks for a paid order")
				g.s.t = due - 1
				check(g.Muster.order(g, 0, 0, g.Muster.ADD), "squad queued before the collection")
		g.s.t = due - 1
		var before: Dictionary = g.s.duplicate(true)
		var bill: Dictionary = g.Economy.collect(g, 0, true)
		var research: Dictionary = g.Chronicle.forecast(g, 0)
		check(bill == g.Economy.collect(g, 0, true) and g.s == before, scenario + " read-only, repeatable forecast")
		match scenario:
			"hire": check(bill.hire == 2 and bill.net.x == 0, "income offsets paid hire")
			"lean": check(bill.net.x == 2 and not bill.full and not bill.hire, "too little food to hire")
			"mine": check(bill.net.z >= 4, "mine contributes on completion")
			"academy": check(research.academies == 1, "academy contributes on completion")
			"bell": check(bill.after_units == 5, "paid and free squads both counted")
			"barter", "barter_hire":
				check(bill.barter == 1 and bill.net.y == -1 and bill.net.x == 4 - bill.hire, "barter changes net stock")
			"full": check(bill.science == 1 and bill.kept.z == 0 and bill.full, "old and new surplus separated")
			"guilds": check(bill.hire == 2, "new era raises capacity in time for recruitment")
			"tax": check(bill.net.z == 2, "new era raises income on the same collection")
		g.tick([])
		check(g.s.t == due and Vector3i(p.g, p.w, p.gold) == bill.after and p.u == bill.after_units,
			scenario + " quote matches settlement")
		if scenario == "shifts":
			check(p.production[0].end == due + 2, "queue accelerated once, only on commit")
		check(g.cap(0) == bill.cap and g.Economy.capacity(g, 0) == bill.limits, scenario + " future limits")


func reserve_slots():
	# A barracks at the opening leaves one vacancy just before 01:00.
	# A queued order due then, or the free recruit otherwise, fills it.
	for orders in [0, 1, 2]:
		var g := Game.new(79)
		g.s.beacon = false
		var p: Dictionary = g.s.f[0]
		var point: Vector2 = g.Works.suggest(g, 0, g.capital(0), g.Works.BARRACKS)
		check(g.work(0, g.Works.BARRACKS, point), "opening barracks")
		var due := 30 if orders == 2 else 60
		for tick in due - maxi(1, Game.Muster.SECONDS[Game.Muster.SQUAD] * orders):
			g.tick([])
		for i in orders:
			check(g.act(0, Game.MUSTER, Game.Muster.SQUAD), "pay for a squad")
		if orders == 2:
			g.tick([]) # At 00:15 both paid arrivals (00:22 and 00:30) are known.
		var before: Dictionary = g.s.duplicate(true)
		var bill := Game.Economy.collect(g, 0, true)
		check(g.s == before, "forecast does not advance the queue")
		check(bill.full and bill.after_units == 8 and bill.queued == orders, "all prepaid arrivals counted")
		check(bill.free == int(orders != 1) and bill.hire == (2 if orders == 2 else 0),
			"prepaid, free, then paid only for a remaining slot")
		for tick in due - g.s.t:
			g.tick([])
		var line: Dictionary = p.production[Game.Muster.SQUAD]
		check(p.u == bill.after_units and not line.quantity and (not orders or line.finished == due),
			"prepaid squad delivered on time")


func _initialize():
	forecasts()
	reserve_slots()
	split_shipments()
	milestones()
	changed_land()
	surplus_reserve()
	var tiles = World.make_tiles("random", 1229, 56)
	var world = World.new()
	check(world.configure("random", 1229, "", tiles, [], 9, 8), "world")
	for n in [1,8]:
		var g = Game.new(12071, world)
		g.s.beacon = false
		var p = g.s.f[0]
		while g.s.t < 332:
			if g.s.t % 25 == 0 and g.count(0) < n:
				var candidates = g.reach(0)
				candidates.sort_custom(func(a,b): return g.positions[a].distance_squared_to(g.positions[g.capital(0)]) < g.positions[b].distance_squared_to(g.positions[g.capital(0)]))
				for i in candidates:
					if g.act(0, Game.SETTLE, i):
						break
			g.tick([])
			if g.s.t % 60 == 0 or g.s.t == 332:
				print("ECON ", [n, g.s.t, g.count(0), p.g, p.w, p.get("gold", 0), p.u, g.income(0)])
			check(mini(p.g,p.w) >= 0, "negative wallet")
			if g.s.winner >= 0:
				break
		check(g.count(0) == n, "all planned settlements can be afforded")
		check(p.g < 165 and p.w < 165, "a peaceful opener must not stockpile hundreds of either material")
		check(mini(p.g, p.w) >= 10, "still able to build")
		if n == 8:
			var pay = g.income(0)
			p.g = 3
			p.w = 3
			var lean = g.income(0)
			check(lean[0]+lean[1] > pay[0]+pay[1], "low stocks recover faster")
	print("Economy failures ", failed)
	quit(1 if failed else 0)
