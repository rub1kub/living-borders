extends SceneTree
## godot --headless --path prototype --script ../tools/fleet_check.gd -- --silent
## A bay with a long peninsula and a lake. Only the docks and coastline are
## fixtures. Sailing, combat, recovery and trade run through the real host tick.
const Game = preload("res://game.gd")
const World = preload("res://maps/world.gd")
const Ships = preload("res://fleet_view.gd")
const Fleet = preload("res://fleet.gd")
const W = Game.Works
var checks := 0
var errors := 0


func check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		errors += 1
		printerr("FAIL fleet: ", label)
	return value


func _bay(scale: int = 1):
	var world := World.new()
	var tiles := PackedByteArray()
	tiles.resize(World.W * World.H)
	for y in World.H:
		for x in World.W:
			var sea := x >= 42 and x < 238 and y >= 20 and y < 90
			var spit := x >= 123 and x < 161 and y < 72
			var pond := x >= 38 and x < 60 and y >= 115 and y < 139
			tiles[y * World.W + x] = 0 if (sea and not spit) or pond else 1
	if not check(world.configure("custom", 731, "Golden Bay", tiles, [], scale, 4), "bay setup"):
		quit(1)
		return
	var g := Game.new(731, world)
	for country in g.s.f:
		country.gold = 0
	return g


func _dock(g, owner: int, kind: int, x: int, y: int) -> void:
	var cell: int = g.frontier.grid.STEP * g.map_data.scale
	var launch := Vector2(x + .5, y + .5) * cell
	var plot := launch + Vector2(-cell if x < 100 else cell, 0.)
	var id: int = g.frontier.grid.index_of(plot)
	g.frontier.place(g.s, id, owner)
	g.s.works.append({
		"kind": kind, "pos": plot, "launch": launch, "f": owner,
		"home": g.capital(owner), "start": 0, "end": 1
	})


func _declare(g, attacker := 0, defender := 1) -> bool:
	return check(
		g.act(attacker, Game.TREATY, defender, g.treaties.WAR) and g.at_war(attacker, defender),
		"war declared before naval combat"
	)


func _peace(g) -> bool:
	return check(
		g.act(0, Game.TREATY, 1, g.treaties.PEACE)
		and g.act(1, Game.TREATY, 0, g.treaties.ACCEPT)
		and g.peace(0, 1) and not g.at_war(0, 1),
		"both sides agree to a truce"
	)


func _step(g, boats: Fleet) -> void:
	g.s.t += 1
	boats.tick(g)


func _afloat(g, ship: Dictionary) -> bool:
	for frame in 11:
		var pose := Ships.sample(ship, frame * .1)
		var heading := Vector2(pose.z, pose.w)
		if not W.water(g, Vector2(pose.x, pose.y)) or not heading.is_normalized():
			return false
	for i in range(1, ship.trail.size()):
		var a: Vector2 = ship.trail[i - 1]
		var b: Vector2 = ship.trail[i]
		var n := ceili(a.distance_to(b))
		for step in n:
			if not W.water(g, a.lerp(b, float(step) / n)):
				return false
	return W.water(g, ship.p)


