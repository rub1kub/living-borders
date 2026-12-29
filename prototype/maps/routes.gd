extends RefCounted
## Build a connected network of short roads. All ties use site number so the
## route graph is reproducible on the host and on machines joining a match.
const Rules = preload("res://match_rules.gd")
const KEY_STRIDE := 1024


static func edge(a: int, b: int) -> int:
	return mini(a, b) * KEY_STRIDE + maxi(a, b)


static func mirrors(sites: Array, size_scale: int) -> PackedInt32Array:
	var ids := {}
	for i in sites.size():
		ids[sites[i]] = i
	var result := PackedInt32Array()
	for i in sites.size():
		if i == Rules.BEACON:
			result.append(i)
			continue
		var other := Vector2(size_scale * 840 - sites[i].x, sites[i].y)
		if not ids.has(other) or ids[other] == Rules.BEACON:
			return PackedInt32Array()
		result.append(ids[other])
	return result


static func build(sites: Array, size_scale: int, kind: String) -> Array:
	var links := []
	var added := {}
	var sectors := []
	var gates := []
	var twins := mirrors(sites, size_scale) if kind == "wall" else PackedInt32Array()
	var wall := not twins.is_empty()
	var split := float(size_scale * 420)
	var channels := [37, 80, 122]
	var sides := [[], []]
	for i in sites.size():
		if i == Rules.BEACON:
			continue
		sides[int(wall and sites[i].x >= split)].append(i)
	_connect(sides[0], sites, links, added)
	if wall:
		# Reflect the complete network, including equal-distance choices
		# where numeric IDs alone could favour a different road.
		for j in links.size():
			var road = links[j]
			_link(links, added, twins[road[0]], twins[road[1]])
		for y in channels:
			var pass_center := Vector2(split, (y + 0.5) * size_scale * 3)
			var town := _nearest(sites, sides[0], pass_center)
			_link(links, added, town, twins[town])
		# Even numbers of landings, paired across the same three passes.
		var bank: Array = sides[0].duplicate()
		for offset in [0, -6, 6] if size_scale >= 6 else [-6, 6]:
			var goal := Vector2(split, sites[Rules.BEACON].y + offset * size_scale * 3)
			var gate := _nearest(sites, bank, goal)
			bank.erase(gate)
			_link(links, added, gate, Rules.BEACON)
			_link(links, added, twins[gate], Rules.BEACON)
		return links
	# Ports serve different approaches. No town can rely on the Beacon for
	# its only road. In a narrow strait the nearest shores take priority.
	var goal: Vector2 = sites[Rules.BEACON]
	var choices := PackedInt64Array()
	for i in sites.size():
		if i != Rules.BEACON:
			choices.append(roundi(sites[i].distance_squared_to(goal)) * KEY_STRIDE + i)
	choices.sort()
	var limit := 4 if size_scale <= 3 else 6
	for rank in choices:
		var id := rank % KEY_STRIDE
		var b: Vector2 = sites[id] - goal
		var part := floori((b.angle() + PI) * limit / TAU) % limit
		if part in sectors:
			continue
		if gates.size() >= 3 and rank > choices[limit - 1] * 3:
			break
		gates.append(id)
		sectors.append(part)
		if gates.size() == limit:
			break
	for rank in choices:
		if gates.size() >= 4:
			break
		var id := rank % KEY_STRIDE
		if id not in gates:
			gates.append(id)
	for id in gates:
		_link(links, added, id, Rules.BEACON)
	return links


static func _nearest(sites: Array, ids: Array, point: Vector2) -> int:
	var best := INF
	var choice := -1
	for i in ids:
		var d: float = sites[i].distance_squared_to(point)
		if d < best:
			best = d
			choice = i
	return choice


static func _link(links: Array, added: Dictionary, a: int, b: int):
	if a < 0 or b < 0 or a == b:
		return
	var key := edge(a, b)
	if not added.has(key):
		links.append([mini(a, b), maxi(a, b)])
		added[key] = true


static func _connect(ids: Array, sites: Array, links: Array, added: Dictionary):
	# Prim's tree bridges islands without straight roads spanning a continent.
	# A second pass adds short alternative routes and removes near-collinear
	# shortcuts. Native packed-array sorting keeps this cheap for 540 sites.
	var costs := PackedFloat64Array()
	var prev := PackedInt32Array()
	costs.resize(sites.size())
	costs.fill(INF)
	prev.resize(sites.size())
	prev.fill(-1)
	var current: int = ids.front()
	for _step in ids.size():
		if current < 0:
			break
		costs[current] = -1.
		_link(links, added, current, prev[current])
		var best := INF
		var next := -1
		var p: Vector2 = sites[current]
		var neighbours := PackedInt64Array()
		for other in ids:
			if other == current:
				continue
			var d := p.distance_squared_to(sites[other])
			neighbours.append(roundi(d) * KEY_STRIDE + other)
			if costs[other] < 0:
				continue
			if d < costs[other]:
				costs[other] = d
				prev[other] = current
			if costs[other] < best:
				best = costs[other]
				next = other
		neighbours.sort()
		var angles := PackedVector2Array()
		for slot in mini(8, neighbours.size()):
			if angles.size() >= 3 or (angles.size() >= 2 and neighbours[slot] > neighbours[0] * 3):
				break
			var id := neighbours[slot] % KEY_STRIDE
			var v := p.direction_to(sites[id])
			var distinct := true
			for dir in angles:
				if v.dot(dir) > .71:
					distinct = false
					break
			if distinct:
				_link(links, added, current, id)
				angles.append(v)
		current = next


static func crossings(sites: Array, tiles: PackedByteArray, scale: int, edges: Array) -> Dictionary:
	var waterways := {}
	var step := scale * Rules.CELL
	for pair in edges:
		var a = pair[0]
		var b = pair[1]
		var count := ceili(sites[a].distance_to(sites[b]) / 2.)
		for n in range(1, count):
			var p: Vector2 = sites[a].lerp(sites[b], n / float(count))
			if not tiles[floori(p.y / step) * Rules.BASE_GRID.x + floori(p.x / step)]:
				waterways[edge(a, b)] = true
				break
	return waterways
