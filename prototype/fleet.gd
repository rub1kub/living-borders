extends RefCounted
## Supplied yards can host a second paid hull. Only the host owns the chart and
## long courses. Clients get the corners actually traversed over the last tick.
const Works = preload("res://works.gd")
const Economy = preload("res://economy.gd")
const World = preload("res://maps/world.gd")
const ESCORT := 0
const PATROL := 1
const RAID := 2
const REBUILD := 24
const BOUNDS := Vector2i(World.W, World.H)
var _chart: AStarGrid2D
var _sea := PackedInt32Array()
var _cell := 3
var _legs := {}


func setup(g) -> void:
	g.s.fleet = []
	_chart = null
	_legs.clear()
	_sea.clear()
	_cell = g.map_data.scale * g.frontier.grid.STEP
	for country in g.s.f:
		country.naval = ESCORT


func _tile(p: Vector2) -> Vector2i:
	return Vector2i((p / _cell).floor())


func _basin(p: Vector2) -> int:
	var t := _tile(p)
	if t.x < 0 or t.y < 0 or t.x >= BOUNDS.x or t.y >= BOUNDS.y:
		return 0
	return _sea[t.y * BOUNDS.x + t.x]


func _prepare(g) -> void:
	# The same 44,800 tiles describe every scale, even the largest world.
	_chart = AStarGrid2D.new()
	_chart.region = Rect2i(Vector2i.ZERO, BOUNDS)
	_chart.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_chart.cell_size = Vector2.ONE * _cell
	_chart.offset = _chart.cell_size * .5
	_chart.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_chart.update()
	var map = g.map_data
	_sea.resize(BOUNDS.x * BOUNDS.y)
	for i in _sea.size():
		var open: bool = map.tiles[i] == 0 if not map.classic else Works.water(g, g.frontier.grid.center(i))
		if open:
			_sea[i] = -1
		else:
			_chart.set_point_solid(Vector2i(i % BOUNDS.x, i / BOUNDS.x))
	# Label connected water once. A landlocked lake cannot attract a trader
	# or send a patrol chasing ships across the opposite side of a continent.
	var label := 0
	var queue := PackedInt32Array()
	queue.resize(_sea.size())
	var steps := [-1, 1, -BOUNDS.x, BOUNDS.x]
	for i in _sea.size():
		if _sea[i] != -1:
			continue
		label += 1
		_sea[i] = label
		queue[0] = i
		var first := 0
		var end := 1
		while first < end:
			var v := queue[first]
			first += 1
			for step in steps:
				var j: int = v + step
				if j < 0 or j >= _sea.size() or _sea[j] != -1:
					continue
				if (step == 1 and j % BOUNDS.x == 0) or (step == -1 and v % BOUNDS.x == 0):
					continue
				_sea[j] = label
				queue[end] = j
				end += 1


# Walk every crossed grid boundary, including both neighbours at exact corners.
# Used for short, straight courses and for lines of sight between nearby boats.
func _clear(from: Vector2, to: Vector2) -> bool:
	var a := _tile(from)
	var b := _tile(to)
	var d := to - from
	var sx := signi(b.x - a.x)
	var sy := signi(b.y - a.y)
	var dx := _cell / absf(d.x) if sx else INF
	var dy := _cell / absf(d.y) if sy else INF
	var tx := ((a.x + int(sx > 0)) * _cell - from.x) / d.x if sx else INF
	var ty := ((a.y + int(sy > 0)) * _cell - from.y) / d.y if sy else INF
	var idx := a.y * BOUNDS.x + a.x
	while a != b:
		var step_x := a.x != b.x and (a.y == b.y or tx <= ty)
		var step_y := a.y != b.y and (a.x == b.x or ty <= tx)
		if step_x and step_y and (_sea[idx + sx] <= 0 or _sea[idx + BOUNDS.x * sy] <= 0):
			return false
		if step_x:
			idx += sx
			a.x += sx
			tx += dx
		if step_y:
			idx += sy * BOUNDS.x
			a.y += sy
			ty += dy
		if _sea[idx] <= 0:
			return false
	return true


func _path(from: Vector2, to: Vector2) -> PackedVector2Array:
	if _clear(from, to):
		return PackedVector2Array([from, to])
	var path := _chart.get_point_path(_tile(from), _tile(to))
	if path.is_empty():
		return path
	# Keep changes of direction only. A ship glides through empty cells.
	var course := PackedVector2Array([from])
	for n in path.size():
		if n > 0 and n + 1 < path.size() and path[n] - path[n - 1] == path[n + 1] - path[n]:
			continue
		if course[-1] != path[n]:
			course.append(path[n])
	if course[-1] != to:
		course.append(to)
	return course


