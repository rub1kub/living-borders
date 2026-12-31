extends RefCounted
const L = preload("res://i18n/catalog.gd")
## A settlement is a point of interest. The land around it belongs to
## whoever actually reached it, independently of the road graph.
const Grid = preload("res://land_grid.gd")
var grid
var sites: Array
var centres := {}
# Only nearby towns matter when brushing land. Store site IDs by coarse
# block, never a second ownership bitmap for the entire world.
var _blocks := {}
var _wards_for := []
const BLOCK := 72.
const CAPITAL_RADIUS := 65.
const TOWN_RADIUS := 50.
var yields := PackedByteArray()
# Economic units use the original terrain tiles. Claims and ownership use
# individual cells so partially occupied tiles contribute without rounding.
var cells_per_tile := 1
var tile_step := 3
var harvest_threshold := 640


func setup(g):
	var s = g.s
	grid = Grid.new(g.map_data)
	sites = g.positions
	# Physical settlement footprints stay familiar when the world grows.
	var economic_scale = mini(3, g.map_data.scale)
	cells_per_tile = economic_scale * economic_scale
	tile_step = grid.STEP * economic_scale
	harvest_threshold = 640 * cells_per_tile
	s.land = PackedByteArray()
	s.land.resize(grid.COUNT)
	s.land_rev = 1
	s.claims = []
	s.area = []
	for f in g.seats:
		s.area.append([0, 0])
	if g.map_data.classic:
		yields.resize(grid.COUNT)
		for idx in grid.COUNT:
			var i = grid.site(idx)
			if i < 0:
				continue
			yields[idx] = int(not g.is_crop(i) and (s.who[i] < 0 or grid.center(idx).x < sites[i].x))
	else:
		var tiles: PackedByteArray = g.map_data.tiles
		var resources := PackedByteArray()
		resources.resize(tiles.size())
		for idx in tiles.size():
			resources[idx] = int(tiles[idx] in [2, 3, 5])
		yields = grid.expand(resources)
	index_centres()
	var radius = 37.0 if g.map_data.scale == 1 else 5.5 * tile_step
	for f in g.seats:
		for idx in grid.disc(sites[g.capital(f)], radius):
			if centres.has(idx) and s.who[centres[idx]] >= 0 and centres[idx] != g.capital(f):
				continue
			place(s, idx, f)


func index_centres():
	_blocks.clear()
	centres.clear()
	for i in sites.size():
		if i != 20:
			centres[grid.index_of(sites[i])] = i


func _sync_wards(g):
	# A new owner changes the active radius, never the layout of candidate
	# sites. Moving a plot calls index_centres() and invalidates the layout.
	_wards_for = g.s.who
	if not _blocks.is_empty():
		return
	for i in sites.size():
		if i == g.BEACON:
			continue
		var p: Vector2 = sites[i]
		var home: int = g.map_data.capitals.find(i)
		var r := CAPITAL_RADIUS if home >= 0 else TOWN_RADIUS
		var lo := Vector2i((p - Vector2.ONE * r).max(Vector2.ZERO) / BLOCK)
		var hi := Vector2i((p + Vector2.ONE * r) / BLOCK)
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				var block := Vector2i(x, y)
				if not _blocks.has(block):
					_blocks[block] = []
				_blocks[block].append([i, home])


func _garrison(cell: int, f: int, taken := -1, fallen_owner := -1) -> int:
	var pos: Vector2 = grid.center(cell)
	var key := Vector2i(pos / BLOCK)
	if _blocks.has(key):
		for ward in _blocks[key]:
			var who: int = _wards_for[ward[0]]
			if who < 0 or who == fallen_owner or who == f or ward[0] == taken:
				continue
			var r := CAPITAL_RADIUS if who == ward[1] else TOWN_RADIUS
			if pos.distance_squared_to(sites[ward[0]]) <= r * r:
				return who
	return -1


# Ground clicks, rejected brush strokes and blocked roads use one rule.
func nearest_town(g, owner: int, point: Vector2, skip := -1) -> int:
	var best := INF
	var closest := -1
	for town in sites.size():
		if town == skip or town == g.BEACON or g.s.who[town] != owner:
			continue
		var dist: float = point.distance_squared_to(sites[town])
		if dist < best:
			closest = town
			best = dist
	return closest


func guarded(g, f: int, cell: int) -> bool:
	_sync_wards(g)
	return _garrison(cell, f) >= 0


func place(s, idx, f):
	var prev = s.land[idx] - 1
	if prev == f:
		return
	var kind = yields[idx]
	if prev >= 0:
		s.area[prev][kind] -= 1
	if f >= 0:
		s.area[f][kind] += 1
	s.land[idx] = f + 1


func brush() -> float:
	return 11.0 if grid.W == grid.BASE_W else 20.0


