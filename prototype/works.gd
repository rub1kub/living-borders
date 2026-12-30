extends RefCounted
## Buildings placed by the player on a specific tile. Towns independently
## fund their own local specialty. They never spend from the common reserve.
const L = preload("res://i18n/catalog.gd")
const CLEARANCE := 29.
const MILL := 1
const STORE := 2
const FORT := 3
const SHIPYARD := 4
const MINE := 5
const MARKET := 6
const BARRACKS := 7
const BATTERY := 8
const ACADEMY := 9
const HARBOR := 10
const GRANARY := 11
const NAMES = [
	"hud.found_a_village", "rules.mill", "rules.storehouse", "works.fort", "works.shipyard",
	"works.mine", "works.market", "works.barracks", "works.battery", "works.academy",
	"works.harbor", "works.granary"
]
const COST = [0, 5, 5, 7, 8, 9, 8, 9, 12, 11, 9, 7]
const GOLD = [0, 0, 0, 0, 0, 2, 2, 3, 6, 5, 3, 1]
const TIME = [0, 8, 8, 10, 12, 15, 11, 14, 18, 18, 14, 10]
const UPGRADE_COST := 9
const UPGRADE_TIME := 12
const KEEP_COST := 14
const KEEP_GOLD := 6
const KEEP_TIME := 18


static func fort_radius(g, level: int = 1) -> float:
	# Physical town spacing grows once beyond the classic bay. The larger
	# worlds then add more towns, not progressively larger buildings.
	return (84. if g.map_data.scale == 1 else 132.) * (1. + .25 * (level - 1))


static func covers(g, pos: Vector2, i: int, level: int = 1) -> bool:
	return (
		i >= 0 and i < g.positions.size()
		and pos.distance_squared_to(g.positions[i]) <= fort_radius(g, level) ** 2
	)


static func level(g, b: Dictionary, at: int = -1) -> int:
	var tick: int = g.s.t if at < 0 else at
	if b.get("keep_end", 0) > 0 and b.keep_end <= tick:
		return 3
	return 2 if b.get("upgrade_end", 0) > 0 and b.upgrade_end <= tick else 1


static func supplied(g, b: Dictionary, f: int) -> bool:
	return (
		b.f == f and b.home >= 0 and b.home < g.s.who.size() and g.s.who[b.home] == f
		and g._network(f).linked[b.home] and _owned(g, g.frontier.grid.index_of(b.pos), f)
	)


static func operational(g, b: Dictionary, at: int = -1) -> bool:
	return b.f >= 0 and b.f < g.seats and b.end <= (g.s.t if at < 0 else at) and supplied(g, b, b.f)


static func count(g, f: int, kind: int, at: int = -1) -> int:
	var n := 0
	for b in g.s.works:
		if b.kind == kind and b.f == f and operational(g, b, at):
			n += 1
	return n


static func fort_bonus(g, i: int, at: int = -1) -> int:
	# The home supplies the fort. Any town of the same country within its
	# circle benefits, including one cut off from the capital. Never stack.
	var s = g.s
	if i < 0 or i >= s.who.size() or i == g.BEACON or s.who[i] < 0:
		return 0
	var owner: int = s.who[i]
	var tick: int = s.t if at < 0 else at
	var bonus := 0
	for b in s.works:
		if b.kind != FORT or b.f != owner or b.end > tick:
			continue
		var rank := level(g, b, tick)
		if rank + 1 > bonus and covers(g, b.pos, i, rank) and supplied(g, b, owner):
			bonus = rank + 1
			if rank == 3:
				break
	return bonus


static func defended(g, i: int) -> bool:
	return fort_bonus(g, i) != 0


static func upgrade_quote(g, f: int, index: int) -> Dictionary:
	var s = g.s
	var q := {"err": "", "w": UPGRADE_COST, "gold": 0, "time": UPGRADE_TIME, "level": 2}
	if index < 0 or index >= s.works.size() or s.winner >= 0 or not g.alive(f):
		q.err = L.t("rules.unavailable")
		return q
	var b = s.works[index]
	if b.kind != FORT or b.end > s.t or not supplied(g, b, f):
		q.err = L.t("rules.unavailable")
	elif b.get("upgrade_end", 0) > s.t or b.get("keep_end", 0) > s.t:
		q.err = L.t("works.fort_upgrading")
	elif level(g, b) == 3:
		q.err = L.t("works.fort_max")
	else:
		if level(g, b) == 2:
			q.level = 3
			q.w = KEEP_COST
			q.gold = KEEP_GOLD
			q.time = KEEP_TIME
		q.err = _cost_error(s.f[f], q)
	return q


static func upgrade(g, f: int, index: int) -> bool:
	var q := upgrade_quote(g, f, index)
	if q.err:
		return false
	g.s.f[f].w -= q.w
	if q.gold > 0:
		g.s.f[f].gold -= q.gold
	g.s.works[index]["keep_end" if q.level == 3 else "upgrade_end"] = g.s.t + q.time
	return true


