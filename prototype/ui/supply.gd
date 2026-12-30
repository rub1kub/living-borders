extends RefCounted
## Reconnection hints use the live road graph (including hand-placed towns).
## A single crossing may touch several isolated districts. Each counts once.
var _network := {}
var _links := {}
var _gain := {}
var cut := 0


func sync(g, seat: int):
	var network: Dictionary = g._network(seat)
	# Game drops this object on a change of owner or road layout. Diplomacy
	# and physical clearance are checked separately at the time of use.
	if is_same(network, _network):
		return
	_network = network
	cut = 0
	_links.clear()
	_gain.clear()
	if not g.alive(seat):
		return
	for i in g.s.who.size():
		if i == g.BEACON or g.s.who[i] != seat or network.linked[i] or _links.has(i):
			continue
		var component := [i]
		var crossings := {}
		_links[i] = crossings
		var cursor := 0
		while cursor < component.size():
			var town: int = component[cursor]
			cursor += 1
			for j in g.adj[town]:
				if j == g.BEACON:
					continue
				if g.s.who[j] == seat:
					if not network.linked[j] and not _links.has(j):
						_links[j] = crossings
						component.append(j)
				elif g.s.who[j] >= 0 and _next_to_road(g, j):
					crossings[j] = true
		cut += component.size()
		for target in crossings:
			_gain[target] = _gain.get(target, 0) + component.size()


func _next_to_road(g, town: int) -> bool:
	for neighbour in g.adj[town]:
		if _network.linked[neighbour]:
			return true
	return false


func restored(g, seat: int, town: int) -> int:
	sync(g, seat)
	return _gain.get(town, 0)


func possible(g, seat: int, target: int) -> bool:
	if not _gain.has(target):
		return false
	var other: int = g.s.who[target]
	if not g.at_war(seat, other) and not g.can_declare(seat, other):
		return false
	var job: Dictionary = g.job_at(target)
	if job and (job.kind != g.ATTACK or job.f != seat):
		return false
	return g.route(seat, target) >= 0


func crossing(g, seat: int, town: int) -> int:
	sync(g, seat)
	var best := -1
	var top := -1
	for target in _links.get(town, {}):
		if not possible(g, seat, target):
			continue
		# Prefer an existing war to opening a new front. Then prefer the
		# crossing that would restore the most towns, with stable tie breaks.
		var score: int = _gain[target] + (g.s.who.size() if g.at_war(seat, g.s.who[target]) else 0)
		if score > top or (score == top and target < best):
			best = target
			top = score
	return best
