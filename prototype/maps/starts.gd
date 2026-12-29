extends RefCounted
## A lobby can change its seat count without rebuilding the roads. The same
## deterministic plan runs on both peers, before the first simulation tick.
const Rules = preload("res://match_rules.gd")
const Routes = preload("res://maps/routes.gd")
const GOAL := Rules.BEACON
const UNREACHED := 1000000
var _points: Array
var _scale: int
var _twins := PackedInt32Array()
var _adj := []
var _cost := PackedInt32Array()
var _hops := PackedInt32Array()
var _roads := PackedInt32Array()
var _quality := PackedFloat32Array()
var _lineup := []
var _duel := []


func _init(
	sites: Array,
	tiles: PackedByteArray,
	size_scale: int,
	kind: String,
	links: Array = [],
	ferries: Dictionary = {}
):
	_points = sites
	_scale = size_scale
	if sites.size() != Rules.towns(size_scale) + 1:
		return
	if kind == "wall":
		_twins = Routes.mirrors(sites, size_scale)
	if size_scale == 1:
		return
	if links.is_empty():
		links = Routes.build(sites, size_scale, kind)
		ferries = Routes.crossings(sites, tiles, size_scale, links)
	for i in sites.size():
		_adj.append([])
	for pair in links:
		_adj[pair[0]].append(pair[1])
		_adj[pair[1]].append(pair[0])
	# Moving into a new town takes 12 s over land or 15 s by boat.
	# Compare the cheapest routes, including the approach to the Beacon.
	_cost.resize(sites.size())
	_cost.fill(UNREACHED)
	_cost[GOAL] = 0
	var queue := [GOAL]
	var cursor := 0
	while cursor < queue.size():
		var at: int = queue[cursor]
		cursor += 1
		for to in _adj[at]:
			var t := _cost[at] + (15 if ferries.has(Routes.edge(at, to)) else 12)
			if t < _cost[to]:
				_cost[to] = t
				queue.append(to)
	_hops = _distance(GOAL)
	_grade(tiles, ferries)


func pick(count: int) -> Array:
	if count < 2 or count > Rules.capacity(_scale) or _points.size() != Rules.towns(_scale) + 1:
		return []
	if _scale == 1 or (_scale == 3 and count in [3, 4]):
		return [0, 5] if not _twins.is_empty() and count == 2 else Rules.classic_starts(count)
	if count == 2:
		if _duel.is_empty():
			_duel = _pair()
		if _duel.size() == 2:
			return _duel.duplicate()
	if _lineup.is_empty():
		_spread()
	return _lineup.slice(0, count)


func _distance(start: int) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(_points.size())
	dist.fill(UNREACHED)
	dist[start] = 0
	var queue := [start]
	var cursor := 0
	while cursor < queue.size():
		var at: int = queue[cursor]
		cursor += 1
		for to in _adj[at]:
			# A neutral Beacon cannot connect two settlements.
			if to != GOAL and dist[to] == UNREACHED:
				dist[to] = dist[at] + 1
				queue.append(to)
	return dist


func _grade(tiles: PackedByteArray, ferries: Dictionary):
	# Count dry cells in the actual starting circle once per terrain offset.
	# A narrow peninsula and a large flat meadow can be the same distance
	# from the objective, but the latter has much more room to grow.
	var step := _scale * Rules.CELL
	var footprint := {}
	var area := 0
	for y in range(-17, 18):
		for x in range(-17, 18):
			var p := Vector2(x, y)
			if _scale % 2 == 0:
				p += Vector2(.5, .5)
			if p.length_squared() > 16.5 * 16.5:
				continue
			var offset := Vector2i((p / _scale + Vector2(.5, .5)).floor())
			footprint[offset] = footprint.get(offset, 0) + 1
			area += 1
	var yields := PackedByteArray()
	var combined := PackedByteArray()
	for i in _points.size():
		var cell := Vector2i((_points[i] / step).floor())
		var tile := tiles[cell.y * Rules.BASE_GRID.x + cell.x]
		var food: bool = i in Rules.CROPS if i <= GOAL else tile in [1, 4]
		yields.append(1 if food else 2)
		var dry := 0
		for offset in footprint:
			var q: Vector2i = cell + offset
			if (
				q.x >= 0
				and q.y >= 0
				and q.x < Rules.BASE_GRID.x
				and q.y < Rules.BASE_GRID.y
				and tiles[q.y * Rules.BASE_GRID.x + q.x]
			):
				dry += footprint[offset]
		var share := float(dry) / area
		_quality.append(0. if share >= .85 else -10. - (.85 - share) * 25.)
	for i in _points.size():
		var roads := 0
		var mix := 0
		for to in _adj[i]:
			if to == GOAL:
				continue
			roads += int(not ferries.has(Routes.edge(i, to)))
			mix |= yields[to]
		_roads.append(roads)
		combined.append(mix)
		var exits: int = _adj[i].size() - int(GOAL in _adj[i])
		_quality[i] -= maxi(0, 2 - roads) * 15 + maxi(0, 3 - exits) * 15
	for i in _points.size():
		if combined[i] == 3:
			continue
		var around := combined[i]
		for to in _adj[i]:
			if to == GOAL:
				continue
			for next in _adj[to]:
				if next != i and next != GOAL:
					around |= yields[next]
		_quality[i] -= .5 if around == 3 else 15.