static func _cost_error(wallet: Dictionary, q: Dictionary) -> String:
	if wallet.w < q.w:
		return L.t("rules.wood_shortfall") % (q.w - wallet.w)
	if wallet.get("gold", 0) < q.gold:
		return L.t("works.gold_shortfall") % (q.gold - wallet.get("gold", 0))
	return ""


static func _owned(g, idx: int, f: int) -> bool:
	return g.frontier.grid.site(idx) >= 0 and g.s.land[idx] == f + 1


static func can_link(g, f: int, from: Vector2, to: Vector2) -> bool:
	# Visit every grid edge crossed, including corner neighbours. Sampling
	# points at a fixed interval can jump across a thin bay or hostile strip.
	var grid = g.frontier.grid
	var start: int = grid.index_of(from)
	var finish: int = grid.index_of(to)
	if f < 0 or f >= g.seats or not _owned(g, start, f) or not _owned(g, finish, f):
		return false
	var cell := Vector2i(start % grid.W, int(start / grid.W))
	var goal := Vector2i(finish % grid.W, int(finish / grid.W))
	var sx := signi(goal.x - cell.x)
	var sy := signi(goal.y - cell.y)
	var delta := to - from
	var dx: float = grid.STEP / absf(delta.x) if sx else INF
	var dy: float = grid.STEP / absf(delta.y) if sy else INF
	var tx: float = ((cell.x + int(sx > 0)) * grid.STEP - from.x) / delta.x if sx else INF
	var ty: float = ((cell.y + int(sy > 0)) * grid.STEP - from.y) / delta.y if sy else INF
	var idx := start
	while cell != goal:
		var cross_x := cell.x != goal.x and (cell.y == goal.y or tx <= ty)
		var cross_y := cell.y != goal.y and (cell.x == goal.x or ty <= tx)
		if cross_x and cross_y and (not _owned(g, idx + sx, f) or not _owned(g, idx + sy * grid.W, f)):
			return false
		if cross_x:
			cell.x += sx
			idx += sx
			tx += dx
		if cross_y:
			cell.y += sy
			idx += sy * grid.W
			ty += dy
		if not _owned(g, idx, f):
			return false
	return true


static func _fort_site(g, f: int, point: Vector2) -> bool:
	for i in g.s.who.size():
		if i != g.BEACON and g.s.who[i] == f and covers(g, point, i):
			return true
	for b in g.s.works:
		if b.kind != FORT or b.f != f or b.end > g.s.t:
			continue
		var reach := fort_radius(g) + fort_radius(g, level(g, b))
		if point.distance_squared_to(b.pos) > reach * reach or not supplied(g, b, f):
			continue
		if can_link(g, f, point, b.pos):
			return true
	return false


static func _site_error(g, f: int, kind: int, q: Dictionary) -> String:
	var s = g.s
	var point: Vector2 = q.pos
	var distance := INF
	var network = g._network(f)
	for i in g.positions.size():
		if s.who[i] < 0 and (i != g.BEACON or not s.beacon):
			continue
		var d: float = point.distance_squared_to(g.positions[i])
		if d < CLEARANCE ** 2:
			return L.t("works.distance")
		if network.linked[i] and d < distance:
			q.a = i
			distance = d
	for job in s.jobs:
		if job.kind not in [g.SETTLE, g.MOVE]:
			continue
		if point.distance_squared_to(g.positions[job.b]) < CLEARANCE ** 2:
			return L.t("works.distance")
	if q.a < 0 or distance > pow(g.Plots.radius(g), 2):
		return L.t("plot.far")
	for other in s.works:
		if point.distance_squared_to(other.pos) < 39.0 * 39.0:
			return L.t("works.distance")
		if kind != FORT and other.f == f and other.kind == kind and other.home == q.a:
			return L.t("works.already")
	return ""


static func duration(g, f: int, kind: int) -> int:
	var speed: int = maxi(0, g.perk(f, "build")) if g.has_method("perk") else 0
	return maxi(2, ceili(TIME[kind] * 100. / (100. + speed)))


static func quote(g, f: int, kind: int, point: Vector2) -> Dictionary:
	var s = g.s
	var grid = g.frontier.grid
	var q := {"err": "", "g": 0, "w": 0, "gold": 0, "u": 0, "time": 0, "launch": point, "a": -1, "pos": point}
	var idx: int = grid.index_of(point)
	if not g.alive(f) or s.winner >= 0 or kind < MILL or kind >= NAMES.size():
		q.err = L.t("rules.unavailable")
		return q
	q.time = duration(g, f, kind)
	q.w = COST[kind]
	q.gold = GOLD[kind]
	if idx < 0 or grid.site(idx) < 0:
		q.err = L.t("works.shore" if kind in [SHIPYARD, HARBOR] else "plot.land")
		return q
	if s.land[idx] != f + 1:
		q.err = L.t("works.own")
		return q
	q.err = _site_error(g, f, kind, q)
	if q.err:
		return q
	if kind == FORT and not _fort_site(g, f, point):
		q.err = L.t("works.fort_range")
	elif kind in [SHIPYARD, HARBOR]:
		var port := coast(g, point)
		if not port.is_finite():
			q.err = L.t("works.shore")
			return q
		q.launch = port
	if not q.err:
		q.site_ok = true
		q.err = _cost_error(s.f[f], q)
	return q