func _nearby(start: Vector2, radius: float, seed_value: int) -> Vector2:
	var basin := _basin(start)
	for j in 6:
		for i in 12:
			var ray := Vector2.from_angle((i + seed_value) * TAU / 12.)
			var p := start + ray * radius
			if _basin(p) == basin and _tile(p) != _tile(start) and _clear(start, p):
				return p
		radius *= .6
	# The shore test guarantees at least one open neighbour.
	for dir in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		var p: Vector2 = start + dir * _cell
		if _basin(p) == basin:
			return p
	return start


# Retain the original nonnegative keys for trade partners. A second hull
# shares the work ID on the wire but never the sailing plan on the host.
func _key(base: int, extra := false) -> int:
	return -2 - base if extra else base


func _launch(ship: Dictionary, work: Dictionary, id: int, now: int, extra := false) -> void:
	var merchant: bool = work.kind == Works.HARBOR
	var hull := 4 if merchant else 8
	var start: Vector2 = work.launch
	if extra:
		start = _nearby(start, 24. + _cell * .55, id + 5)
		ship.extra = true
		ship.launched = now
	ship.merge({
		"base": id, "f": work.f, "trade": merchant,
		"p": start, "face": (start - work.pos).normalized(),
		"trail": PackedVector2Array([start]),
		"hp": hull, "hull": hull, "until": now + 1 + (id + int(extra)) % 3,
		"cargo": 0, "pay": 0, "paid_on": -10
	}, true)
	_legs[_key(id, extra)] = {
		"home": work.launch, "sea": _basin(work.launch),
		"path": PackedVector2Array(), "next": 0, "partner": -1, "returning": false,
		"order": -1, "refresh": 0
	}


# The queue and its UI both ask this question. Use only public state, since a
# remote player has no pathfinder or private sailing plans for these vessels.
func extra_count(g, f: int) -> int:
	var total := 0
	if f < 0 or f >= g.seats:
		return total
	for ship in g.s.fleet:
		if not ship.get("extra", false) or ship.f != f or ship.hp <= 0:
			continue
		if ship.base < 0 or ship.base >= g.s.works.size():
			continue
		var yard: Dictionary = g.s.works[ship.base]
		if yard.f == f and yard.kind == Works.SHIPYARD and Works.operational(g, yard):
			total += 1
	return total


# The host calls this once when paid construction finishes. Recheck the
# actual dock, since a yard can be captured while the order is in the queue.
func launch_extra(g, f: int) -> bool:
	if f < 0 or f >= g.seats or not g.alive(f):
		return false
	if extra_count(g, f) >= Works.count(g, f, Works.SHIPYARD):
		return false
	var docks := _sync(g)
	for i in docks:
		var yard: Dictionary = docks[i]
		if yard.f != f or yard.kind != Works.SHIPYARD or _legs.has(_key(i, true)):
			continue
		var ship := {}
		_launch(ship, yard, i, g.s.t, true)
		g.s.fleet.append(ship)
		return true
	return false


# Two routes can share the only opening around a headland. Leave space
# behind the moving lead ship, but never wait for opposing traffic or
# a stationary hull. The planned course and travel budget stay intact.
func _spacing(ship: Dictionary, lead: Dictionary, meters: float) -> float:
	if lead.hp <= 0 or lead.trail.size() < 2 or ship.face.dot(lead.face) <= .55:
		return meters
	var front: Vector2 = lead.p - ship.p
	var ahead: float = front.dot(ship.face)
	var side: float = absf(front.cross(ship.face))
	if ahead <= 0. or side >= 20.:
		return meters
	return minf(meters, ahead - sqrt(400. - side * side))


func _move(ship: Dictionary, leg: Dictionary) -> bool:
	var meters := 8. + .7 * (_cell - 3) if ship.trade else 13. + _cell - 3
	var path: PackedVector2Array = leg.path
	var trail := PackedVector2Array([ship.p])
	while leg.next < path.size() and meters > 0.:
		var goal := path[leg.next]
		var delta: Vector2 = goal - ship.p
		var distance := delta.length()
		if distance > .001:
			ship.face = delta / distance
			if leg.has("leader"):
				meters = _spacing(ship, leg.leader, meters)
				if meters <= .001:
					break
			ship.p = goal if meters >= distance else ship.p + ship.face * meters
			trail.append(ship.p)
		if meters >= distance or distance <= .001:
			leg.next += 1
		meters -= distance
	ship.trail = trail
	return leg.next >= path.size()