func _voyage():
	var g = _bay()
	var boats := Fleet.new()
	boats.setup(g)
	_dock(g, 0, W.HARBOR, 42, 37)
	_dock(g, 0, W.SHIPYARD, 237, 37)
	_dock(g, 2, W.HARBOR, 38, 125)
	var detour := false
	var loaded := false
	var delivered := false
	var last := Vector2.INF
	for t in 280:
		_step(g, boats)
		if not check(g.s.fleet.size() == 3, "one ship per completed installation"):
			return
		var merchant: Dictionary = g.s.fleet[0]
		if not check(not last.is_finite() or merchant.trail[0] == last, "no teleport"):
			return
		last = merchant.p
		for ship in g.s.fleet:
			if not check(_afloat(g, ship), "all path segments over water"):
				return
		if not check(g.s.fleet[2].p.y > 340., "the lake is isolated"):
			return
		detour = detour or merchant.p.y >= 72. * 3.
		loaded = loaded or merchant.cargo > 0
		if merchant.cargo and not delivered:
			check(g.s.f[0].gold == 0, "no advance payment for cargo")
		delivered = delivered or g.s.f[0].gold >= 4
	check(detour and loaded and delivered, "merchants sail around the spit, collect and return")
	check(g.s.f[2].gold > 0 and g.s.f[2].gold < 20, "one port can fish for modest revenue")
	var wire = bytes_to_var(var_to_bytes(g.s.fleet))
	check(boats.valid(wire, g, g.s.works), "compact snapshot with real course corners")
	wire[1].base = wire[0].base
	check(not boats.valid(wire, g, g.s.works), "duplicate ship rejected")
	wire = g.s.fleet.duplicate(true)
	wire[0].trail = PackedVector2Array([Vector2.INF])
	check(not boats.valid(wire, g, g.s.works), "invalid course rejected")
	g.s.works[0].home = -1
	var wallet: int = g.s.f[0].gold
	for i in 80:
		_step(g, boats)
	check(g.s.fleet.size() == 2 and g.s.f[0].gold == wallet, "cut-off port loses the trade route")


func _stacking():
	# The second and third cards in the Brine set grant fleet power and
	# voyage income respectively. Use the host's actual perk calculation.
	for copies in [0, 1, 2, 3, 9, 99]:
		var g = _bay()
		var boats := Fleet.new()
		boats.setup(g)
		var p: Dictionary = g.s.f[0]
		p.cards[10] = copies
		p.cards[11] = copies
		p.choices = 2 * copies
		_dock(g, 0, W.SHIPYARD, 42, 35)
		_dock(g, 1, W.SHIPYARD, 42, 43)
		_dock(g, 0, W.HARBOR, 38, 125)
		g.s.t = 50
		if not _declare(g):
			return
		_step(g, boats)
		_step(g, boats)
		check(g.s.fleet[1].hp == maxi(0, 8 - 2 - copies), "damage with %d fleet cards" % copies)
		var target: int = g.capital(2)
		g.positions[target] = g.s.fleet[0].p + Vector2(27., 0.)
		check(boats.strength(g, 0, target) == 1 + copies, "crossing with %d fleet cards" % copies)
		g.positions[target] = g.s.works[2].launch
		check(boats.strength(g, 0, target) == 0, "no remote crossing bonus")
		var gross := 0
		for t in 60:
			_step(g, boats)
			var merchant: Dictionary = g.s.fleet[2]
			gross = maxi(gross, merchant.cargo)
			if merchant.paid_on == g.s.t:
				break
		check(gross == 1 + copies, "single port gross with %d trade cards" % copies)
		if copies == 99:
			check(p.gold > 0 and p.gold < gross and p.gold + p.civic == gross,
				"large cargo retains its full value between gold and civic funding")
		else:
			check(p.gold == gross, "a poor treasury receives all voyage income")


func _treasury():
	var g = _bay()
	var boats := Fleet.new()
	boats.setup(g)
	_dock(g, 0, W.HARBOR, 42, 38)
	_dock(g, 1, W.HARBOR, 42, 55)
	var traded := false
	g.s.f[0].gold = 160
	for i in 160:
		var before: int = g.s.f[0].gold
		_step(g, boats)
		var merchant = g.s.fleet[0]
		traded = traded or merchant.cargo >= 3
		if merchant.paid_on == g.s.t:
			check(merchant.pay == g.s.f[0].gold - before, "floaters show actual net gold")
	check(traded and not g.at_war(0, 1), "neutral ports exchange cargo without a treaty")
	check(g.s.f[0].civic > 0 and g.s.f[1].gold > 0, "foreign trade respects the reserve target")