# Sailing uses the map's own 280 × 160 water cells, not the claim grid:
# the latter also marks the beacon island as unclaimable.
static func water(g, p: Vector2) -> bool:
	var grid = g.frontier.grid
	var idx: int = grid.index_of(p)
	if idx < 0:
		return false
	if g.map_data.classic:
		return grid.site(idx) < 0 and p.distance_squared_to(g.map_data.sites[g.BEACON]) > 27. ** 2
	var cell: int = grid.STEP * g.map_data.scale
	return g.map_data.tiles[floori(p.y / cell) * g.map_data.W + floori(p.x / cell)] == 0


static func coast(g, pos: Vector2) -> Vector2:
	var step: int = g.frontier.grid.STEP * g.map_data.scale
	for r in range(6, 34, 3):
		for n in 16:
			var dir := Vector2.from_angle(n * TAU / 16.)
			var q: Vector2 = pos + dir * r
			var launch := q + dir * 4.
			if not water(g, q) or not water(g, launch) or not water(g, q + dir * 6.):
				continue
			# Never commission a ship in an isolated single-tile pond.
			var center := ((launch / step).floor() + Vector2(.5, .5)) * step
			if not water(g, center):
				continue
			for d in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
				if water(g, center + d * step):
					return launch
	return Vector2.INF


static func commit(g, f: int, kind: int, point: Vector2) -> bool:
	var q := quote(g, f, kind, point)
	if q.err:
		return false
	var s = g.s
	s.f[f].w -= q.w
	if q.gold > 0:
		s.f[f].gold -= q.gold
	s.works.append({
		"kind": kind, "pos": point, "f": f, "home": q.a, "start": s.t,
		"end": s.t + q.time, "launch": q.launch
	})
	return true


static func assigned(g, f: int, i: int, kind: int) -> bool:
	if kind == FORT:
		var latest: int = g.s.t + maxi(TIME[FORT], UPGRADE_TIME)
		return fort_bonus(g, i, latest) > 0 and g.s.who[i] == f
	for work in g.s.works:
		if work.kind == kind and work.home == i and work.f == f:
			return true
	return false


static func suggest(g, f: int, i: int, kind: int) -> Vector2:
	# The player can move or cancel this preview before paying anything.
	if kind == FORT and (g.s.who[i] != f or assigned(g, f, i, kind)):
		return Vector2.INF
	for radius in [44., 35., 31., 61., 75.]:
		for n in 16:
			var p: Vector2 = g.positions[i] + Vector2.from_angle((n + 2.) * TAU / 16.) * radius
			var q := quote(g, f, kind, p)
			if not q.err and (covers(g, p, i) if kind == FORT else q.a == i):
				return p
	return Vector2.INF


static func active(g, i: int, kind: int) -> bool:
	if kind == FORT:
		return defended(g, i)
	var s = g.s
	for b in s.works:
		if b.kind == kind and b.home == i and operational(g, b):
			return true
	return false


static func refresh(g):
	# A structure changes flag with the land. If the local city was captured
	# or moved, bind it to the nearest supplied town within a reasonable range.
	var s = g.s
	for b in s.works:
		var founder: int = b.f
		b.f = s.land[g.frontier.grid.index_of(b.pos)] - 1
		if b.end == s.t and b.f == founder:
			g.frontier.built(g, b)
		if b.f < 0:
			b.home = -1
			continue
		var links = g._network(b.f)
		if b.home >= 0 and links.linked[b.home]:
			continue
		var distance := pow(g.Plots.radius(g), 2)
		b.home = -1
		for i in links.towns:
			var d: float = g.positions[i].distance_squared_to(b.pos)
			if d < distance:
				distance = d
				b.home = i


static func production(g, f: int, result: Array, at: int = -1):
	if g.s.works.is_empty():
		return
	var network = g._network(f)
	var player = g.s.f[f]
	for b in g.s.works:
		if b.f != f or b.home < 0 or b.end > (g.s.t if at < 0 else at) or not network.linked[b.home]:
			continue
		if b.kind == MILL:
			result[0] += 3 + player.cards[3] + g.perk(f, "milling")
		if b.kind == STORE:
			result[1] += 3 + player.cards[4] + g.perk(f, "lumber")
		if b.kind == SHIPYARD:
			result[0] += 1
		for k in 2:
			result[k] += player.cards[8]