# One tap sends a patrol to a compact stretch of unoccupied ground.
# Both the detailed plan and a quick order go through the same host quote.
func sector(point: Vector2) -> PackedVector2Array:
	var idx: int = grid.index_of(point)
	if grid.site(idx) < 0:
		return PackedVector2Array()
	var center: Vector2 = grid.center(idx)
	var perimeter := PackedVector2Array()
	for i in 12:
		var angle := TAU * i / 12.
		var width := tile_step * (7.75 + .4 * sin(angle * 3. + center.x * .03))
		perimeter.append(center + Vector2.from_angle(angle) * width)
	perimeter.append(perimeter[0])
	return perimeter


func preview(g, f, points):
	var s = g.s
	var q = {
		"err": "", "cells": PackedInt32Array(), "town": -1,
		"g": 0, "w": 0, "u": 0, "time": 0, "foreign": false,
		"stroke": false, "blocked": 0
	}
	if points.size() < 2 or points.size() > 192 or not g.alive(f) or s.winner >= 0:
		q.err = L.t("borders.outline_land_along_your_border")
		return q
	var p = s.f[f]
	q.stroke = grid.is_stroke(points, brush())
	var bounds := Rect2(points[0], Vector2.ZERO)
	for pos in points:
		if not pos.is_finite():
			q.err = L.t("borders.draw_a_loop_around_land")
			return q
		bounds = bounds.expand(pos)
	if not q.stroke and bounds.get_area() > grid.STEP * grid.STEP * 235000.0:
		q.err = L.t("borders.smaller")
		return q
	var raw = grid.outline(points, brush())
	if raw.is_empty():
		q.err = L.t("borders.draw_a_loop_around_land")
		return q
	var occupied := {}
	var pending := 0
	for progress in s.claims:
		if progress.f == f:
			pending += progress.cells.size() - progress.next
		for idx in progress.cells:
			occupied[idx] = true
	for job in s.jobs:
		if job.kind in [g.SETTLE, g.MOVE]:
			occupied[grid.index_of(sites[job.b])] = true
	# Patrols only occupy neutral ground. Foreign land is never transferred,
	# even at war. Only a victorious army can take the city's district.
	_sync_wards(g)
	var possible = PackedInt32Array()
	var rival := -1
	var owned = true
	for idx in raw:
		var owner = s.land[idx] - 1
		if owner == f:
			continue
		owned = false
		if owner >= 0:
			q.foreign = true
			rival = owner
			continue
		var guard := _garrison(idx, f)
		if guard >= 0:
			rival = guard
			q.foreign = true
			continue
		if not occupied.has(idx):
			possible.append(idx)
	q.cells = grid.touching(possible, s.land, f)
	q.blocked = possible.size() - q.cells.size()
	if q.cells.is_empty():
		if rival >= 0:
			# Suggest a town for inspection. A rejected brush stroke is never
			# converted to an order, even when its owner is already at war.
			q.town = nearest_town(g, rival, bounds.get_center())
			if g.at_war(f, rival):
				q.err = L.t("borders.garrison")
			elif g.peace(f, rival):
				q.err = L.t("borders.a_truce_still_applies_here")
			else:
				q.err = L.t("war.neutral_land")
		elif owned:
			q.err = L.t("borders.you_already_own_this_land")
		elif possible.is_empty():
			q.err = L.t("rules.order_in_progress")
		else:
			q.err = L.t("borders.overlap_your_land_or_a_dock")
		return q
	# Price only the connected, available land. Charge for the territory
	# already in flight, so splitting one huge order gives no discount.
	var n: float = float(q.cells.size()) / cells_per_tile
	var towns: Array = g._network(f).towns
	var owned_tiles: float = float(s.area[f][0] + s.area[f][1] + pending) / cells_per_tile
	var network := maxi(1, towns.size())
	var overreach := maxf(0., owned_tiles + .5 * n - 550. * network) / (1600. + 600. * network)
	# Price the least supplied cell. The breadth-first order can end at a
	# nearby coast when a long strip also overlaps a more distant border.
	var distance := _farthest(q.cells, towns)
	var span := maxf(0., sqrt(distance) / (tile_step * 32.) - 1.)
	# One compact opening plot leaves room for a charter and a mill.
	var starter: bool = not p.settled and n <= 210. and span < .5
	var cost := 1. if starter else n * (1. + overreach + span * .42) / 135.
	var discount: int = g.perk(f, "claim")
	q.u = maxi(1, ceili(n / 390.))
	q.g = maxi(1, ceili(cost * 100. / (100. + discount)))
	q.w = q.g
	q.time = clampi(4 + ceili(n / 78. + span * 3. + overreach * 2.), 5, 90)
	q.remote = span > 0.5
	if p.g < q.g:
		q.err = L.t("borders.food_shortfall") % (q.g - p.g)
	elif p.w < q.w:
		q.err = L.t("borders.wood_shortfall") % (q.w - p.w)
	elif p.u < q.u:
		q.err = L.t("rules.squads_needed") % q.u
	return q


