extends SceneTree
## godot --headless --path prototype --script ../tools/empire_check.gd
const Game = preload("res://game.gd")
const Ages = preload("res://chronicle.gd")
const World = preload("res://maps/world.gd")
const SEED := 12071
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL empire: ", label)
	return ok


func initial(g, n: int, opening: int):
	check(g.seats == n and g.countries() == n, "%d live countries" % n)
	check(g.capital(-1) == -1 and g.capital(n) == -1, "reject invalid capital indices")
	check(g.s.f.size() == n and g.timers.size() == n and g.s.totals.size() == n, "per-seat arrays")
	check(g.s.area.size() == n and g.s.relations.size() == n * (n - 1) / 2, "land and diplomacy")
	check(g.open_at == opening and g.cumulative_at == opening + 120, "Beacon schedule")
	check(g.s.who[Game.BEACON] == -1 and g.s.villages[Game.BEACON].is_empty(), "neutral Beacon")
	for f in n:
		var city: int = g.capital(f)
		var cell: int = g.frontier.grid.index_of(g.map_data.sites[city])
		check(g.connected(f) == [city] and g.count(f) == 1, "one capital for seat %d" % f)
		check(g.s.land[cell] == f + 1 and g.s.villages[city].n == 13, "capital territory %d" % f)
	var keys := {}
	for pair in g.map_data.edges:
		var key = g.edge(pair[0], pair[1])
		if keys.has(key) or key != World.edge(pair[1], pair[0]):
			check(false, "road key collision %s" % [pair])
			break
		keys[key] = true
	check(keys.size() == g.map_data.edges.size(), "all road IDs distinct")
	if n > 2:
		var f := n - 1
		check(g.act(f, Game.TREATY, 0, 0) and g.act(0, Game.TREATY, f, 4), "last seat truce")
		check(g.peace(f, 0) and g.s.log[0][2] == [g.capital(0), g.capital(f)], "truce named capitals")
	else:
		check(not g.act(1, Game.TREATY, 0, 0), "no treaties during final duel")


func development(g):
	var home: int = g.capital(0)
	var p: Dictionary = g.s.f[0]
	var info := Ages.forecast(g, 0)
	check(info.eta == 120 and info.next_in == 15 and info.steady == 2, "Opening research pace")
	check(info.towns == 0 and info.target == 1, "Only towns outside the capital count towards the next bonus")
	g.s.t = 14
	p.civic = 32
	var original := p.duplicate(true)
	info = Ages.forecast(g, 0)
	check(info.eta == 91 and info.gain == 4 and info.surplus == 2 and info.next_in == 1,
		"Partial collection interval and one-time research from surplus")
	check(p == original, "Forecast consumes no surplus")
	g.tick([])
	check(p.tech == 4 and p.civic == 0 and Ages.forecast(g, 0).eta == 90, "Next tick matches preview")
	var academy := {"f": 0, "home": home, "kind": g.Works.ACADEMY, "pos": g.positions[home], "end": g.s.t + 1}
	g.s.works.append(academy)
	check(Ages.rate(g, 0) == 2, "Unfinished academy grants nothing")
	academy.end = g.s.t
	check(Ages.rate(g, 0) == 3 and Ages.forecast(g, 0).eta == 60, "Supplied academy accelerates each collection")
	academy.home = -1
	check(Ages.rate(g, 0) == 2, "Disconnected academy grants nothing")
	g.s.works.clear()
	var site := -1
	for i in g.adj[home]:
		if i != g.BEACON and g.s.who[i] == -1:
			site = i
			break
	if not check(site >= 0, "Neighbour for linked-town preview"):
		return
	g.s.who[site] = 0
	info = Ages.forecast(g, 0)
	check(info.towns == 1 and info.target == 4 and info.urban == 1, "Next town target follows diminishing returns")
	g.s.who[site] = 1
	g.s.t = 60
	for branch in [0, 0, 1, 2]:
		p.gold = Ages.cost(p, branch) - 1
		var preview := Ages.training(g, 0, branch)
		check(preview.shortfall == 1 and not g.act(0, g.TRAIN, branch), "Insufficient gold for %d" % branch)
		p.gold += 1
		check(g.act(0, g.TRAIN, branch) and p.gold == 0, "Exact training price %d" % preview.price)
		match branch:
			0:
				check(preview.after == g.cap(0) and preview.next_recruits == g.recruits(0)
					and preview.next_recruits == p.skills[0] / 2, "Reserve and free recruitment")
			1:
				check(preview.after == 3 + g.rate(0, site, g.ATTACK).extra, "Attack example matches a new order")
			2:
				check(preview.price == 7 and preview.after == g.defence(home), "Shared price increase and capital defence")
	var bonuses := ["supply", "fort", "trade", "gold", "siege", "navy", "attack", "defense"]
	for phase in 16:
		p.tech = Ages.threshold(p.era) - 1
		var bonus: String = bonuses[phase % bonuses.size()]
		var previous: int = g.perk(0, bonus)
		check(Ages.forecast(g, 0).eta == g.INCOME, "Next collection triggers era %d" % (phase + 1))
		Ages.advance(g, 0)
		check(p.era == phase + 1 and p.tech == 1 and g.perk(0, bonus) == previous + 1, "Era gain " + bonus)
	g.s.winner = 0
	check(not Ages.training(g, 0, 0).available, "No upgrade after victory")