func _combat():
	var g = _bay()
	var boats := Fleet.new()
	boats.setup(g)
	_dock(g, 0, W.SHIPYARD, 42, 31)
	_dock(g, 1, W.HARBOR, 42, 45)
	g.s.f[0].naval = Fleet.RAID
	if not _peace(g):
		return
	while g.s.t < g.s.truce[g.edge(0, 1)]:
		_step(g, boats)
	if not check(g.s.fleet.size() == 2, "coastal encounters"):
		return
	check(g.s.fleet[1].hp == g.s.fleet[1].hull, "a truce protects merchants")
	for i in 12:
		_step(g, boats)
		check(not g.s.fleet[0].has("shot") and g.s.fleet[1].hp == g.s.fleet[1].hull,
			"an expired truce does not start raids")
	if not _declare(g):
		return
	var sunk := false
	var fired := false
	for i in 90:
		_step(g, boats)
		fired = fired or g.s.fleet[0].has("shot")
		if g.s.fleet[1].hp == 0:
			sunk = true
			break
	if not check(fired and sunk, "a raid disrupts unguarded shipping"):
		return
	g.s.f[0].naval = Fleet.PATROL
	for i in Fleet.REBUILD - 1:
		_step(g, boats)
	check(g.s.fleet[1].hp == 0, "no instant replacement")
	_step(g, boats)
	check(g.s.fleet[1].hp == 4 and g.s.fleet[1].p == g.s.works[1].launch, "ship rebuilt at its own dock")
	var site: int = g.capital(2)
	g.positions[site] = g.s.fleet[0].p + Vector2(27., 0.)
	check(boats.strength(g, 0, site) == 1, "local warship supports a crossing")
	check(boats.strength(g, 1, site) == 0, "merchant does not provide military support")


func _escort():
	var g = _bay()
	var boats := Fleet.new()
	boats.setup(g)
	_dock(g, 0, W.SHIPYARD, 42, 35)
	_dock(g, 1, W.HARBOR, 42, 43)
	_dock(g, 1, W.SHIPYARD, 42, 48)
	g.s.f[0].naval = Fleet.RAID
	g.s.t = 50
	if not _declare(g):
		return
	for i in 2:
		_step(g, boats)
	check(g.s.fleet[1].hp == 4 and g.s.fleet[2].hp < 8, "escort shields the merchant")
	check(g.s.fleet[0].hp < 8, "simultaneous return fire")
	if not _peace(g):
		return
	var hp: int = g.s.fleet[2].hp
	for i in 5:
		_step(g, boats)
	check(g.s.fleet[2].hp == hp, "agreement stops an ongoing battle")


func _scale():
	var g = _bay(9)
	var boats := Fleet.new()
	boats.setup(g)
	for i in 48:
		_dock(g, i % 4, W.HARBOR if i % 3 == 0 else W.SHIPYARD, 42 if i % 2 else 237, 24 + i)
	g.s.f[1].naval = Fleet.RAID
	g.s.t = 50
	for other in [0, 2, 3]:
		if not _declare(g, 1, other):
			return
	var samples := []
	for t in 60:
		var begin := Time.get_ticks_usec()
		_step(g, boats)
		samples.append(Time.get_ticks_usec() - begin)
	var cold: int = samples.pop_front()
	samples.sort()
	check(g.s.fleet.size() == 48, "large chart")
	check(boats.valid(g.s.fleet, g, g.s.works), "large chart snapshot")
	var packet := var_to_bytes(g.s.fleet).compress(FileAccess.COMPRESSION_ZSTD)
	print("48 vessels, 540 towns: cold %d us, median %d us, p95 %d us, %d bytes" % [
		cold, samples[samples.size() / 2], samples[floori(samples.size() * .95)], packet.size()
	])


func _initialize():
	_voyage()
	_stacking()
	_treasury()
	_combat()
	_escort()
	_scale()
	print("Fleet: %d checks, %d failures" % [checks, errors])
	quit(1 if errors else 0)