func _farthest(cells: PackedInt32Array, towns: Array) -> float:
	if towns.is_empty():
		return 0.
	var longest := 0.
	var anchor: Vector2 = sites[towns[0]]
	# Any known town inside the current radius proves this cell cannot
	# increase the maximum. Adjacent cells usually share that witness.
	for idx in cells:
		var p: Vector2 = grid.center(idx)
		var nearest := p.distance_squared_to(anchor)
		if nearest <= longest:
			continue
		for i in towns:
			var dist := p.distance_squared_to(sites[i])
			if dist < nearest:
				anchor = sites[i]
				nearest = dist
				if nearest <= longest:
					break
		longest = maxf(longest, nearest)
	return longest


static func terms(q: Dictionary) -> PackedInt64Array:
	if q.is_empty() or q.err or q.cells.is_empty():
		return PackedInt64Array()
	return PackedInt64Array([q.g, q.w, q.u, q.time, q.cells.size(), hash(q.cells)])


func order(g, f, points, agreed := PackedInt64Array(), budget := -1):
	var q = preview(g, f, points)
	if q.err or (not agreed.is_empty() and agreed != terms(q)):
		return false
	# Bots also leave two squads at home for automatic defence.
	# Use the same quote as the actual payment and wave, without a second raster pass.
	if budget >= 0 and (q.foreign or q.u + 2 > g.s.f[f].u or maxi(q.g, q.w) > budget):
		return false
	var s = g.s
	var p = s.f[f]
	p.settled = true
	p.g -= q.g
	p.w -= q.w
	p.u -= q.u
	# The same wave order is used for preview, authoritative settlement and LAN.
	s.claims.append({"f": f, "units": q.u, "cells": q.cells, "next": 0, "start": s.t, "end": s.t + q.time})
	return true


func step(g):
	_sync_wards(g)
	var s = g.s
	for progress in s.claims.duplicate():
		var f = progress.f
		if not g.alive(f):
			s.claims.erase(progress)
			continue
		var count = progress.cells.size()
		var to = mini(count, floori(float(count) * (s.t - progress.start) / (progress.end - progress.start)))
		for n in range(progress.next, to):
			var idx = progress.cells[n]
			var old = s.land[idx] - 1
			if old >= 0:
				continue
			if _garrison(idx, f) >= 0:
				continue
			# If a new town or a lost border has cut off this patrol,
			# never resume painting on the far side of the obstacle.
			var w: int = grid.W
			if not ((idx % w and s.land[idx - 1] == f + 1)
				or (idx % w < w - 1 and s.land[idx + 1] == f + 1)
				or (idx >= w and s.land[idx - w] == f + 1)
				or (idx < grid.COUNT - w and s.land[idx + w] == f + 1)):
				continue
			place(s, idx, f)
		progress.next = to
		s.land_rev += 1
		if s.t >= progress.end:
			var p = s.f[f]
			p.u = maxi(p.u, mini(g.cap(f), p.u + progress.get("units", 0)))
			s.claims.erase(progress)


# A finished building establishes a local district on connected, vacant
# ground. Do not cross a strait, an enemy strip or a pending patrol.
func built(g, b: Dictionary):
	var s = g.s
	var seed: int = grid.index_of(b.pos)
	if b.f < 0 or seed < 0 or s.land[seed] != b.f + 1 or not g.Works.supplied(g, b, b.f):
		return
	_sync_wards(g)
	var area: PackedInt32Array = grid.disc(b.pos, (9. if b.kind == g.Works.FORT else 6.) * tile_step)
	var free := PackedInt32Array()
	var blocked := {}
	for pending in s.claims:
		if pending.f != b.f:
			for cell in pending.cells:
				blocked[cell] = true
	for task in s.jobs:
		if task.f != b.f and task.kind in [g.SETTLE, g.MOVE]:
			blocked[grid.index_of(sites[task.b])] = true
	for idx in area:
		if s.land[idx] in [0, b.f + 1] and not blocked.has(idx) and _garrison(idx, b.f) < 0:
			free.append(idx)
	var before: int = s.area[b.f][0] + s.area[b.f][1]
	_claim(s, grid.touching(free, s.land, b.f, seed), b.f, true)
	if before != s.area[b.f][0] + s.area[b.f][1]:
		s.land_rev += 1


# Before an order and at resolution we use the same origin and the same
# unique set of gains. No temporary writes to the live map or country totals.
func capture_preview(g, i: int, f: int, source := -1) -> PackedInt32Array:
	if i < 0 or i >= sites.size() or i == g.BEACON or g.s.who[i] < 0 or g.s.who[i] == f:
		return PackedInt32Array()
	if source < 0:
		source = g.route(f, i)
	if source < 0 or source >= sites.size():
		return PackedInt32Array()
	return _conquest(g, i, f, source, g.s.who[i])


