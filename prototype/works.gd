extends RefCounted
## Buildings placed by the player on a specific tile. Towns independently
## fund their own local specialty. They never spend from the common reserve.
const L = preload("res://i18n/catalog.gd")
const CLEARANCE := 29.
const MILL := 1
const STORE := 2
const FORT := 3
const SHIPYARD := 4
const NAMES = ["hud.found_a_village", "rules.mill", "rules.storehouse", "works.fort", "works.shipyard"]
const COST = [0, 5, 5, 7, 8]
const TIME = [0, 8, 8, 10, 12]


static func quote(g, f: int, kind: int, point: Vector2) -> Dictionary:
	var s = g.s
	var grid = g.frontier.grid
	var q := {"err": "", "g": 0, "w": 0, "u": 0, "time": 0, "launch": point, "a": -1, "pos": point}
	var idx: int = grid.index_of(point)
	if not g.alive(f) or s.winner >= 0 or kind < MILL or kind > SHIPYARD:
		q.err = L.t("rules.unavailable")
		return q
	q.time = TIME[kind]
	q.w = COST[kind]
	if idx < 0 or grid.site(idx) < 0:
		q.err = L.t("works.shore" if kind == SHIPYARD else "plot.land")
		return q
	if s.land[idx] != f + 1:
		q.err = L.t("works.own")
		return q
	var distance := INF
	var network = g._network(f)
	for i in g.positions.size():
		if s.who[i] < 0 and (i != g.BEACON or not s.beacon):
			continue
		var d: float = point.distance_squared_to(g.positions[i])
		if d < CLEARANCE ** 2:
			q.err = L.t("works.distance")
			return q
		if network.linked[i] and d < distance:
			q.a = i
			distance = d
	for job in s.jobs:
		if job.kind in [g.SETTLE, g.MOVE] and point.distance_squared_to(g.positions[job.b]) < CLEARANCE ** 2:
			q.err = L.t("works.distance")
			return q
	if q.a < 0 or distance > pow(g.Plots.radius(g), 2):
		q.err = L.t("plot.far")
		return q
	for other in s.works:
		if point.distance_squared_to(other.pos) < 39.0 * 39.0:
			q.err = L.t("works.distance")
			return q
		if other.f == f and other.kind == kind and other.home == q.a:
			q.err = L.t("works.already")
			return q
	if kind == SHIPYARD:
		var port := coast(grid, point)
		if not port.is_finite():
			q.err = L.t("works.shore")
			return q
		q.launch = port
	if s.f[f].w < q.w:
		q.err = L.t("rules.wood_shortfall") % (q.w - s.f[f].w)
	return q


static func coast(grid, pos: Vector2) -> Vector2:
	for r in range(6, 34, 3):
		for n in 16:
			var dir := Vector2.from_angle(n * TAU / 16.0)
			var q := pos + dir * r
			var cell: int = grid.index_of(q)
			var beyond: int = grid.index_of(q + dir * 6.)
			if cell >= 0 and beyond >= 0 and grid.site(cell) < 0 and grid.site(beyond) < 0:
				return q + dir * 4.
	return Vector2.INF


static func commit(g, f: int, kind: int, point: Vector2) -> bool:
	var q := quote(g, f, kind, point)
	if q.err:
		return false
	var s = g.s
	s.f[f].w -= q.w
	s.works.append({
		"kind": kind, "pos": point, "f": f, "home": q.a, "start": s.t,
		"end": s.t + q.time, "launch": q.launch
	})
	return true


static func assigned(g, f: int, i: int, kind: int) -> bool:
	for work in g.s.works:
		if work.kind == kind and work.home == i and work.f == f:
			return true
	return false


static func suggest(g, f: int, i: int, kind: int) -> Vector2:
	# The player can move or cancel this preview before paying anything.
	for radius in [44., 35., 31., 61., 75.]:
		for n in 16:
			var p: Vector2 = g.positions[i] + Vector2.from_angle((n + 2.) * TAU / 16.) * radius
			var q := quote(g, f, kind, p)
			if q.a == i and not q.err:
				return p
	return Vector2.INF


static func active(g, i: int, kind: int) -> bool:
	var s = g.s
	for b in s.works:
		if b.kind == kind and b.home == i and b.end <= s.t and b.f >= 0 and b.f == s.who[i]:
			return true
	return false


static func refresh(g):
	# A structure changes flag with the land. If the local city was captured
	# or moved, bind it to the nearest supplied town within a reasonable range.
	var s = g.s
	for b in s.works:
		b.f = s.land[g.frontier.grid.index_of(b.pos)] - 1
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


static func production(g, f: int, result: Array):
	if g.s.works.is_empty():
		return
	var network = g._network(f)
	var player = g.s.f[f]
	for b in g.s.works:
		if b.f != f or b.home < 0 or b.end > g.s.t or not network.linked[b.home]:
			continue
		if b.kind == MILL:
			result[0] += 3 + player.cards[3]
		if b.kind == STORE:
			result[1] += 3 + player.cards[4]
		if b.kind == SHIPYARD:
			result[0] += 1
		for k in 2:
			result[k] += player.cards[8]