func _counterparty(g, ship: Dictionary, leg: Dictionary, docks: Dictionary) -> int:
	var best := INF
	var id := -1
	for i in docks:
		var dock = docks[i]
		if i == ship.base or _legs[i].sea != leg.sea:
			continue
		if dock.f != ship.f and g.at_war(ship.f, dock.f):
			continue
		var score: float = leg.home.distance_to(dock.launch)
		if dock.f != ship.f:
			score *= .65
		if score < best:
			id = i
			best = score
	return id


# Apply the same treasury rule as mines and markets, including partial
# deliveries. The map only displays the change actually made to the purse.
func _credit(g, f: int, amount: int) -> int:
	var wallet: Dictionary = g.s.f[f]
	var credited := Economy.amount(wallet, 2, amount, Economy.capacity(g, f).z, true)
	wallet.gold += credited
	return credited


func _pay(g, ship: Dictionary, amount: int) -> void:
	ship.pay = _credit(g, ship.f, amount)
	ship.paid_on = g.s.t


func _trade(g, ship: Dictionary, leg: Dictionary, docks: Dictionary) -> void:
	var now: int = g.s.t
	var partner = docks.get(leg.partner)
	if leg.partner >= 0 and not leg.returning and (
		not partner or (partner.f != ship.f and g.at_war(ship.f, partner.f))
	):
		# The destination was captured, disconnected or became hostile.
		# Sail back empty rather than delivering to an invalid port.
		leg.path = _path(ship.p, leg.home)
		leg.next = 1
		leg.returning = true
	if leg.path.is_empty():
		leg.partner = _counterparty(g, ship, leg, docks)
		partner = docks.get(leg.partner)
		var destination: Vector2 = (
			partner.launch if partner else _nearby(leg.home, 80. + _cell * 3., now + ship.base)
		)
		leg.path = _path(ship.p, destination)
		if leg.path.is_empty():
			ship.until = now + 10
			return
		leg.next = 1
	if not _move(ship, leg):
		return
	if leg.returning:
		if ship.cargo:
			_pay(g, ship, ship.cargo)
		ship.cargo = 0
		ship.until = now + 7
		leg.returning = false
		leg.path.clear()
		leg.partner = -1
	else:
		# A lone port fishes the local banks. Distant and allied markets pay
		# more, but the cargo still has to survive the return leg.
		var reward := 1
		if partner:
			reward = 2 + mini(4, floori(leg.home.distance_to(ship.p) / 210.))
			if partner.f != ship.f:
				reward += 1
				_credit(g, partner.f, 1)
		# Bonuses are per voyage, even for a single pier. Apply the treasury
		# rule once, to the full cargo that actually reaches its home dock.
		ship.cargo = reward + g.perk(ship.f, "trade")
		ship.until = now + 5
		leg.returning = true
		leg.path.reverse()
		leg.next = 1

# A fleet order is strategic. Ships choose a local course, then revisit it
# every few seconds so a moving convoy can be followed around an island.
func _flank(ship: Dictionary, leg: Dictionary, target: Vector2, heading: Vector2) -> Vector2:
	# Favour a clear side of the convoy instead of stacking both escorts in
	# its wake. Try the other side or an oblique approach along a coast.
	var side := heading.orthogonal() * (27. if ship.base % 2 else -27.)
	for turn in [0, 4, 1, -1, 3, -3, 2, -2]:
		var point := target + side.rotated(turn * PI / 4.)
		if point.distance_squared_to(leg.leader.p) < 23. ** 2:
			continue
		if _basin(point) == leg.sea and _clear(target, point):
			return point
	return target.move_toward(ship.p, 30.) if _clear(ship.p, target) else target


