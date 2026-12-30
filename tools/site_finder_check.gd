extends SceneTree
## godot --headless --path prototype --script ../tools/site_finder_check.gd -- --silent
const Finder = preload("res://ui/site_finder.gd")
const Game = preload("res://game.gd")
const World = preload("res://maps/world.gd")
const W = Game.Works
const SEED := 12071
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL site finder: ", label)
	return ok


func claim(g, pos: Vector2, radius: float, f := 0):
	for idx in g.frontier.grid.disc(pos, radius):
		g.frontier.place(g.s, idx, f)


func timed(g, kind: int, origin: Vector2, label: String, repeats := 4) -> Vector2:
	var peak := 0
	var elapsed := 0
	var first := Vector2.INF
	for n in repeats:
		var start := Time.get_ticks_usec()
		var point := Finder.find(g, 0, kind, origin)
		var micros := Time.get_ticks_usec() - start
		peak = maxi(peak, micros)
		elapsed += micros
		if n == 0:
			first = point
		else:
			check(first == point, "Repeatable " + label)
	print(label, " avg ", elapsed / repeats, " us, max ", peak, " us, point ", first)
	return first


func classic():
	var g := Game.new(SEED)
	var p: Dictionary = g.s.f[0]
	var home := g.capital(0)
	var center: Vector2 = g.positions[home]
	claim(g, center, 107.)
	p.w = 0
	p.gold = 0
	timed(g, W.HARBOR, center, "Classic harbor")
	var original := g.s.duplicate(true)
	for kind in range(W.MILL, W.GRANARY + 1):
		var point := Finder.find(g, 0, kind, center)
		var label: String = W.NAMES[kind]
		if not check(point.is_finite(), "Found " + label + " without materials"):
			continue
		var q := W.quote(g, 0, kind, point)
		check(q.get("site_ok", false) and not q.err.is_empty() and q.a == home, label + " is affordable only later")
		if kind in [W.HARBOR, W.SHIPYARD]:
			check(W.water(g, q.launch), label + " valid launch")
		if kind == W.FORT:
			check(W.covers(g, point, home), "Fort covers the selected town")
	check(g.s == original, "No payment, orders or changes while browsing")
	check(Finder.find(g, 0, 0, center) == Vector2.INF, "No town placement")
	check(Finder.find(g, 0, W.GRANARY + 1, center) == Vector2.INF, "No unknown building")
	check(Finder.find(g, -1, W.MILL, center) == Vector2.INF, "No invalid player")
	check(Finder.find(g, 0, W.MILL, Vector2.INF).is_finite(), "Capital fallback")
	p.w = 50
	p.gold = 50
	var mill := Finder.find(g, 0, W.MILL, center)
	if check(mill.is_finite() and g.work(0, W.MILL, mill), "Only explicit construction pays"):
		check(Finder.find(g, 0, W.MILL, center) == Vector2.INF, "No duplicate while work is in progress")
	g.s.winner = 0
	check(Finder.find(g, 0, W.FORT, center) == Vector2.INF, "No search after victory")


func huge():
	var world := World.new()
	var tiles := PackedByteArray()
	tiles.resize(World.W * World.H)
	tiles.fill(1)
	if not check(world.configure("custom", SEED, "Land", tiles, [], 9, 16), "All-land custom world"):
		return
	var g := Game.new(SEED, world)
	var grid = g.frontier.grid
	var home := g.capital(0)
	var center: Vector2 = g.positions[home]
	check(g.seats == 16 and g.positions.size() == 541, "540 sites plus Beacon")
	check(timed(g, W.MILL, center, "Opening").is_finite(), "Opening mill")
	check(not timed(g, W.HARBOR, center, "No water").is_finite(), "Landlocked map")
	var near := -1
	for i in g.adj[home]:
		if i != g.BEACON and g.s.who[i] < 0:
			near = i
			break
	if not check(near >= 0, "Connected neighbour"):
		return
	g.s.who[near] = 0
	var hill: Vector2 = g.positions[near]
	claim(g, hill, 51.)
	var tile := Vector2i((hill / 27.).floor())
	for y in range(maxi(0, tile.y - 4), mini(world.H, tile.y + 5)):
		for x in range(maxi(0, tile.x - 4), mini(world.W, tile.x + 5)):
			world.tiles[y * world.W + x] = 3
	check(g.biome(near) == 2 and g.biome(home) != 2, "Separate highland and plain")
	var pos := timed(g, W.MINE, center, "Highland mine")
	check(pos.is_finite() and W.quote(g, 0, W.MINE, pos).a == near, "Prefer a highland even from plain")
	g.s.works.append({"kind": W.MINE, "pos": pos, "home": near, "f": 0, "end": 12})
	var alternate := Finder.find(g, 0, W.MINE, hill)
	check(alternate.is_finite() and W.quote(g, 0, W.MINE, alternate).a == home, "Use plain when highland already has a mine")
	g.s.works.clear()
	var fort := Finder.find(g, 0, W.FORT, center)
	if check(W.covers(g, fort, home) and g.work(0, W.FORT, fort), "First fort covers home"):
		var second := Finder.find(g, 0, W.FORT, center)
		check(W.covers(g, second, near), "Next fort covers an unprotected city")
	g.s.works.clear()
	g.s.who[near] = -1
	g.s.land.fill(0)
	g.frontier.place(g.s, grid.index_of(center), 0)
	check(not timed(g, W.STORE, center, "No clearance").is_finite(), "No buildable land")
	var lone: Vector2 = grid.center(grid.index_of(center + Vector2(65., 53.)))
	g.frontier.place(g.s, grid.index_of(lone), 0)
	check(Finder.find(g, 0, W.MARKET, center) == lone, "Find a one-cell strip")
	g.s.land.fill(0)
	claim(g, center, 49.)
	var remote := 0 if center.x > 500. else world.W * world.H - 1
	world.tiles[remote] = 0
	check(not timed(g, W.SHIPYARD, center, "No nearby coast").is_finite(), "No shipyard inland")
	for i in g.s.who.size():
		if g.s.who[i] < 0 and i != g.BEACON:
			g.s.who[i] = 0
	print("Connected ", g._network(0).towns.size())
	g.s.land.fill(1)
	check(not timed(g, W.HARBOR, center, "Large inland empire").is_finite(), "Single isolated pond rejected")
	g.s.land.fill(0)
	check(not timed(g, W.ACADEMY, center, "No owned cells").is_finite(), "Empty ownership")
	for i in g._network(0).towns:
		g.s.works.append({"kind": W.MILL, "pos": g.positions[i], "home": i, "f": 0, "end": 0})
	check(not timed(g, W.MILL, center, "One per city").is_finite(), "Every city booked")
	g.s.land.fill(1)
	for b in g.s.works:
		b.kind = W.FORT
		b.pos = g.positions[b.home] + Vector2(42., 0.)
	var reinforced := timed(g, W.FORT, center, "Fort at defended towns", 2)
	check(reinforced.is_finite(), "Additional fort allowed at already protected town")
	g.s.works.clear()
	# A fully built ring should not suggest a spot inside nearby structures.
	g.s.land.fill(0)
	claim(g, center, 47.)
	for n in 5:
		var p := center + Vector2.from_angle(TAU * n / 5.) * 35.
		g.s.works.append({"kind": W.FORT, "f": 0, "home": home, "pos": p, "end": 0})
	check(not timed(g, W.ACADEMY, center, "Full district").is_finite(), "No gap between works")