func high_index(g):
	# Build a path made of ordinary unoccupied sites, then settle the last
	# village with a real order issued by the last country.
	var f: int = g.seats - 1
	var home: int = g.capital(f)
	var queue := [home]
	var source := {}
	var cursor := 0
	var target := -1
	while cursor < queue.size():
		var via = queue[cursor]
		cursor += 1
		for i in g.adj[via]:
			if i == Game.BEACON or g.s.who[i] >= 0 or source.has(i):
				continue
			source[i] = via
			queue.append(i)
			if via != home and i > target:
				target = i
	if not check(target > 255, "ordinary village above byte range"):
		return
	check(not g.title(target).is_empty(), "translated extended place name")
	var initial_owners: Array = g.s.who.duplicate()
	check(target not in g.reach(f), "target initially beyond reach")
	var step = source[target]
	while step != home:
		g.s.who[step] = f
		step = source[step]
	check(target in g.reach(f) and source[target] in g.connected(f), "direct edit invalidates paths")
	var linked = g.s
	var snapshot: Dictionary = g.s.duplicate()
	snapshot.who = initial_owners
	g.s = snapshot
	check(g.connected(f) == [home] and target not in g.reach(f), "same-tick snapshot invalidates paths")
	g.s = linked
	if not check(g.act(f, Game.SETTLE, target), "settle village %d" % target):
		return
	var arrival: int = g.job_at(target).end
	for t in arrival - g.s.t:
		g.tick([])
	var cell: int = g.frontier.grid.index_of(g.map_data.sites[target])
	check(g.s.who[target] == f and g.s.land[cell] == f + 1, "last seat owns village and land")
	g.s.f[f].w = 10
	check(g.act(f, Game.BUILD, target, 2), "build in village %d" % target)
	for t in 9:
		g.tick([])
	check(g.s.build[target] == 2 and g.s.villages[target].born == arrival, "building and household")
	var destination: int = source[target]
	g.s.who[destination] = -1
	g.s.f[f].move = 1
	check(g.act(f, Game.MOVE, destination, target), "move a high index village")
	for t in 12:
		g.tick([])
	check(g.s.who[target] < 0 and g.s.villages[destination].origin == target, "household survived")


func final_duel(g):
	# Give the last player a route to the last opposing capital.
	var f: int = g.seats - 1
	var target: int = g.capital(0)
	g.s.who.fill(f)
	g.s.who[Game.BEACON] = -1
	g.s.who[target] = 0
	g.s.f[f].u = 8
	g.s.t = g.open_at - 1
	check(not g.act(f, Game.ATTACK, Game.BEACON), "Beacon closed before map-specific opening")
	g.tick([])
	check(g.rate(f, Game.BEACON, Game.ATTACK).err.is_empty(), "Beacon opens on schedule")
	# Model an existing holder at the boundary. Banked time must accrue to
	# the correct seat even if the lobby is larger than four countries.
	g.s.t = g.cumulative_at - 2
	g.s.who[Game.BEACON] = f
	g.s.held = 10
	g.tick([])
	check(g.s.totals[f] == 0, "time not banked before cumulative phase")
	g.tick([])
	check(g.s.totals[f] == 12 and g.s.held == 12, "last country banks its own time")
	# A one-point lead is no longer enough against default auto-defence.
	check(g.act(f, Game.TREATY, 0, g.treaties.WAR), "last seat declares before siege")
	if not check(g.act(f, Game.ATTACK, target, 2), "last seat sends a reinforced attack"):
		return
	var finish: int = g.job_at(target).end
	check(finish - g.s.t >= 25, "capital gets a full warning before arrival")
	while g.s.t < finish and g.s.winner < 0:
		g.tick([])
	check(g.s.winner == f and g.s.reason == "event.last_capital", "last seat can win by conquest")


func simulate(world):
	var g = Game.new(SEED, world)
	var bots := range(g.seats)
	var started := Time.get_ticks_msec()
	var reached := -1
	var limit: int = g.cumulative_at + 1200
	while g.s.t < limit and g.s.winner < 0:
		g.tick(bots)
		if reached < 0 and g.s.who[Game.BEACON] >= 0:
			reached = g.s.t
	check(g.planner.styles.size() == g.seats, "styles for all seats")
	check(g.s.winner in bots and g.alive(g.s.winner), "match finishes with a living winner")
	print(
		"Seats ",
		g.seats,
		" sites ",
		g.s.who.size(),
		" first Beacon ",
		reached,
		" finish ",
		g.s.t,
		" winner ",
		g.s.winner,
		" ",
		g.s.reason,
		" elapsed ms ",
		Time.get_ticks_msec() - started
	)


func _initialize():
	var tiles := World.make_tiles("random", SEED, 55)
	for item in [[2, 1, 210], [5, 3, 210], [8, 6, 330], [16, 9, 450]]:
		var n: int = item[0]
		var world = World.new(2) if n == 2 else World.new()
		if n > 2 and not check(world.configure("random", SEED, "", tiles, [], item[1], n), "map %d" % n):
			continue
		initial(Game.new(SEED, world), n, item[2])
		if n == 2:
			development(Game.new(SEED, world))
		if n == 16:
			check(world.sites.size() == 541, "540 settlements plus Beacon")
			high_index(Game.new(SEED, world))
		final_duel(Game.new(SEED, world))
		simulate(world)
	print("Empire: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
