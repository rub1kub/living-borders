extends RefCounted
const L = preload("res://i18n/catalog.gd")
## A settlement is a point of interest. The land around it belongs to
## whoever actually reached it, independently of the road graph.
const Grid = preload("res://land_grid.gd")
var grid
var sites: Array
var centres := {}
var yields := PackedByteArray()
# Economic units use the original terrain tiles. Claims and ownership use
# individual cells so partially occupied tiles contribute without rounding.
var cells_per_tile := 1
var tile_step := 3
var harvest_threshold := 360


func setup(g):
	var s = g.s
	grid = Grid.new(g.map_data)
	sites = g.map_data.sites
	# Physical settlement footprints stay familiar when the world grows.
	var economic_scale = mini(3, g.map_data.scale)
	cells_per_tile = economic_scale * economic_scale
	tile_step = grid.STEP * economic_scale
	harvest_threshold = 360 * cells_per_tile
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
	for i in sites.size():
		if i != g.BEACON:
			centres[grid.index_of(sites[i])] = i
	var radius = 37.0 if g.map_data.scale == 1 else 5.5 * tile_step
	for f in g.seats:
		for idx in grid.disc(sites[g.capital(f)], radius):
			if centres.has(idx) and centres[idx] != g.capital(f):
				continue
			place(s, idx, f)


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


func preview(g, f, points):
	var s = g.s
	var p = s.f[f]
	var q = {
		"err": "",
		"cells": PackedInt32Array(),
		"towns": [],
		"g": 0,
		"w": 0,
		"u": 0,
		"time": 0,
		"foreign": false,
		"sea": false,
		"gain": [0, 0]
	}
	if points.size() < 3 or points.size() > 192 or not g.alive(f) or s.winner >= 0:
		q.err = L.t("borders.outline_land_along_your_border")
		return q
	var raw = grid.polygon(points)
	if raw.is_empty():
		q.err = L.t("borders.draw_a_loop_around_land")
		return q
	var occupied = {}
	for progress in s.claims:
		for idx in progress.cells:
			occupied[idx] = true
	var possible = PackedInt32Array()
	var water_seeds = []
	var protected_land = false
	var owned = true
	for idx in raw:
		var owner = s.land[idx] - 1
		if owner != f:
			owned = false
		if owner != f and owner >= 0 and (s.t < 50 or g.peace(f, owner)):
			protected_land = true
			continue
		if occupied.has(idx) and owner != f:
			continue
		possible.append(idx)
		if centres.has(idx):
			var i = centres[idx]
			var a = g.route(f, i)
			if a >= 0 and g.cross(a, i) and s.who[i] != f:
				water_seeds.append(idx)
	# An established ferry route can supply a landing at a port across the water.
	var source: PackedByteArray = s.land
	if water_seeds:
		source = source.duplicate()
		for idx in water_seeds:
			source[idx] = f + 1
	for idx in grid.touching(possible, source, f):
		var owner = s.land[idx] - 1
		# A caravan can return to its old foundation on land we still own.
		if owner == f and not (centres.has(idx) and s.who[centres[idx]] < 0):
			continue
		if owner >= 0 and owner != f:
			q.foreign = true
		q.cells.append(idx)
		q.gain[yields[idx]] += 1
		if centres.has(idx):
			var town = centres[idx]
			if s.who[town] != f:
				q.towns.append(town)
	if q.cells.is_empty():
		if protected_land:
			q.err = L.t("borders.a_truce_still_applies_here")
		elif owned:
			q.err = L.t("borders.you_already_own_this_land")
		else:
			q.err = L.t("borders.overlap_your_land_or_a_dock")
		return q
	var n = float(q.cells.size()) / cells_per_tile
	q.time = clampi(3 + ceili(n / 105.), 4, 12)
	var units = ceili(n / 320.)
	q.g = units
	q.w = units
	var orders = []
	for i in q.towns:
		var kind = g.SETTLE if s.who[i] < 0 else g.ATTACK
		var price = g.rate(f, i, kind)
		if price.err:
			q.err = g.title(i) + " · " + price.err
			return q
		q.g += price.g
		q.w += price.w
		q.u += price.u
		orders.append([i, kind, price])
		q.time = maxi(q.time, price.time)
		if g.cross(price.a, i):
			q.sea = true
	if q.towns:
		q.g -= 1
		q.w -= 1
	elif q.foreign:
		q.u = maxi(1, ceili(n / 450.))
	if p.g < q.g:
		q.err = L.t("borders.food_shortfall") % (q.g - p.g)
	elif p.w < q.w:
		q.err = L.t("borders.wood_shortfall") % (q.w - p.w)
	elif p.u < q.u:
		q.err = L.t("borders.squad_shortfall") % (q.u - p.u)
	q.orders = orders
	return q


func order(g, f, points):
	var q = preview(g, f, points)
	if q.err:
		return false
	var s = g.s
	var p = s.f[f]
	p.g -= q.g
	p.w -= q.w
	p.u -= q.u
	for job in q.orders:
		g.start_job(f, job[1], job[0], 0, job[2], true)
	# The same wave order is used for preview, authoritative settlement and LAN.
	s.claims.append({"f": f, "cells": q.cells, "next": 0, "start": s.t, "end": s.t + q.time})
	return true


func step(g):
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
			if old >= 0 and old != f and (s.t < 50 or g.peace(f, old)):
				continue
			if centres.has(idx) and s.who[centres[idx]] != f:
				continue
			place(s, idx, f)
		progress.next = to
		s.land_rev += 1
		if s.t >= progress.end:
			s.claims.erase(progress)


func settled(g, j):
	var s = g.s
	var f: int = j.f
	var i: int = j.b
	if i == g.BEACON:
		return
	place(s, grid.index_of(sites[i]), f)
	if not j.get("drawn", false):
		# Delegated expansion follows a narrow road, then fills the land
		# immediately around the houses. Never paint an entire province.
		var radius := 24.0 if g.map_data.scale == 1 else 3.5 * tile_step
		var cells: PackedInt32Array = grid.disc(sites[i], radius)
		if j.a != g.BEACON and not g.cross(j.a, i):
			var a: Vector2 = sites[j.a]
			var b: Vector2 = sites[i]
			var v := a.direction_to(b).orthogonal() * 12.
			cells.append_array(grid.polygon(PackedVector2Array([a - v, a + v, b + v, b - v])))
		# Only the centre above can change hands. The surrounding land is
		# neutral or left alone, so count each new cell once, including overlaps.
		var land: PackedByteArray = s.land
		var owners: Array = s.who
		var owner: int = f + 1
		var food := 0
		var wood := 0
		for idx in cells:
			if land[idx] or (centres.has(idx) and owners[centres[idx]] != f):
				continue
			land[idx] = owner
			if yields[idx]:
				wood += 1
			else:
				food += 1
		s.area[f][0] += food
		s.area[f][1] += wood
	s.land_rev += 1


func fallen(s, f):
	# Let PackedByteArray skip the other countries' land in native code.
	var idx: int = s.land.find(f + 1)
	while idx >= 0:
		place(s, idx, -1)
		idx = s.land.find(f + 1, idx + 1)
	s.land_rev += 1