func _conquest(g, i: int, f: int, source: int, previous: int) -> PackedInt32Array:
	# The last dry reach occupies the road first. The district flood cannot
	# jump across it. The wider corridor only acquires free, unguarded land.
	var gained := {}
	for cell in g.front_access.approach(g, f, source, i, previous):
		gained[cell] = true
	for cell in _district(g, i, f, previous, gained):
		if g.s.land[cell] != f + 1:
			gained[cell] = true
	# At preview time the defeated capital and its wards still exist. Its
	# holdings will be neutral before the victor lays out the supply road.
	var defeated := previous if i == g.capital(previous) else -1
	for cell in _corridor(g, source, i):
		if gained.has(cell):
			continue
		var holder: int = g.s.land[cell] - 1
		if (holder < 0 or holder == defeated) and _garrison(cell, f, i, defeated) < 0:
			gained[cell] = true
	return PackedInt32Array(gained.keys())


func _district(g, i: int, f: int, previous := -1, road := {}) -> PackedInt32Array:
	var captured := previous >= 0
	var s = g.s
	var center: Vector2 = sites[i]
	# A captured town takes its surrounding district with it. Only the two
	# belligerents are affected. Stop at the watershed of the next settlement.
	var radius: float = 32.0 if g.map_data.scale == 1 else 49.0
	if captured:
		radius *= 1.7
	var neighbours := []
	for k in sites.size():
		if k == i or s.who[k] < 0 or k == g.BEACON:
			continue
		if captured and i == g.capital(previous) and s.who[k] == previous:
			continue
		if center.distance_squared_to(sites[k]) < radius * radius * 4:
			neighbours.append(sites[k])
	_sync_wards(g)
	var area: PackedInt32Array = grid.disc(center, radius)
	var seed: int = grid.index_of(center)
	var cells := PackedInt32Array([seed])
	for idx in area:
		var holder: int = s.land[idx] - 1
		if idx == seed or road.has(idx) or (holder >= 0 and (not captured or holder != previous)):
			continue
		if not captured and _garrison(idx, f) >= 0:
			continue
		if neighbours.is_empty():
			cells.append(idx)
			continue
		var p: Vector2 = grid.center(idx)
		var d := p.distance_squared_to(center)
		var local := true
		for other in neighbours:
			if p.distance_squared_to(other) <= d:
				local = false
				break
		if local:
			cells.append(idx)
	# Do not let a charter jump a channel or claim a detached island.
	return grid.touching(cells, s.land, f, seed)


# Districts and their supply corridors claim mostly empty ground. Apply
# the harvest totals once per batch. Conquests still debit the old owner.
func _claim(s, cells: PackedInt32Array, f: int, corridor: bool):
	var land: PackedByteArray = s.land
	var taken := 0
	var timber := 0
	for idx in cells:
		if land[idx]:
			if not corridor:
				place(s, idx, f)
			continue
		if corridor and _garrison(idx, f) >= 0:
			continue
		land[idx] = f + 1
		timber += yields[idx]
		taken += 1
	s.area[f][0] += taken - timber
	s.area[f][1] += timber


func _corridor(g, source: int, i: int) -> PackedInt32Array:
	if source == g.BEACON or g.cross(source, i):
		return PackedInt32Array()
	var center: Vector2 = sites[i]
	var a: Vector2 = sites[source]
	var v := a.direction_to(center).orthogonal()
	# Vary the width of a supply corridor by its distance to each town.
	var points := PackedVector2Array()
	var width := 15. if g.map_data.scale == 1 else 25.
	for k in 14:
		var u := (k if k <= 6 else 13 - k) / 6.
		var sway := 3.0 * sin(PI * u) * sin(float(i) + u * 4.)
		var side := 1. if k <= 6 else -1.
		points.append(a.lerp(center, u) + v * (sway + side * width * (1.4 - .5 * sin(PI*u))))
	return grid.polygon(points)


func settled(g, j, previous: int = -1):
	if j.b == g.BEACON:
		return
	if j.kind == g.ATTACK and previous >= 0:
		_claim(g.s, _conquest(g, j.b, j.f, j.a, previous), j.f, false)
	else:
		_claim(g.s, _district(g, j.b, j.f), j.f, false)
		_claim(g.s, _corridor(g, j.a, j.b), j.f, true)
	g.s.land_rev += 1


func fallen(s, f):
	# Let PackedByteArray skip the other countries' land in native code.
	var idx: int = s.land.find(f + 1)
	while idx >= 0:
		place(s, idx, -1)
		idx = s.land.find(f + 1, idx + 1)
	s.land_rev += 1
