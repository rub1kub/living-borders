extends SceneTree
## godot --headless --path prototype --script ../tools/nomads_check.gd
const Game = preload("res://game.gd")
const Nomads = preload("res://nomads.gd")
var checks := 0
var failed := 0


func check(ok: bool, detail: String):
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL nomads ", detail)


func goods(g) -> Vector2i:
	var total := Vector2i.ZERO
	for p in g.s.f:
		total += Vector2i(p.g, p.w)
	return total


func receipts(g) -> Vector2i:
	var total := Vector2i.ZERO
	for v in g.s.villages:
		if not v.is_empty():
			total += Vector2i(v.received[0], v.received[1])
	return total


func travel(g, duration: int):
	var first := {}
	var last := {}
	var stops := 0
	var income := 0
	var baseline := goods(g)
	var seed_state = g.rng.state
	var abroad := false
	var water := false
	for tick in range(1, duration + 1):
		g.s.t = tick
		var before := goods(g)
		g.nomads.tick(g)
		check(g.nomads.valid(g.s.nomads, g), "wire schema at tick %d" % tick)
		check(g.s.nomads.size() <= Nomads.LIMIT, "bounded caravan count")
		var paid := Vector2i.ZERO
		for i in g.s.nomads.size():
			var row = g.s.nomads[i]
			if not first.has(i):
				first[i] = g.s.who[row.a]
			if row.a != row.b:
				check(row.b in g.adj[row.a], "only existing roads and ferries")
				water = water or g.cross(row.a, row.b)
				continue
			if row.start != tick or row.host < 0:
				continue
			check(row.b != Game.BEACON and g.s.who[row.b] == row.host, "stay in a living city")
			check(row.host != first[i], "caravan crosses into another country")
			first[i] = row.host
			abroad = true
			stops += 1
			if not row.paid:
				continue
			check(tick - last.get(row.host, -Nomads.COOLDOWN) >= Nomads.COOLDOWN, "payout cooldown")
			last[row.host] = tick
			check(row.paid in [1, 2], "one or two parcels")
			paid[row.item] += row.paid
			income += row.paid
			for code in ["en", "ru"]:
				Game.L.select(code)
				var message = g.nomads.arrival(g, row.host)
				check(message.contains(g.title(row.b)) and message.contains("+" + str(row.paid)), "local receipt")
				check(g.nomads.arrival(g, (row.host + 1) % g.seats).is_empty(), "no opponent delivery notice")
		check(goods(g) - before == paid, "one payment on arrival")
		var unloaded := receipts(g)
		var credited := goods(g) - baseline
		check(unloaded.x >= credited.x and unloaded.y >= credited.y, "credit never exceeds local deliveries")
		g.nomads.tick(g)
		check(goods(g) - before == paid, "repeat snapshot does not replay a receipt")
	check(g.rng.state == seed_state, "caravans do not change card draws")
	check(abroad and last.size() == g.seats, "all countries receive travellers")
	if g.map_data.classic:
		check(water, "caravan can cross the bay")
	print("Nomads on ", g.seats, " seats in ", duration, "s, stops ", stops, ", credited ", income)


func exchange():
	var g = Game.new(84031)
	var p = g.s.f[0]
	var i = g.capital(0)
	var village = g.s.villages[i]
	var limit = g.Economy.capacity(g, 0)
	p.g = 4
	p.w = limit.y + 3
	village.gifts[1] = 3
	check(g.nomads._exchange(g, i, 0) == 2, "a surplus local parcel funds an extra good")
	check(p.g == 6 and p.w == limit.y + 3, "never withdraw from the treasury")
	check(village.gifts[1] == 2, "one surplus payment")
	check(g.nomads._exchange(g, i, 0) == 1 and village.gifts[1] == 2, "preserve household deliveries")
	p.g = limit.x + 50
	var earned = village.received[0]
	var before = p.g
	check(g.nomads._exchange(g, i, 0) == 0, "storage pressure diverts the parcel")
	check(village.received[0] == earned + 1 and p.g == before, "local parcel without treasury income")
	check(village.saved == village.received[0] + village.received[1], "all delivered parcels counted")
	var saved: int = village.saved
	p.g = 1
	check(g.nomads._exchange(g, i, 0) == 1 and p.g == 2, "same parcel credited under capacity")
	check(village.received[0] == earned + 2 and village.saved == saved + 1, "same public change for either wallet")
	p.era = 3
	p.w = 0
	check(g.nomads._exchange(g, i, 1) == 2 and p.w == 2, "trade perk can pay a second parcel")


func disruption():
	var g = Game.new(32)
	g.s.t = Nomads.FIRST
	g.nomads.tick(g)
	var row = g.s.nomads[0]
	var road = row.b
	g.adj[row.a].erase(road)
	g.adj[road].erase(row.a)
	g.s.t += 1
	g.nomads.tick(g)
	check(row.b != road and row.b in g.adj[row.a], "replan after a road disappears")
	var destination = g.nomads._legs[0].goal
	g.s.who[g.capital(destination)] = -1
	for tick in 150:
		g.s.t += 1
		g.nomads.tick(g)
		check(row.host != destination, "eliminated country cannot collect a payment")
		if row.host >= 0:
			break
	check(row.host >= 0, "find another destination")
	g.s.who[row.b] = -1
	g.s.t += 1
	g.nomads.tick(g)
	check(row.host < 0 and not row.paid, "leave a conquered camp without a second payout")


func wire():
	var g = Game.new(22)
	check(g.nomads.valid([], g), "empty state before departure")
	check(not g.nomads.valid(null, g) and not g.nomads.valid([{}], g), "missing fields")
	g.s.t = Nomads.FIRST
	g.nomads.tick(g)
	var sample = g.s.nomads[0]
	for pair in [
		["a", -1], ["b", 9000], ["start", -3], ["end", 1000], ["host", g.seats],
		["item", 2], ["paid", -1], ["paid", 3], ["host", 0], ["item", "0"]
	]:
		var invalid = sample.duplicate()
		invalid[pair[0]] = pair[1]
		check(not g.nomads.valid([invalid], g), "invalid wire " + str(pair))
	check(not g.nomads.valid([sample, sample, sample, sample, sample], g), "excess caravans")


func _initialize():
	exchange()
	disruption()
	wire()
	travel(Game.new(41), 600)
	var world = Game.World.new()
	var tiles = Game.World.make_tiles("wall", 923, 55)
	if world.configure("wall", 923, "", tiles, [], 6, 16):
		travel(Game.new(923, world), 1200)
	else:
		check(false, "16-country map")
	print("Nomads: %d checks, %d failures" % [checks, failed])
	quit(1 if failed else 0)