func _objective(g, ship: Dictionary, leg: Dictionary, order: int) -> Vector2:
	var best := INF
	var target := Vector2.INF
	var heading := Vector2.ZERO
	var patrol_range := 125. + _cell * 4.
	for other in g.s.fleet:
		if other.hp <= 0 or _legs[_key(other.base, other.get("extra", false))].sea != leg.sea:
			continue
		if order == ESCORT:
			if not other.trade or other.f != ship.f:
				continue
		elif other.f == ship.f or not g.at_war(ship.f, other.f):
			continue
		elif order == PATROL and (other.trade or leg.home.distance_to(other.p) > patrol_range):
			continue
		var score: float = ship.p.distance_to(other.p)
		if order == RAID and not other.trade:
			score += patrol_range
		if score < best:
			best = score
			target = other.p
			heading = other.face
	if target.is_finite():
		if leg.has("leader") and leg.leader.hp > 0:
			return _flank(ship, leg, target, heading)
		# Stop alongside the convoy. Chasing the exact centre of another
		# hull makes it disappear behind its escort when unloading.
		if _clear(ship.p, target):
			return target.move_toward(ship.p, 30. if ship.get("extra", false) else 18.)
		return target
	if not leg.path.is_empty() and leg.next < leg.path.size() and leg.order == order:
		return leg.path[-1]
	var extra: bool = ship.get("extra", false)
	var phase: int = ship.base + g.s.t / 4 + (5 if extra else 0)
	return _nearby(leg.home, patrol_range * (.5 if extra else .7), phase)


func _patrol(g, ship: Dictionary, leg: Dictionary) -> void:
	var order: int = g.s.f[ship.f].naval
	if leg.order != order or g.s.t >= leg.refresh:
		var goal := _objective(g, ship, leg, order)
		leg.order = order
		leg.refresh = g.s.t + 3 + ship.base % 3
		if ship.p.distance_squared_to(goal) < 4. ** 2 and _clear(ship.p, goal):
			leg.path.clear()
		elif leg.path.is_empty() or leg.path[-1].distance_squared_to(goal) > 18. ** 2:
			leg.path = _path(ship.p, goal)
			leg.next = 1
	if not leg.path.is_empty() and _move(ship, leg):
		leg.path.clear()


func _target(g, ship: Dictionary, reach: float) -> int:
	var mode: int = g.s.f[ship.f].naval
	var best := INF
	var idx := -1
	for i in g.s.fleet.size():
		var other = g.s.fleet[i]
		if other.hp <= 0 or other.f == ship.f or (other.trade and mode != RAID):
			continue
		var d: float = ship.p.distance_squared_to(other.p)
		if d > reach * reach or not g.at_war(ship.f, other.f):
			continue
		if mode == RAID and not other.trade:
			d += reach * reach
		if d < best and _clear(ship.p, other.p):
			best = d
			idx = i
	if idx >= 0 and g.s.fleet[idx].trade:
		# An escort can intercept a raid only when it has kept up with the merchant.
		var merchant = g.s.fleet[idx]
		if g.s.f[merchant.f].naval == ESCORT:
			for i in g.s.fleet.size():
				var escort = g.s.fleet[i]
				if (
					escort.f == merchant.f and not escort.trade and escort.hp > 0
					and escort.p.distance_to(merchant.p) <= reach * .8
					and escort.p.distance_to(ship.p) <= reach and _clear(ship.p, escort.p)
				):
					return i
	return idx


func _engage(g) -> void:
	var fleet: Array = g.s.fleet
	var blows := {}
	for ship in fleet:
		if ship.trade or ship.hp <= 0:
			continue
		var target := _target(g, ship, 51. + _cell)
		if target < 0:
			continue
		ship.shot = fleet[target].p
		var damage: int = 2 + g.perk(ship.f, "navy")
		if not blows.has(target):
			blows[target] = {"from": ship, "damage": 0}
		blows[target].damage += damage
	# Resolve all hits together. Two returning shots can sink both ships.
	for i in blows:
		var ship = fleet[i]
		ship.hp = maxi(0, ship.hp - blows[i].damage)
		if ship.hp > 0:
			continue
		ship.until = g.s.t + REBUILD
		if ship.cargo > 0:
			_pay(g, blows[i].from, mini(ship.cargo, 3))
			ship.cargo = 0


