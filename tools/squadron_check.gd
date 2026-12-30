extends "fleet_check.gd"
## godot --headless --path prototype --script ../tools/squadron_check.gd -- --silent
## Reuse the shipping fixture, including its water and path interpolation checks.


func _opening(scale: int):
	var g = _bay(scale)
	var navy: Fleet = g.fleet
	_dock(g, 0, W.SHIPYARD, 42, 52)
	check(not navy.launch_extra(g, 0), "unfinished shipyard")
	g.s.t = 1
	var purse := var_to_bytes(g.s.f)
	if not check(navy.launch_extra(g, 0), "order on shipyard opening tick"):
		return
	check(purse == var_to_bytes(g.s.f), "payment belongs to the queue")
	check(g.s.fleet.size() == 2 and navy.extra_count(g, 0) == 1, "one extra hull")
	check(not navy.launch_extra(g, 0) and not navy.launch_extra(g, 1), "no third hull or foreign use")
	check(not navy.launch_extra(g, -1) and not navy.launch_extra(g, g.seats), "invalid command seat")
	var a: Dictionary = g.s.fleet[0]
	var b: Dictionary = g.s.fleet[1]
	check(a.base == b.base and not a.get("extra", false) and b.extra and not b.trade, "two real warships")
	check(b.launched == g.s.t and not a.has("launched"), "identify the commissioned hull and dock")
	check(a.p.distance_to(b.p) >= 15., "clear launch positions")
	var target: int = g.capital(2)
	g.positions[target] = a.p + Vector2(20., 0.)
	check(navy.strength(g, 0, target) == 2, "both ships can support a crossing")
	g.s.f[0].cards[10] = 2
	g.s.f[0].choices = 2
	check(navy.strength(g, 0, target) == 4, "two vessels, one fleet-wide card bonus")
	g.s.f[0].naval = Fleet.PATROL
	var separate := 0
	var last := b.p as Vector2
	for t in 80:
		_step(g, navy)
		if not check(_afloat(g, a) and _afloat(g, b) and b.trail[0] == last, "separate continuous patrol routes"):
			return
		last = b.p
		separate += int(b.p.distance_to(a.p) > 16.)
	check(b.launched == 1, "launch time survives patrols")
	check(separate > 55, "patrol silhouettes remain distinct")
	var leg: Dictionary = navy._legs[navy._key(0, true)]
	check(leg.order == Fleet.PATROL, "patrol order")
	_dock(g, 0, W.HARBOR, 237, 65)
	_dock(g, 0, W.SHIPYARD, 237, 44)
	check(navy.launch_extra(g, 0), "second operational yard")
	check(navy.extra_count(g, 0) == 2 and not navy.launch_extra(g, 0), "merchant ports give no extra hulls")
	check(is_same(leg, navy._legs[navy._key(0, true)]), "new installations preserve the first sailing plan")
	for order in [Fleet.ESCORT, Fleet.RAID, Fleet.PATROL]:
		g.s.f[0].naval = order
		for t in 6:
			_step(g, navy)
		for base in [0, 2]:
			check(navy._legs[navy._key(base, true)].order == order, "extra hull follows order %d" % order)
	check(navy._legs.size() == 5 and g.s.fleet.size() == 5, "three bases and two additional hulls")
	var yard: Dictionary = g.s.works[0]
	yard.home = -1
	check(navy.extra_count(g, 0) == 1, "lost supply before synchronization")
	_step(g, navy)
	check(navy._legs.size() == 3 and g.s.fleet.size() == 3, "both crews leave the disconnected dock")
	yard.home = g.capital(0)
	_step(g, navy)
	check(navy.extra_count(g, 0) == 1 and g.s.fleet.size() == 4, "restore only the primary vessel")
	yard = g.s.works[2]
	yard.home = g.capital(1)
	yard.f = 1
	g.frontier.place(g.s, g.frontier.grid.index_of(yard.pos), 1)
	_step(g, navy)
	check(navy.extra_count(g, 0) == 0 and navy.extra_count(g, 1) == 0, "a captured yard transfers no paid hull")
	check(g.s.fleet.size() == 3 and navy._legs.size() == 3, "retire both old sailing plans")
	check(navy.launch_extra(g, 1) and navy.extra_count(g, 1) == 1, "new owner can commission another ship")


func _public_state():
	var g = _bay()
	var navy: Fleet = g.fleet
	_dock(g, 0, W.SHIPYARD, 42, 36)
	_dock(g, 0, W.HARBOR, 237, 54)
	_step(g, navy)
	if not check(navy.launch_extra(g, 0), "public launch"):
		return
	var ships: Array = bytes_to_var(var_to_bytes(g.s.fleet))
	var client := Fleet.new()
	check(client.valid(ships, g, g.s.works) and client.extra_count(g, 0) == 1, "public snapshot without private routes")
	ships.reverse()
	check(client.valid(ships, g, g.s.works), "independent snapshot order")
	var extra: Dictionary = ships[0]
	check(not client.valid([extra], g, g.s.works), "unpaired additional hull")
	check(not client.valid(ships + [extra], g, g.s.works), "second extra rejected")
	for mutation in [
		{"extra": false}, {"extra": 1}, {"f": 1}, {"trade": true}, {"base": 1},
		{"cargo": 1}, {"hp": 99}, {"launched": -1}, {"launched": true}, {"launched": 9999}
	]:
		var bad := ships.duplicate(true)
		bad[0].merge(mutation, true)
		check(not client.valid(bad, g, g.s.works), "invalid secondary hull %s" % str(mutation))
	var merchant: Dictionary = ships[1].merged({"extra": true})
	check(not client.valid(ships + [merchant], g, g.s.works), "no second merchant")
	var disconnected: Array = g.s.works.duplicate(true)
	disconnected[0].home = -1
	check(not client.valid(ships, g, disconnected), "disconnected dock cannot host a ship")


