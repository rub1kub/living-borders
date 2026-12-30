extends RefCounted
## The same small simulation drives the server and every visible journey.
## Residents are stable numbered people, with individual work clocks and deliveries.
const CYCLE = [15, 18, 13, 21, 11, 16]
const PRODUCERS = [0, 1, 5]
const STAGE_DELIVERIES := [1, 8, 16]
const EXTRA_HOMES := [0, 4, 7, 9]
const BUILD_COST := 2

static var _shifts := {}


static func setup(s, beacon):
	s.villages = []
	# Keep site and household indices aligned across the beacon at index 20.
	for i in s.who.size():
		s.villages.append({} if i == beacon else town(i, s.who[i] >= 0, 0))


static func town(i, capital, tick):
	return {
		"origin": i,
		"born": tick,
		"n": 13 if capital else 5,
		"work": [0, 0],
		"gifts": [0, 0],
		"alert": -1,
		"lost": -1,
		"safe": -1,
		"last": tick,
		"paused": 0,
		"idle": 0,
		"prosper": 0,
		"growth": 0,
		"saved": 0,
		"received": [0, 0],
		"auto_build": 0
	}


static func stage(v: Dictionary) -> int:
	if v.is_empty():
		return 0
	if v.saved >= STAGE_DELIVERIES[2]:
		return 3
	if v.saved >= STAGE_DELIVERIES[1]:
		return 2
	# Capitals already have homes for thirteen residents when the match opens.
	return int(v.saved >= STAGE_DELIVERIES[0] or v.n >= 13)


static func next_growth(v: Dictionary) -> int:
	var level := stage(v)
	return 0 if v.is_empty() or level == 3 else STAGE_DELIVERIES[level] - v.saved


static func role(v, h):
	if h > 4 and h == v.n - 1 and v.prosper > 0:
		return 4
	# The founding beekeeper helps fill the first food parcel in 30s. Once the
	# next beekeeper grows up (h == 5), the founder switches to a local trade.
	if h == 4 and v.n <= 6:
		return 5
	if h == 4 and v.prosper > 1:
		return v.origin % 2
	return h % 6


static func offset(h):
	return 4 + h * 37


static func phase(v, h, t):
	var k = role(v, h)
	return fposmod(t - v.born - v.paused + offset(h), CYCLE[k]) / float(CYCLE[k])


# A worker with a fixed role returns at the same phase of every cycle.
# The roster depends only on population, the two growth milestones in
# role(), and the parity of the town's origin. Share it across towns.
static func _schedule(v: Dictionary) -> Array:
	var key := Vector3i(v.n, mini(v.prosper, 2), v.origin % 2)
	if _shifts.has(key):
		return _shifts[key]
	var shifts := []
	shifts.resize(CYCLE.size())
	for k in PRODUCERS:
		shifts[k] = PackedByteArray()
		shifts[k].resize(CYCLE[k])
	for h in v.n:
		var k: int = role(v, h)
		if k in PRODUCERS:
			shifts[k][posmod(-offset(h), CYCLE[k])] += 1
	_shifts[key] = shifts
	return shifts


static func _specialization(game, i: int, f: int) -> int:
	for neighbor in game.adj[i]:
		var owner: int = game.s.who[neighbor]
		if owner >= 0 and owner != f and not game.peace(f, owner):
			return 3
	return 1 if game.is_crop(i) else 2


static func _supply(game, i: int, f: int, v: Dictionary, dt: int, building: bool):
	var food := mini(2, v.gifts[0])
	var wood := mini(2, v.gifts[1])
	var total := food + wood
	if total == 0:
		return
	var s = game.s
	var improve: bool = not building and s.build[i] == 0 and v.saved + total >= STAGE_DELIVERIES[1]
	# Keep a single parcel in town until its partner arrives. No advance from the treasury.
	if improve and total < BUILD_COST:
		return
	for k in 2:
		var delivered := food if k == 0 else wood
		v.gifts[k] -= delivered
		v.received[k] += delivered
		v.saved += delivered
	# Count what arrived in town once. Only the surplus enters national stocks.
	if improve:
		v.auto_build = _specialization(game, i, f)
		s.build[i] = v.auto_build
		var timber := mini(wood, BUILD_COST)
		wood -= timber
		food -= BUILD_COST - timber
	# Local capacity keeps growing with the country. Extra growth is measured
	# in hundredths of a supply round and stacks across sets and copies.
	var level := stage(v)
	var quarters: int = maxi(0, (game.s.f[f].era - 1) / 2) if level == 3 else 0
	var homes: int = EXTRA_HOMES[level] + quarters
	var beds: int = (22 if i == game.capital(f) else 13) + quarters
	if v.prosper < homes and v.n < beds:
		v.growth += game.perk(f, "growth") + 100 * game.family(f, 1)
	var ordinary: bool = dt % 30 == 0
	while (ordinary or v.growth >= 200) and food + wood > 0 and v.n < beds and v.prosper < homes:
		if food:
			food -= 1
		else:
			wood -= 1
		v.n += 1
		v.prosper += 1
		if ordinary:
			ordinary = false
		else:
			v.growth -= 200
		v.last = s.t
	game.Economy.receive(game, f, food, wood)


static func tick(game):
	var s = game.s
	# Jobs do not change during a household tick. Build one lookup for all towns.
	var orders := {}
	for order in s.jobs:
		orders[order.a if order.kind == game.MOVE else order.b] = order.kind
	var routes := {}
	var owners: Array = s.who
	var villages: Array = s.villages
	var buildings: Array = s.build
	var t: int = s.t
	for i in owners.size():
		var f: int = owners[i]
		if f < 0 or i == game.BEACON:
			continue
		var v: Dictionary = villages[i]
		if v.auto_build != buildings[i] and v.auto_build != 0:
			v.auto_build = 0
		var order: int = -1 if orders.is_empty() else orders.get(i, -1)
		if order == game.ATTACK:
			if v.alert == -1:
				v.alert = t
			v.paused += 1
			continue
		if v.alert != -1:
			v.alert = -1
			v.safe = t
		var dt: int = t - v.born - v.paused
		if dt <= 0:
			continue
		# Four completed trips fill one parcel. It needs an open route to the capital.
		var shifts := _schedule(v)
		var food: int = shifts[0][dt % CYCLE[0]] + shifts[5][dt % CYCLE[5]]
		var wood: int = shifts[1][dt % CYCLE[1]]
		if food:
			v.work[0] += food
			while v.work[0] >= 4:
				v.work[0] -= 4
				v.gifts[0] += 1
		if wood:
			v.work[1] += wood
			while v.work[1] >= 4:
				v.work[1] -= 4
				v.gifts[1] += 1
		if dt % 15 != 0 or order == game.MOVE:
			continue
		if not routes.has(f):
			routes[f] = game._network(f).linked
		if not routes[f][i]:
			v.idle += 15
			continue
		_supply(game, i, f, v, dt, order == game.BUILD)