# Commission a primary hull per active installation, even if a new dock
# opens in the same tick as a paid order. Only primary hulls auto-rebuild.
func _sync(g) -> Dictionary:
	var s = g.s
	var docks := {}
	for i in s.works.size():
		var b = s.works[i]
		if b.kind in [Works.SHIPYARD, Works.HARBOR] and Works.operational(g, b):
			if not _chart:
				_prepare(g)
			if _basin(b.launch) > 0:
				docks[i] = b
	var ships := {}
	var previous := _legs
	_legs = {}
	for ship in s.fleet:
		var dock = docks.get(ship.base)
		var extra: bool = ship.get("extra", false)
		var id := _key(ship.base, extra)
		if not dock or dock.f != ship.f or not previous.has(id) or previous[id].home != dock.launch:
			continue
		if ship.trade != (dock.kind == Works.HARBOR) or (extra and ship.trade):
			continue
		# Keep a sinking ship for its last rendered tick. The next tick
		# retires its course and a future purchase can use the berth.
		if ship.hp <= 0 and (extra or ship.until <= s.t):
			continue
		ships[id] = ship
		_legs[id] = previous[id]
	s.fleet = []
	for i in docks:
		var ship: Dictionary = ships.get(i, {})
		if not ship:
			_launch(ship, docks[i], i, s.t)
			ships[i] = ship
		s.fleet.append(ship)
	for i in docks:
		var key := _key(i, true)
		if ships.has(key):
			_legs[key].leader = ships[i]
			s.fleet.append(ships[key])
	return docks


func tick(g) -> void:
	var s = g.s
	if not s.works and not s.fleet:
		return
	var docks := _sync(g)
	for ship in s.fleet:
		ship.erase("shot")
		ship.trail = PackedVector2Array([ship.p])
		if ship.trade and s.t >= ship.until:
			_trade(g, ship, _legs[ship.base], docks)
	for ship in s.fleet:
		if not ship.trade and s.t >= ship.until:
			_patrol(g, ship, _legs[_key(ship.base, ship.get("extra", false))])
	if s.t % 2 == 0:
		_engage(g)


# Only queried for unfrozen crossings. A vessel on distant raiding duty
# cannot support an expedition at home. The host and preview read the same data.
func strength(g, f: int, i: int, source := -1) -> int:
	if not g.s.fleet or i < 0 or i >= g.positions.size():
		return 0
	var radius := 138. + _cell * 3.
	if source < 0:
		source = g.route(f, i)
	var power := 0
	for ship in g.s.fleet:
		if ship.trade or ship.hp <= 0 or ship.f != f:
			continue
		if ship.p.distance_to(g.positions[i]) <= radius or (
			source >= 0 and ship.p.distance_to(g.positions[source]) <= radius
		):
			power += 1
			if power == 2:
				break
	# Two ships can assist at once. Fleet bonuses apply once to the
	# entire expedition, regardless of the number of supporting vessels.
	if power:
		power += g.perk(f, "navy")
	return power


func valid(ships: Variant, g, works: Array) -> bool:
	if not ships is Array or ships.size() > works.size() * 2:
		return false
	var used := {}
	var paired := []
	var grid = g.frontier.grid
	for ship in ships:
		if not ship is Dictionary or not ship.has_all([
			"base", "f", "trade", "p", "face", "trail", "hp", "hull", "until", "cargo", "pay", "paid_on"
		]):
			return false
		for field in ["base", "f", "hp", "hull", "until", "cargo", "pay", "paid_on"]:
			if not ship[field] is int:
				return false
		if not ship.get("extra", false) is bool:
			return false
		var extra: bool = ship.get("extra", false)
		var id := _key(ship.base, extra)
		if (
			ship.base < 0 or ship.base >= works.size() or used.has(id)
			or not works[ship.base] is Dictionary or not works[ship.base].has_all(["kind", "f", "home"])
			or ship.f < 0 or ship.f >= g.seats or works[ship.base].f != ship.f
			or not ship.trade is bool or (extra and ship.trade)
			or (ship.has("launched") and (not extra or not ship.launched is int or ship.launched < 0 or ship.launched > ship.until))
			or not works[ship.base].home is int or works[ship.base].home < 0
			or (not ship.trade and ship.cargo != 0)
			or works[ship.base].kind != (Works.HARBOR if ship.trade else Works.SHIPYARD)
			or ship.hull != (4 if ship.trade else 8) or ship.hp < 0 or ship.hp > ship.hull
			or ship.until < 0 or ship.cargo < 0 or ship.pay < 0
			or not ship.p is Vector2 or not ship.p.is_finite() or not ship.face is Vector2 or not ship.face.is_finite()
			or not ship.trail is PackedVector2Array or ship.trail.is_empty() or ship.trail.size() > 24
			or ship.trail[-1] != ship.p
			or (ship.has("shot") and (not ship.shot is Vector2 or grid.index_of(ship.shot) < 0))
		):
			return false
		for p in ship.trail:
			if not p.is_finite() or grid.index_of(p) < 0:
				return false
		used[id] = true
		if extra:
			paired.append(ship.base)
	# A primary and its additional hull may arrive in either order.
	for base in paired:
		if not used.has(base):
			return false
	return true