func _loss():
	var g = _bay()
	var navy: Fleet = g.fleet
	_dock(g, 0, W.SHIPYARD, 42, 35)
	_dock(g, 1, W.SHIPYARD, 42, 40)
	g.s.t = 50
	if not _declare(g):
		return
	_step(g, navy)
	if not check(navy.launch_extra(g, 0), "battle launch"):
		return
	var enemy: Dictionary = g.s.fleet[1]
	var extra: Dictionary = g.s.fleet[2]
	enemy.p = extra.p + Vector2(2., 0.)
	g.s.f[1].cards[10] = 6
	g.s.f[1].choices = 6
	for ship in g.s.fleet:
		ship.until = g.s.t + 2
	_step(g, navy)
	check(extra.hp == 0 and enemy.hp == 4 and extra.has("shot"), "extra ship fights and can sink")
	check(navy.extra_count(g, 0) == 0, "wreck frees a berth immediately")
	check(navy.valid(g.s.fleet, g, g.s.works), "sinking frame remains valid")
	if not _peace(g):
		return
	for i in Fleet.REBUILD + 8:
		_step(g, navy)
	check(g.s.fleet.size() == 2 and navy._legs.size() == 2, "no free replacement")
	check(navy.launch_extra(g, 0) and g.s.fleet.size() == 3, "paid replacement")


func _paid_order():
	var g = _bay()
	var navy: Fleet = g.fleet
	var p: Dictionary = g.s.f[0]
	g.s.next = 9999
	_dock(g, 0, W.SHIPYARD, 42, 35)
	g.tick([])
	var kind := Game.Muster.SHIP
	p.gold = Game.Muster.GOLD[kind]
	p.w = Game.Muster.WOOD[kind]
	if not check(g.act(0, Game.MUSTER, kind, Game.Muster.ADD), "paid order through the game command"):
		return
	var at: int = g.s.t + Game.Muster.SECONDS[kind]
	check(p.gold == 0 and p.w == 0 and p.production[kind].end == at, "charge once on ordering")
	for i in Game.Muster.SECONDS[kind] - 1:
		g.tick([])
	check(navy.extra_count(g, 0) == 0 and g.s.fleet.size() == 1, "the second vessel needs time")
	g.tick([])
	check(g.s.t == at and navy.extra_count(g, 0) == 1 and g.s.fleet.size() == 2, "launch on schedule")
	check(p.production[kind].quantity == 0 and navy.valid(g.s.fleet, g, g.s.works), "public hull replaces private queue")
	p.gold = Game.Muster.GOLD[kind]
	p.w = Game.Muster.WOOD[kind]
	check(not g.act(0, Game.MUSTER, kind, Game.Muster.ADD), "no order when every berth is full")


func _formation():
	for mode in [Fleet.ESCORT, Fleet.RAID]:
		var g = _bay(3)
		var navy: Fleet = g.fleet
		_dock(g, 0, W.SHIPYARD, 237, 39)
		_dock(g, 0 if mode == Fleet.ESCORT else 1, W.HARBOR, 42, 40)
		g.s.f[0].naval = mode
		if mode == Fleet.RAID:
			g.s.t = 50
			if not _declare(g):
				return
		_step(g, navy)
		if not check(navy.launch_extra(g, 0), "dispatch two vessels around the peninsula"):
			return
		var close := 0
		var longest := 0
		var beyond := false
		for t in 120:
			_step(g, navy)
			var lead: Dictionary = g.s.fleet[0]
			var mate: Dictionary = g.s.fleet[2]
			close = close + 1 if lead.p.distance_to(mate.p) < 8. else 0
			longest = maxi(longest, close)
			beyond = beyond or mate.p.x < 123 * 9
			if not check(_afloat(g, mate), "formation respects the coast"):
				return
		check(longest <= 3 and beyond, "paired vessels pass a narrow channel without stacking")


func _primary_rebuild():
	var g = _bay()
	var navy: Fleet = g.fleet
	_dock(g, 0, W.SHIPYARD, 42, 35)
	_step(g, navy)
	if not check(navy.launch_extra(g, 0), "two hulls before primary loss"):
		return
	var survivor: Dictionary = g.s.fleet[1]
	survivor.hp = 3
	g.s.fleet[0].hp = 0
	g.s.fleet[0].until = g.s.t + Fleet.REBUILD
	for i in Fleet.REBUILD:
		_step(g, navy)
	check(g.s.fleet[0].hp == 8 and survivor.hp == 3, "primary rebuild does not reset the second hull")
	check(is_same(g.s.fleet[1], survivor) and navy.extra_count(g, 0) == 1, "extra survives the rebuild")
	check(not navy.launch_extra(g, 0), "one paid berth remains occupied")


func _initialize():
	_formation()
	_primary_rebuild()
	_paid_order()
	_opening(1)
	_opening(9)
	_public_state()
	_loss()
	print("Squadron: %d checks, %d failures" % [checks, errors])
	quit(int(errors > 0))