func _pair() -> Array:
	var target: int = {3: 57, 6: 120, 9: 192}[_scale]
	var result := []
	var best := INF
	var beacon: Vector2 = _points[GOAL]
	var pool := []
	for i in _points.size():
		if i == GOAL or _hops[i] < 3:
			continue
		if _quality[i] >= -.5:
			pool.append(i)
	# Give priority to pairs that can reach both resources immediately.
	for i in pool:
		for j in pool:
			if i >= j or (not _twins.is_empty() and j != _twins[i]):
				continue
			var delta := absi(_cost[i] - _cost[j])
			if delta > 12:
				continue
			var a: Vector2 = _points[i]
			var b: Vector2 = _points[j]
			if (a - beacon).dot(b - beacon) >= 0:
				continue
			var loss := 4. * delta + absi(_cost[i] + _cost[j] - 2 * target)
			loss += 4 * absi(_roads[i] - _roads[j]) + 4 * absi(_adj[i].size() - _adj[j].size())
			loss += 9 * maxi(0, absi(_hops[i] - _hops[j]) - 1)
			loss -= 200. * (_quality[i] + _quality[j])
			loss -= a.distance_to(b) / (20. * _scale)
			if loss < best:
				best = loss
				result = [i, j] if a.x <= b.x else [j, i]
	return result


func _spread():
	var target: int = {3: 55, 6: 114, 9: 180}[_scale]
	var gap: int = {3: 2, 6: 4, 9: 6}[_scale]
	var nearest := PackedFloat32Array()
	nearest.resize(_points.size())
	nearest.fill(UNREACHED)
	var ranked := PackedFloat32Array()
	var pairs_checked := {}
	for i in _points.size():
		var mark := _quality[i] - .035 * absi(_cost[i] - target)
		mark -= maxi(0, gap + 1 - _hops[i]) * 5
		if not _twins.is_empty():
			var across: float = _points[i].distance_to(_points[_twins[i]]) / 120.
			mark += minf(0., across - gap) * 12
		ranked.append(mark)
	while _lineup.size() < Rules.capacity(_scale):
		var best := -INF
		var choice := -1
		for i in _points.size():
			if i == GOAL or nearest[i] <= 0:
				continue
			if not _twins.is_empty() and _points[i].x > _scale * 420:
				continue
			var q := nearest[i]
			var score := ranked[i] + 12. * minf(0., q - gap) + .4 * minf(q, 1.4 * gap)
			if score > best:
				best = score
				choice = i
		if choice < 0:
			break
		if not _twins.is_empty() and not pairs_checked.has(choice):
			pairs_checked[choice] = true
			var across: int = _distance(choice)[_twins[choice]]
			if across < gap:
				ranked[choice] -= (gap - across) * 12
				continue
		var group := [choice] if _twins.is_empty() else [choice, _twins[choice]]
		for home in group:
			_lineup.append(home)
			var steps := _distance(home)
			for i in _points.size():
				var pixels: float = _points[i].distance_to(_points[home])
				nearest[i] = minf(nearest[i], minf(steps[i], pixels / 120.))
