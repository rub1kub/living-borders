extends RefCounted
## The atlas supplies possible roads. The current borders decide which one
## really reaches the front. No terrain ownership is cached across orders.
var _roads := {}
var _revision := -1


func allows(g, f: int, a: int, i: int) -> bool:
	return _contact(g, f, a, i).y >= 0


func blocked_by(g, f: int, a: int, i: int) -> int:
	return _contact(g, f, a, i).x


# A map shortcut can point to a real front but never issue an order.
# Walk back through the defender's own towns only. An unrelated colony
# across a third country is not a way into the requested district.
func first_town(g, f: int, goal: int) -> int:
	if goal < 0 or goal >= g.positions.size() or goal == g.BEACON or not g.alive(f):
		return -1
	var other: int = g.s.who[goal]
	if other < 0 or not g.at_war(f, other) or g.route(f, goal) >= 0:
		return -1
	var reachable := {}
	for i in g._network(f).nearby:
		if i != g.BEACON and g.s.who[i] == other and not g.job_at(i) and g.route(f, i) >= 0:
			reachable[i] = true
	if not reachable:
		return -1
	# Prefer the actual blocking town if it is directly accessible.
	for source in g.adj[goal]:
		if g._network(f).linked[source]:
			var town := blocked_by(g, f, source, goal)
			if reachable.has(town):
				return town
	var seen := {goal: true}
	var line := [goal]
	while line:
		var following := []
		var best := -1
		var distance := INF
		for site in line:
			for n in g.adj[site]:
				if n == g.BEACON or seen.has(n) or g.s.who[n] != other:
					continue
				seen[n] = true
				if not reachable.has(n):
					following.append(n)
					continue
				var d: float = g.positions[goal].distance_squared_to(g.positions[n])
				if d < distance:
					best = n
					distance = d
		if best >= 0:
			return best
		line = following
	return -1


# A proposed free plot has no permanent town ID yet. Use the exact same
# cells as the eventual march, without caching arbitrary pointer positions.
# -1 blocked, 0 dry road, 1 crossing.
func open_ground(g, f: int, a: int, point: Vector2) -> int:
	if a < 0 or a >= g.s.who.size() or g.s.who[a] != f:
		return -1
	var grid = g.frontier.grid
	var end: int = grid.index_of(point)
	if grid.site(end) < 0:
		return -1
	var at: int = g.frontier.centres.get(end, -1)
	var cells := _road(g, a, at) if at >= 0 else _trace(grid, grid.index_of(g.positions[a]), end)
	var crossing := 0
	var land: PackedByteArray = g.s.land
	for cell in cells:
		if cell < 0:
			crossing = 1
		elif land[cell] and land[cell] != f + 1:
			return -1
	return crossing


# Use the final dry reach of the road. A landing connects its town to
# the coast, never annexing an island or repainting the departure bank.
# Called AFTER ownership of the town has changed.
func approach(g, f: int, a: int, i: int, previous: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if previous < 0 or i == g.BEACON or a < 0 or a == g.BEACON:
		return out
	var road := _road(g, a, i)
	var land: PackedByteArray = g.s.land
	for n in range(road.size() - 1, -1, -1):
		var cell := road[n]
		if cell < 0:
			break
		var owner := land[cell] - 1
		if owner >= 0 and owner != f and owner != previous:
			return PackedInt32Array()
		if owner != f:
			out.append(cell)
	return out


# x identifies a town in the way, y is negative for a blocked route.
func _contact(g, f: int, a: int, i: int) -> Vector2i:
	if a < 0 or i < 0 or a >= g.s.who.size() or i >= g.s.who.size() or g.s.who[a] != f:
		return Vector2i(-1, -1)
	var defender: int = g.s.who[i]
	if i == g.BEACON or defender == f:
		return Vector2i(-1, 0)
	var land: PackedByteArray = g.s.land
	var road := _road(g, a, i)
	var entry := -1
	var shore := 0
	for n in road.size():
		var cell := road[n]
		if cell < 0:
			if entry >= 0:
				return Vector2i(_nearest(g, defender, road[entry], i), -1)
			shore = n + 1
			continue
		var owner := land[cell] - 1
		if owner == f or owner < 0:
			continue
		if owner != defender:
			return Vector2i(_nearest(g, owner, cell, i), -1)
		if entry < 0:
			entry = n
	if entry >= 0:
		var front := _nearest(g, defender, road[entry], -1)
		if front != i:
			return Vector2i(front, -1)
	return Vector2i(-1, shore)


func _nearest(g, owner: int, idx: int, skip: int) -> int:
	var point: Vector2 = g.frontier.grid.center(idx)
	var best := INF
	var closest := -1
	for town in g.positions.size():
		if town == skip or town == g.BEACON or g.s.who[town] != owner:
			continue
		var dist: float = point.distance_squared_to(g.positions[town])
		if dist < best:
			closest = town
			best = dist
	return closest


# Rasterise each segment once with edge-adjacent steps. Skipping a diagonal
# neighbour leaves a pinhole in the front that thin patrols can walk through.
func _road(g, a: int, i: int) -> PackedInt32Array:
	if _revision != g.plot_revision:
		_revision = g.plot_revision
		_roads.clear()
	var key := Vector2i(a, i)
	if _roads.has(key):
		return _roads[key]
	var grid = g.frontier.grid
	var cells := _trace(grid, grid.index_of(g.positions[a]), grid.index_of(g.positions[i]))
	_roads[key] = cells
	return cells


func _trace(grid, cell: int, last: int) -> PackedInt32Array:
	var w: int = grid.W
	var dx := last % w - cell % w
	var dy := last / w - cell / w
	var sx := signi(dx)
	var sy := signi(dy) * w
	dx = absi(dx)
	dy = absi(dy)
	var road := PackedInt32Array()
	var x := 0
	var y := 0
	while true:
		road.append(cell if grid.site(cell) >= 0 else -1)
		if cell == last:
			break
		var diff := (2 * x + 1) * dy - (2 * y + 1) * dx
		if diff < 0 or (diff == 0 and grid.site(cell + sx) >= 0 and (sx < sy or grid.site(cell + sy) < 0)):
			cell += sx
			x += 1
		else:
			cell += sy
			y += 1
	return road