func coast():
	var tiles := PackedByteArray()
	tiles.resize(World.W * World.H)
	tiles.fill(1)
	for y in World.H:
		for x in range(145, World.W):
			tiles[y * World.W + x] = 0
	var world := World.new()
	if not check(world.configure("custom", SEED, "Shore", tiles, [], 9, 16), "Shore custom world"):
		return
	var g := Game.new(SEED, world)
	var grid = g.frontier.grid
	var home := g.capital(0)
	var shore := Vector2(145 * 27, 51 * 27 + 13.5)
	var center := shore - Vector2(173., 0.)
	g.positions[home] = center
	g.s.land.fill(0)
	var only: Vector2 = grid.center(grid.index_of(shore + Vector2(-28., 43.)))
	g.frontier.place(g.s, grid.index_of(only), 0)
	var target := timed(g, W.SHIPYARD, center, "Single coastal cell")
	check(target == only, "One eligible coastal cell")
	claim(g, center, 256.)
	check(Finder.find(g, 0, W.SHIPYARD, only) == only, "Preserve an already suitable cursor cell")
	for kind in [W.HARBOR, W.SHIPYARD]:
		var dock := timed(g, kind, center, "Deep land to shore " + str(kind))
		var q := W.quote(g, 0, kind, dock)
		check(q.get("site_ok", false) and W.water(g, q.launch), "Wide owned coast at far end of district")
	var inland := -1
	for i in g.adj[home]:
		if i != g.BEACON and g.s.who[i] < 0:
			inland = i
			break
	if not check(inland >= 0, "Inland neighbour"):
		return
	g.s.who[inland] = 0
	var dry := center - Vector2(499., 0.)
	g.positions[inland] = dry
	claim(g, dry, 258.)
	check(timed(g, W.HARBOR, dry, "Inland to coastal town").is_finite(), "Skip dry town to reach a coastal one")


func procedural():
	var world := World.new()
	var tiles := World.make_tiles("random", SEED, 55)
	if not check(world.configure("random", SEED, "", tiles, [], 9, 16), "Generated 540/16 world"):
		return
	var g := Game.new(SEED, world)
	var longest := 0
	var docks := 0
	for f in g.seats:
		var home := g.capital(f)
		var center: Vector2 = g.positions[home]
		var p: Dictionary = g.s.f[f]
		p.w = 0
		p.gold = 0
		for kind in range(W.MILL, W.GRANARY + 1):
			var start := Time.get_ticks_usec()
			var point := Finder.find(g, f, kind, center)
			longest = maxi(longest, Time.get_ticks_usec() - start)
			var coastal: bool = kind in [W.HARBOR, W.SHIPYARD]
			if not point.is_finite() and coastal:
				continue
			var q := W.quote(g, f, kind, point)
			check(q.get("site_ok", false) and q.a == home, "Starting plot %d for seat %d" % [kind, f])
			if coastal:
				docks += 1
				check(W.water(g, q.launch), "Open water on generated map")
		check(p.w == 0 and p.gold == 0 and g.s.works.is_empty(), "Hints never spend resources")
	print("Generated world, 176 queries, maximum ", longest, " us, available dock sites ", docks)


func _initialize():
	classic()
	huge()
	coast()
	procedural()
	print("Site finder: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
