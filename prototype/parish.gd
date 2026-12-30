extends RefCounted
## The first six work sites match Hearth.role. The housing lots fill outwards.
const H = preload("res://hearth.gd")
const Units = preload("res://sprite_scale.gd")
const WORK = ["stack", "logs", "wagon", "market", "fire", "hive", "well"]
const OUTBOUND = [0, 5, 5, 1, 2, 0]
const RETURNING = [3, 4, 5, 1, 2, 0]
const LAYOUT = [
	Vector2(-39, 18),
	Vector2(40, 13),
	Vector2(20, 24),
	Vector2(-17, 26),
	Vector2(2, 16),
	Vector2(40, 29),
	Vector2(-23, 10)
]
const WIDTHS = [8, 6, 6, 9, 4, 4, 5]
const WING_POSTS := [Vector2(-23, -27), Vector2(27, -17), Vector2(31, -20)]
# A broad market square, a long wharf and stepped lanes on the hillside.
# Each pattern keeps a dry fallback if a freely chosen plot is too narrow.
const YARDS := [
	LAYOUT,
	[Vector2(-37, 36), Vector2(37, 34), Vector2(28, 14), Vector2(-30, 14), Vector2(8, 24), Vector2(-12, 39), Vector2(-9, 22)],
	[Vector2(-43, 16), Vector2(43, 14), Vector2(-22, 17), Vector2(21, 15), Vector2(-4, 15), Vector2(53, 2), Vector2(8, 16)],
	[Vector2(-40, 22), Vector2(44, 20), Vector2(22, 31), Vector2(7, 16), Vector2(-14, 30), Vector2(36, 6), Vector2(-18, 14)]
]
var borough = preload("res://borough.gd").new()
var trades := preload("res://trades.gd").new()
# Reserve the actual bends of the roads and the lanes walked by residents.
# Each bit is one possible centre of a house, expanded for half its footprint.
const SIDE := 84
const AREA := Rect2i(0, 0, SIDE * 2 + 1, SIDE * 2 + 1)
const LOT := Units.LOT
const ROAD_GAP := LOT + Vector2i(3, 3)
const LIMIT := 21
const SHIFTS := [
	Vector2i.ZERO, Vector2i(0, -4), Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4),
	Vector2i(-5, 5), Vector2i(5, 5), Vector2i(5, -5), Vector2i(-5, -5)
]

var art = {}
var _bounds := {}
var _houses_by_texture := {}
var spots = []
var _offsets: Array[Vector2] = []
var _extra: Array[Vector2] = []
var _blocks := []
var _routes := {}
var _supply := {}
var _revision := -1
var _works := 0
static var _dry_bay := BitMap.new()
var _ridges: BitMap
var _standards := {}
var _session_id := 0
var actors = []
var _foreground := []
var tick := 0.
var dusk := 0.


func _load_art():
	for s in [
		"hut0",
		"hut1",
		"hut2",
		"hut3",
		"market",
		"fire0",
		"fire1",
		"fire2",
		"logs",
		"wagon",
		"scaff",
		"hive",
		"well",
		"stack"
	]:
		art[s] = load("res://art/craft/" + s + ".png")
	for j in 6:
		for k in 2:
			var s = "villager%d_%d" % [j, k]
			art[s] = load("res://art/craft/" + s + ".png")
	for key in art:
		var size: Vector2 = Units.PERSON if key.begins_with("villager") else Units.PROPS.get(key, art[key].get_size())
		_bounds[key] = Units.bounds(Vector2.ZERO, size)


func setup(sea):
	spots.clear()
	actors.clear()
	_foreground.clear()
	if art.is_empty():
		_load_art()
		# Shared by regular shipments, settling convoys and travelling camps.
		sea.sprites.cart = Units.cart(sea.sprites.cart)
		for key in ["person0", "person1"]:
			sea.sprites[key] = Units.guard(sea.sprites[key])
	spots.resize(sea.sites.size())
	_standards.clear()
	_session_id = 0
	_routes.clear()
	_revision = -1
	_works = 0
	_ridges = sea.terrain.get_meta(sea.Landscape.Ridges.TAG) if sea.terrain.has_meta(sea.Landscape.Ridges.TAG) else null
	if sea.classic and not _dry_bay.get_size().x:
		var bay: Image = sea.terrain.get_image()
		_dry_bay.create_from_image_alpha(sea._coast, 0.)
		# This hand-painted map predates terrain tiles. Grey and white
		# mountain faces must be excluded at the eaves, not just the door.
		var margin: Vector2i = sea.Landscape.MARGIN
		for y in range(margin.y, bay.get_height() - margin.y):
			for x in range(margin.x, bay.get_width() - margin.x):
				if _dry_bay.get_bit(x, y):
					var c := bay.get_pixel(x, y)
					# Firs and fence shadows are also blue, but greener and
					# much darker than the basalt, shale and snow swatches.
					if (c.r8 >= 45 and c.b8 >= 63 and c.b8 >= c.g8 - 7 and absi(c.r8 - c.g8) <= 14
							or c.r8 >= 185 and c.b8 >= 155 and c.b > c.g * .78):
						_dry_bay.set_bit(x, y, false)
	if _offsets.is_empty():
		for a in range(-16, 17, 4):
			for b in range(-16, 17, 4):
				_offsets.append(Vector2(a, b))
		_offsets.sort_custom(func(a, b): return a.length_squared() < b.length_squared())
		# Coastal fallback sites on the flanks or further inland.
		for y in [12, 24, 36, 48, 0, -12]:
			for x in [0, -14, 14, -28, 28, -42, 42, -56, 56]:
				_extra.append(Vector2(x, y))
		for pattern in YARDS.size():
			var blocks: Array[Vector2i] = []
			for row in range(-4, 5):
				for col in range(-4, 5):
					var q := Vector2i(col * 18, row * 18)
					match pattern:
						0: q.x += posmod(row * 7, 13) - 6
						1: q += Vector2i(signi(col) * 2, signi(row) * 2)
						2: q.y += posmod(col * 5, 11) - 5
						3: q += Vector2i(posmod(row, 2) * 9, -3 * col)
					if q.length_squared() < SIDE * SIDE:
						blocks.append(q)
			blocks.sort_custom(func(a, b): return a.length_squared() < b.length_squared())
			_blocks.append(blocks)


# A freely placed village can straddle several of the original map regions.
func solid(sea, _i, p: Vector2) -> bool:
	return (p.is_finite() and p.x >= 0 and p.y >= 0
		and p.x < sea.world_size.x and p.y < sea.world_size.y and not sea._water(Vector2i(p)))


func _walkable(sea, i, p: Vector2) -> bool:
	var idx: int = sea.model.frontier.grid.index_of(p)
	var f: int = sea.model.s.who[i]
	if idx < 0 or f < 0 or sea.model.s.land[idx] != f + 1:
		return false
	var q := Vector2i(p)
	if sea.classic:
		return _dry_bay.get_bitv(q + sea.Landscape.MARGIN)
	if _ridges and _ridges.get_bitv((q + sea.Landscape.MARGIN) / 3):
		return false
	var tile: int = sea._tiles[q.y / sea.cell_size * sea.GRID.x + q.x / sea.cell_size]
	return tile != sea.Landscape.WATER and tile != sea.Landscape.ROCK


# Keep both neighbours on their own side of the bisector, even when the other
# yard has never entered the view. Reserve the other town's actual core too.
func _room(q: Vector2, half: Vector2, borders: Array) -> bool:
	for border in borders:
		var normal: Vector2 = border[0]
		if q.dot(normal) + half.dot(normal.abs()) >= border[1]:
			return false
		if border[2].intersects(Rect2(q - half, half * 2)):
			return false
	return true


func _dry(sea, q: Vector2, half: Vector2i) -> bool:
	var a := Vector2i(q) - half
	var b := Vector2i(q) + half
	if a.x < 0 or a.y < 0 or b.x >= sea.world_size.x or b.y >= sea.world_size.y:
		return false
	if not sea.classic:
		if _ridges:
			var lo: Vector2i = (a + sea.Landscape.MARGIN) / 3
			var hi: Vector2i = (b + sea.Landscape.MARGIN) / 3
			for y in range(lo.y, hi.y + 1):
				for x in range(lo.x, hi.x + 1):
					if _ridges.get_bit(x, y):
						return false
		a /= sea.cell_size
		b /= sea.cell_size
		for y in range(a.y, b.y + 1):
			for x in range(a.x, b.x + 1):
				var tile: int = sea._tiles[y * sea.GRID.x + x]
				if not tile or tile == sea.Landscape.ROCK:
					return false
		return true
	a += sea.Landscape.MARGIN
	b += sea.Landscape.MARGIN
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			if not _dry_bay.get_bit(x, y):
				return false
	return true


# The owner grid is finer than the terrain. A single missing corner invalidates
# a lot, even on a narrow spit with dry ground under all four corners.
func _owned(sea, i: int, q: Vector2, half: Vector2i) -> bool:
	var grid = sea.model.frontier.grid
	var f: int = sea.model.s.who[i] + 1
	var land: PackedByteArray = sea.model.s.land
	var start: int = grid.index_of(q - Vector2(half))
	var stop: int = grid.index_of(q + Vector2(half))
	if not f or start < 0 or stop < 0 or land[start] != f or land[stop] != f:
		return false
	var width: int = 1 + stop % grid.W - start % grid.W
	for row in range(start, stop + 1, grid.W):
		for idx in range(row, row + width):
			if land[idx] != f:
				return false
	return _dry(sea, q, half)


# A distant conquest can change land_rev on a 540-town map.
# Copy only the rows under this neighbourhood, once per revision in view.
func _neighbourhood(sea, p: Vector2) -> PackedByteArray:
	var grid = sea.model.frontier.grid
	var land: PackedByteArray = sea.model.s.land
	var lo := (Vector2i(p) - Vector2i(SIDE, SIDE)).max(Vector2i.ZERO)
	var hi := (Vector2i(p) + Vector2i(SIDE, SIDE)).min(Vector2i(sea.world_size) - Vector2i.ONE)
	lo /= grid.STEP
	hi /= grid.STEP
	var sample := PackedByteArray()
	for y in range(lo.y, hi.y + 1):
		sample.append_array(land.slice(y * grid.W + lo.x, y * grid.W + hi.x + 1))
	return sample


# Cache the walked path together with the building. The bend joins the lane
# in front of the doors. Test the whole lane, including concave shorelines.
func _lane(sea, i, start: Vector2, stop: Vector2, outer: bool, local := false) -> PackedVector2Array:
	var bend := start.lerp(stop, .5)
	if outer:
		bend = Vector2(stop.x, start.y + 9)
	else:
		bend.y = minf(bend.y, start.y + 6)
	for mid in [bend.round(), start.lerp(stop, .5).round()]:
		var route := PackedVector2Array([start, mid, stop])
		var dry := true
		for k in 2:
			var a := route[k]
			var b := route[k + 1]
			var steps := maxi(1, ceili(a.distance_to(b)))
			for j in range(1, steps + 1):
				var step := a.lerp(b, float(j) / steps).round()
				if not (_walkable(sea, i, step) if local else solid(sea, i, step)):
					dry = false
					break
			if not dry:
				break
		if dry:
			return route
	return PackedVector2Array()


func _block(mask: BitMap, box: Rect2i):
	if AREA.intersects(box):
		mask.set_bit_rect(AREA.intersection(box), true)


# Use the same spatial bins as Sea. Baking an entire map-sized collision
# buffer or scanning every road once per town stalls the largest worlds.
func _route_index(sea):
	_routes.clear()
	_revision = sea.model.plot_revision
	for route in sea.paths.values():
		sea._index_area(_routes, Rect2i(route.bounds.grow(SIDE)), route)
		# A newly founded settlement can move one end of a painted atlas road.
		if route.index >= sea.map_data.edges.size():
			continue
		var a: Vector2 = sea.map_data.sites[route.from]
		var b: Vector2 = sea.map_data.sites[route.to]
		if a == route.a and b == route.b:
			continue
		var bounds := Rect2(a, b - a).abs().grow(28)
		var original := {
			"a": a, "b": b, "index": route.index, "bounds": bounds, "steps": maxi(1, roundi(a.distance_to(b)))
		}
		sea._index_area(_routes, Rect2i(bounds.grow(SIDE)), original)


func _streets(sea, p: Vector2, roads: Array, occupied: Array) -> BitMap:
	var mask := BitMap.new()
	mask.create(AREA.size)
	var origin := Vector2i(p) - Vector2i(SIDE, SIDE)
	for box in occupied:
		_block(mask, Rect2i(box.position - Vector2(origin + LOT), box.size + Vector2(LOT * 2)))
	for way in roads:
		for k in range(1, way.size()):
			var a: Vector2 = way[k - 1]
			var b: Vector2 = way[k]
			var steps := maxi(1, ceili(a.distance_to(b) / 4.))
			for n in steps + 1:
				var xy := Vector2i(a.lerp(b, float(n) / steps).round()) - origin
				_block(mask, Rect2i(xy - ROAD_GAP, ROAD_GAP * 2 + Vector2i.ONE))
	var area := Rect2(origin, AREA.size)
	if _revision != sea.model.plot_revision:
		_route_index(sea)
	for route in _routes.get(Vector2i(p) / sea.BLOCK, []):
		if not route.bounds.intersects(area):
			continue
		var near := Geometry2D.get_closest_point_to_segment(p, route.a, route.b)
		if p.distance_squared_to(near) > 145. * 145.:
			continue
		var at := roundi(near.distance_to(route.a))
		var length: int = route.steps
		for k in range(maxi(0, at - 136), mini(length, at + 136) + 1, 4):
			var point: Vector2 = sea._path_point(route, float(k) / length)
			_block(mask, Rect2i(Vector2i(point) - origin - ROAD_GAP, ROAD_GAP * 2 + Vector2i.ONE))
	return mask


# Nearest rows fill first. Vary the setbacks a little, leaving a strip of dirt
# below every door. A smaller town can keep growing on the inland side.
func _lots(sea, i, p: Vector2, plan, occupied, borders):
	var side: float = sea.Wind.direction(sea.map_data.seed)
	if i in sea.map_data.capitals:
		occupied.append(Rect2(p + Vector2(-25 if side < 0 else -3, -56), Vector2(22, 18)))
	var mask := _streets(sea, p, plan.roads, occupied)
	var homes := PackedVector2Array()
	var paths := PackedVector2Array()
	var low_eaves := PackedInt32Array()
	for step: Vector2i in _blocks[plan.pattern]:
		var center := step + Vector2i(0, posmod(step.x + i, 3) - 1)
		for shift in SHIFTS:
			var index: Vector2i = center + shift + Vector2i(SIDE, SIDE)
			# Sea culls towns beyond an 85-pixel camera margin. Keep the
			# entire silhouette and the path below the sill inside it.
			if absi(index.x - SIDE) > SIDE - LOT.x or absi(index.y - SIDE) > SIDE - LOT.y - 1:
				continue
			if mask.get_bitv(index):
				continue
			var q: Vector2 = p + Vector2(center + shift)
			# Include the flowerbed, doorstep and its short shadow.
			if not _room(q, Vector2(LOT), borders) or not _owned(sea, i, q + Vector2.DOWN, LOT + Vector2i.DOWN):
				continue
			var door := q + Vector2(0, LOT.y + 1)
			var next := p + Vector2.DOWN * 4
			for point in homes:
				if door.distance_squared_to(point) < door.distance_squared_to(next):
					next = point
			var lane := door
			if door.distance_squared_to(next) < 33 * 33:
				lane = next
				var length := ceili(door.distance_to(next))
				for n in range(length + 1):
					if not _walkable(sea, i, door.lerp(next, float(n) / maxi(1, length)).round()):
						lane = door
						break
			paths.append(lane)
			# Test the raised roof against the same street clearances before
			# marking this house occupied. Otherwise a walker can cross its ridge.
			if index.y < 8 or mask.get_bitv(index - Vector2i(0, 8)):
				low_eaves.append(homes.size())
			homes.append(door)
			_block(mask, Rect2i(index - LOT * 2, LOT * 4 + Vector2i.ONE))
			break
		# Keep four dry, unoccupied garden lots after the last possible home.
		if homes.size() >= LIMIT + 4:
			break
	plan.homes = homes
	plan.paths = paths
	plan.walk = -1
	for lot in mini(homes.size(), LIMIT):
		var d := homes[lot] - paths[lot]
		if absf(d.y) > 5. or absf(d.x) < 15. or paths[lot] not in homes:
			continue
		var mid := homes[lot].lerp(paths[lot], .5).round() - Vector2(0, 2)
		if _owned(sea, i, mid, Vector2i(ceili(absf(d.x) * .5) + 7, 6)):
			plan.walk = lot
			break
	# Leave the skyline around the capital free for its standard and name.
	if i in sea.map_data.capitals:
		occupied.append(Rect2(p - Vector2(38, 71), Vector2(76, 35)))
	_skyline(sea, i, plan, occupied, side, p, borders, low_eaves)


# Reserve banners first. A merchant's upper floor needs a separate strip
# of clear sky, including neighbours, so growing the roof cannot hide a flag.
func _skyline(sea, i, plan, occupied: Array, side: float, origin: Vector2, borders: Array, low_eaves: PackedInt32Array):
	var homes: PackedVector2Array = plan.homes
	var frame := Rect2(origin - Vector2(SIDE, SIDE), Vector2(AREA.size))
	plan.pennants = PackedInt32Array()
	plan.lofts = PackedInt32Array()
	for flag in [true, false]:
		var chosen := PackedInt32Array()
		var half := Vector2i(6, 6) if flag else Vector2i(8, 4)
		for lot in mini(LIMIT, homes.size()):
			if flag and (lot % 5 == 0 or chosen.size() > lot / 11):
				continue
			if not flag and (lot in low_eaves or lot in plan.pennants or chosen.size() > lot / 4):
				continue
			var door := homes[lot]
			var mid := door + (Vector2(5 * side, -17) if flag else Vector2(0, -20))
			var air := Rect2(mid - Vector2(half), Vector2(half * 2))
			if not frame.encloses(air) or not _room(mid, Vector2(half), borders) or not _owned(sea, i, mid, half):
				continue
			var free := true
			for box in occupied:
				if air.intersects(box):
					free = false
					break
			if not free:
				continue
			for other in homes.size():
				if other == lot:
					continue
				var q := homes[other]
				if air.intersects(Rect2(q - Vector2(LOT.x, 2 * LOT.y + 1), Vector2(17, 19))) or (
					other in chosen and q.distance_squared_to(door) < (1024 if flag else 625)
				):
					free = false
					break
			if free:
				chosen.append(lot)
				occupied.append(air)
		if flag:
			plan.pennants = chosen
		else:
			plan.lofts = chosen


func _borders(sea, i, p: Vector2) -> Array:
	var borders := []
	var plots: Dictionary = sea.model.s.plots
	for other in sea.sites.size():
		if i == other:
			continue
		if sea.model.s.who[other] < 0 and other != sea.model.BEACON and not plots.has(other):
			continue
		var center: Vector2 = sea.sites[other]
		if p.distance_squared_to(center) > 210. * 210.:
			continue
		var normal: Vector2 = sea.sites[i].direction_to(center)
		var core := Rect2(-21, -28, 51, 32)
		if other in sea.map_data.capitals:
			core = Rect2(-33, -39, 77, 46)
		elif other == sea.model.BEACON:
			core = Rect2(-15, -42, 30, 43)
		core.position += center
		borders.append([normal, normal.dot((sea.sites[i] + center) * .5), core])
	return borders


func _place(sea, i, sample := PackedByteArray()):
	var p: Vector2 = sea.sites[i].round()
	if not solid(sea, i, p):
		p = sea.sites[i].floor()
	var f: int = sea.model.s.who[i]
	var home: bool = f >= 0 and i == sea.model.capital(f)
	var biome: int = sea.model.biome(i)
	var style := biome
	var salt: int = hash(Vector3i(roundi(p.x), roundi(p.y), sea.map_data.seed))
	var mirror := -1 if salt & 8 else 1
	var pattern := posmod(salt, YARDS.size())
	if style == 2 and salt & 16:
		pattern = 3
	elif style == 4 and salt & 16:
		pattern = 2
	# Crop towns on the same plain need not all use red tiles.
	if style == 0 and salt & 32:
		style = 1 if sea.model.is_crop(i) else 4
	var borders := _borders(sea, i, p)
	var gate := p + Vector2.DOWN * (6 if home else 4)
	while gate.y > p.y and not _walkable(sea, i, gate):
		gate.y -= 1
	var marks := PackedVector2Array()
	var roads := []
	var order := []
	var space := []
	var occupied := []
	for work in sea.model.s.get("works", []):
		if p.distance_squared_to(work.pos) < 110. * 110.:
			var tall: bool = work.kind == sea.model.Works.FORT
			var height := 46 if tall else 32
			occupied.append(Rect2(work.pos - Vector2(17, height), Vector2(34, height + 6)))
	# Reserve both possible wings before laying out homes. The largest
	# silhouette includes a mill's full sweep, even before a trade is chosen.
	var sides := 0
	var wing_half := Vector2i(13, 15)
	for side in [1, 2]:
		var offset: Vector2i = sea.structures.annex_offset(home, side)
		var mid := p + Vector2(offset) - Vector2(0, wing_half.y)
		if not _room(mid, Vector2(wing_half), borders) or not _owned(sea, i, mid, wing_half):
			continue
		var bounds := Rect2(mid - Vector2(wing_half), Vector2(wing_half * 2 + Vector2i.ONE))
		if not occupied.any(func(box: Rect2): return box.intersects(bounds)):
			sides |= side
			occupied.append(bounds)
	for j in WORK.size():
		var offset: Vector2 = YARDS[pattern][j]
		offset.x *= mirror
		if home:
			offset *= Vector2(1.19, 1.1)
		var target := (p + offset).round()
		var width: int = WIDTHS[j]
		var height: int = _bounds["fire0" if j == 4 else WORK[j]].size.y
		var placed := Vector2.INF
		var road := PackedVector2Array()
		for attempt in _offsets.size() + _extra.size():
			var fallback := attempt >= _offsets.size()
			var q := p + _extra[attempt - _offsets.size()] if fallback else target + _offsets[attempt]
			var d := q - p
			if d.y < (12 if home else 8) and absf(d.x) < (52 if home else 40):
				continue
			if not _walkable(sea, i, q) or not _room(q - Vector2(0, 3), Vector2(width, 9), borders):
				continue
			var box := Rect2(q - Vector2(width, height), Vector2(width * 2, height + (9 if j == 0 else 1)))
			var free := true
			for area in occupied:
				if area.intersects(box):
					free = false
					break
			if not free:
				continue
			if not _owned(sea, i, box.get_center().floor(), Vector2i(width, ceili(box.size.y * .5))):
				continue
			if j < 6:
				var start := gate + Vector2(signf(d.x) * (9 if j in [0, 1, 5] else 3), 0)
				if not _walkable(sea, i, start) or not _room(start, Vector2(3, 3), borders):
					start = gate
				var stop := q + Vector2(-signf(d.x) * (6 if j in [1, 2, 5] else 0), 4)
				if j == 4:
					start = q
					stop = q + Vector2(0, 11)
				if not _room(stop, Vector2(4, 4), borders) or not _walkable(sea, i, stop):
					continue
				road = _lane(sea, i, start, stop, j == 5 or d.y <= 0, true)
				if road.is_empty():
					continue
			placed = q
			occupied.append(box)
			order.append(j)
			break
		marks.append(placed)
		if j < 6:
			# On a narrow coast a workshop may fit only inside the town.
			# Keep its resident visible along a short dry walk to the porch.
			if road.is_empty():
				for sign_x in [-1 if j % 2 else 1, 1 if j % 2 else -1]:
					var end := gate + Vector2(sign_x * (7 + j), 2 + j)
					if not _room(end, Vector2(4, 4), borders):
						continue
					road = _lane(sea, i, gate, end, false, true)
					if not road.is_empty():
						break
			roads.append(road)
			var roomy := false
			if not road.is_empty() and placed.is_finite():
				var mid := (road[1] + road[2]) * .5
				var half := Vector2i(((road[1] - road[2]) * .5).abs().ceil()) + Vector2i(7, 5)
				roomy = _room(mid, Vector2(half), borders) and _owned(sea, i, mid.round(), half)
			space.append(roomy)
	order.sort_custom(func(a, b): return marks[a].y < marks[b].y)
	var plan := {
		"pattern": pattern, "style": style, "sides": sides,
		"owner": f, "revision": sea.model.s.land_rev,
		"land": _neighbourhood(sea, p) if sample.is_empty() else sample,
		"biome": biome, "crop": trades.harvest(sea, marks[0], biome, salt),
		"square": _owned(sea, i, p + Vector2(0, 7), Vector2i(16, 7)),
		"marks": marks, "roads": roads, "order": order, "space": space, "target": -1, "built": 0, "since": 0.
	}
	occupied.append(
		Rect2(p - Vector2(34, 43), Vector2(79, 50)) if home else Rect2(p - Vector2(21, 30), Vector2(52, 34))
	)
	occupied.append(Rect2(p - Vector2(9, 54 if home else 35), Vector2(20, 25)))
	_lots(sea, i, p, plan, occupied, borders)
	plan.wings = 0
	plan.flags = 0
	# The keep marks an exact player-selected point. Support the exposed
	# edge of its footing with masonry and piles, never move the town.
	var piers := PackedInt32Array()
	var span := 18 if home else 9
	for x in range(-span, span + 1, 6):
		if not sea.classic and not sea._clear_patch(Vector2i(p) + Vector2i(x, 0), Vector2i(3, 5), true):
			piers.append(x)
		elif sea.classic:
			for dy in range(-4, 6):
				if not solid(sea, i, p + Vector2(x, dy)):
					piers.append(x)
					break
	plan.piers = piers
	if home:
		var houses: Array = sea.card_style.HOUSES
		var size: Vector2i = Vector2i(sea.sprites.house0.get_size()) / 2
		for j in houses.size():
			if _owned(sea, i, p + Vector2(houses[j]) - Vector2(0, size.y), size):
				plan.wings |= 1 << j
		for j in WING_POSTS.size():
			if _owned(sea, i, p + WING_POSTS[j] + Vector2(-5 if sea._side < 0 else 5, -5), Vector2i(6, 6)):
				plan.flags |= 1 << j
	plan.hall_site = sides != 2 and _owned(sea, i,
		p + (Vector2(-23, -18) if home else Vector2(-13, -10)), Vector2i(8, 12))
	spots[i] = plan


func annexes(sea, i: int, p: Vector2, f: int, home: bool, key: String, annex: int):
	var plan = spots[i]
	if not plan:
		return
	if not plan.piers.is_empty():
		trades.quay(sea, p, plan.piers)
	if plan.hall_site and plan.get("hall"):
		var at := p + (Vector2(-30, -6) if home else Vector2(-20, 2))
		sea.draw_texture(plan.hall, (at - Vector2(0, plan.hall.get_height())).round())
	if not home:
		return
	for j in sea.card_style.HOUSES.size():
		if plan.wings & (1 << j):
			sea.sprite("house" + key, p + Vector2(sea.card_style.HOUSES[j]))
	if sea.detail >= 1.2 and standard(sea, i, home).long:
		var post := 0 if sea._side < 0 else 2 if annex == 3 else 1
		var base: bool = plan.hall_site if post == 0 else (plan.wings & 1) and annex != sea.Game.Works.MILL
		if base and plan.flags & (1 << post):
			sea.roof_flag(p + WING_POSTS[post], f)


# Keep the national colours on the tallest safe tower. A coastal castle
# sometimes needs a shorter mast on its parapet or a banner over the gate.
# Picking and painting must use exactly the same position.
func standard(sea, i: int, home: bool) -> Dictionary:
	var s = sea.model.s
	var entry: Dictionary = _standards.get(i, {})
	if not entry.is_empty() and entry.rev == s.land_rev and entry.f == s.who[i] and entry.home == home:
		return entry
	var p: Vector2 = sea.sites[i].round()
	entry = {"rev": s.land_rev, "f": s.who[i], "home": home, "box": Rect2(), "foot": Vector2.INF, "long": false}
	_standards[i] = entry
	var high := Vector2(-3, -38) if home else Vector2(-7, -22)
	for offset in [high, Vector2(-16 * sea._side, -15) if home else Vector2(-6 * sea._side, -12),
			Vector2(-6 * sea._side, -19 if home else -12),
			Vector2(10 * sea._side, -14 if home else -7), Vector2(-5 * sea._side, -4)]:
		var large: bool = home and offset == high
		var width := 12 if large else 8
		var half := Vector2i(width, 10 if large else 8)
		var center: Vector2 = p + offset + Vector2((width - 1) * sea._side, -half.y + 1)
		if _owned(sea, i, center, half):
			entry.box = Rect2(center - Vector2(half), Vector2(half * 2))
			entry.foot = p + offset
			entry.long = large
			break
	return entry


func banner(sea, i: int, f: int, home: bool):
	var mast := standard(sea, i, home)
	if mast.foot.is_finite():
		sea.flag(mast.foot, f, mast.long)


func img(sea, key, pt, flip = false, tint = Color.WHITE):
	var tex: Texture2D = art[key]
	var rect: Rect2 = _bounds[key]
	rect.position += pt.round()
	if flip:
		rect.size.x *= -1
	sea.draw_texture_rect(tex, rect, false, tint)


func begin(sea):
	actors.clear()
	_foreground.clear()
	_supply.clear()
	var session: int = sea.model.get_instance_id()
	if _session_id and _session_id != session:
		# Restarting the same map can reuse its textures, never its lots.
		setup(sea)
	_session_id = session
	if spots.size() != sea.sites.size():
		spots.resize(sea.sites.size())
	var works: Array = sea.model.s.get("works", [])
	if _works > works.size():
		spots.fill(null)
	if _works != works.size():
		for k in range(_works, works.size()):
			for i in spots.size():
				if spots[i] != null and sea.sites[i].distance_squared_to(works[k].pos) < 110. * 110.:
					spots[i] = null
		_works = works.size()
	tick = sea.app.now() if sea.app.running or sea.app.page in ["title", "watch"] else sea.clock
	dusk = 0.
	if sea.app.options.day and not sea.overview and sea.detail >= 1. and (sea.app.running or sea.app.page == "watch"):
		var hour := fposmod(tick, sea.day.CYCLE)
		dusk = smoothstep(59., 87., hour) * (1. - smoothstep(114., 134., hour))


# Each strip is cut as the first farmer reaches it. New shoots mature before
# the next visit. The same paused clock drives both the crop and the worker.
func _field(sea, q: Vector2, phase: float):
	for row in 5:
		var base := q + Vector2(row * 3 - 8, 5 - row)
		var age := fposmod(phase - (.32 + row * .05), 1.)
		var height := 0 if age < .24 else 1 if age < .55 else 2
		var tip := Color("f6cd65") if age > .72 else Color("b7c85d")
		sea.line(base, base + Vector2(5, 4), Color("785534af"), 2)
		if height == 0:
			continue
		for k in 3:
			var foot := base + Vector2(2 * k, 2 * k)
			sea.line(foot, foot + Vector2.UP * height, Color("879144"))
			sea.draw_rect(Rect2(foot + Vector2.UP * height, Vector2(2, 1)), tip)


# Loose sheaves and split timber fill a parcel. Finished loads remain visible
# until Hearth actually sends them, including during a break in the route.
func _stock(sea, v, q: Vector2, k: int, stranded: bool):
	var count: int = v.work[k]
	# Completed loads wait under the folded awning if there is a market.
	var full: int = 0 if stranded else mini(v.gifts[k], 2)
	var base := q + Vector2(-4, 0)
	for n in count:
		var a := base + Vector2(0, -n * 2)
		sea.draw_rect(Rect2(a, Vector2(5, 2)), Color("5e3829") if k else Color("946229"))
		sea.line(a, a + Vector2(4, 0), Color("c08b53") if k else Color("f5cb65"))
		sea.draw_rect(
			Rect2(a + Vector2(4 if k else 2, 0), Vector2(1, 2)), Color("f5d797") if k else Color("86572e")
		)
	for n in full:
		var a := base + Vector2(5, -3 - 3 * n)
		sea.draw_rect(Rect2(a, Vector2(4, 4)), Color("482e23"))
		sea.draw_rect(Rect2(a + Vector2.ONE, Vector2(2, 2)), Color("ac7347") if k else Color("e0b564"))
		sea.draw_rect(Rect2(a + Vector2.ONE, Vector2(2, 1)), Color("f0d690"))


func _yard_ground(sea, i, plan, stage, v):
	var worn: bool = stage >= 2
	var time: float = floorf(tick) if v.alert >= 0 else tick
	if plan.square and sea.detail >= .82:
		sea.draw_texture(borough.square(plan.pattern, worn), sea.sites[i].round() + Vector2(-15, 1))
	for j in 6:
		var road: PackedVector2Array = plan.roads[j]
		if road.is_empty() or j == 4 or not plan.marks[j].is_finite():
			continue
		if j < 2 or stage > 0:
			sea.draw_polyline(road, Color("9b723f70"), 3. if worn else 2.)
			sea.draw_polyline(road, Color("e5c78c9e") if worn else Color("dbad6b80"), 1.)
		if j == 0 and sea.detail >= 1.05:
			var phase: float = H.phase(v, 0, time)
			if plan.crop == trades.CORN:
				_field(sea, plan.marks[0], phase)
			else:
				trades.field(sea, plan.marks[0], plan.crop, phase, time)


# Mark out the footprint, lift beams, then reveal masonry and roofing from
# the ground up. The same site works for a family hut or a founding party.
func raise_frame(sea, tex: Texture2D, rect: Rect2, progress: float):
	var u := clampf(progress, 0., 1.)
	var q := Vector2(rect.get_center().x, rect.end.y).round()
	var w := minf(20., rect.size.x)
	var h := minf(17., rect.size.y)
	var rows := clampi(roundi(h * (.15 + u * 1.9)), 1, int(h))
	var work := Rect2(q - Vector2(w * .5, rows), Vector2(w, rows))
	sea.draw_texture_rect_region(art.scaff, work, Rect2(0, 17 - rows, 19, rows))
	var fraction := smoothstep(.22, .97, u)
	if fraction > 0.:
		var built := maxi(1, roundi(rect.size.y * fraction))
		var src := maxi(1, roundi(tex.get_height() * fraction))
		sea.draw_texture_rect_region(tex,
			Rect2(rect.position.x, rect.end.y - built, rect.size.x, built),
			Rect2(0, tex.get_height() - src, tex.get_width(), src))
	if sea.detail < 1.15 or u > .93:
		return
	# A short timber sling rises beside the frame, once per lift.
	var post := q + Vector2(ceilf(w * .5), 0.)
	var high := post - Vector2(0, rows + 2)
	var load := post + Vector2(-3, -roundf(fposmod(u * 3., 1.) * rows))
	sea.line(post, high, Color("624331"), 1.)
	sea.line(high - Vector2(5, 0), high, Color("995831"), 2.)
	sea.line(high - Vector2(3, 0), load, Color("594532"))
	sea.draw_rect(Rect2(load - Vector2(3, 0), Vector2(7, 2)), Color("704128"))
	sea.draw_rect(Rect2(load - Vector2(3, 0), Vector2(6, 1)), Color("e1ab66"))


func _garden(sea, plan, back: bool, origin: Vector2):
	if not plan.target or sea.detail < .85:
		return
	# Grow in actual vacant lots. When a family moves in, the garden gives
	# way to its house without occupying a lane or the neighbour's land.
	var next: int = plan.target + plan.target % 2
	for lot in range(next, mini(next + 8, plan.homes.size()), 2):
		var p: Vector2 = plan.homes[lot] - Vector2(0, 3)
		if (p.y < origin.y) != back:
			continue
		var fruit: bool = (lot + plan.pattern) % 4 < 2
		if plan.sets & 3 and not fruit:
			# A full-width pine would exceed the reserved 17-pixel plot.
			var tex: Texture2D = sea.card_style.tree(sea, plan.sets, bool(plan.sets & 2))
			sea.draw_texture(tex, (p - Vector2(tex.get_width() * .5, tex.get_height())).round())
		else:
			trades.garden(sea, p, fruit, tick, bool(plan.sets & 1) or plan.crop == trades.WINTER)


# The order of lots is stable. Only new homes go through framing, and work
# stops on the very same clock as production when the town is under attack.
func _grow(plan, stage: int, v, elapsed: float):
	var supplies: int = maxi(0, v.saved - H.STAGE_DELIVERIES[maxi(0, stage - 1)])
	var need: int = [0, 1, 7, 14][stage] + (v.n - 5) / 3 + supplies / 2
	var count := mini(plan.homes.size(), mini([0, 6, 13, LIMIT][stage], need))
	if count == plan.target:
		return
	if plan.target < 0:
		plan.built = count
		if v.prosper > 0 and tick - v.last < 8.:
			plan.built = maxi(0, count - 1)
	else:
		plan.built = mini(count, plan.target)
	plan.since = floorf(elapsed / 15.) * 15.
	plan.target = count


# Reuse the street's silhouette while the camera moves. The household
# clock can still reveal scaffolding, shutters and lights independently.
func _facades(sea, i, plan, stage: int, f: int, choices: int):
	var key := Vector4i(stage, plan.crop, sea.color_order[f], choices)
	if key != plan.get("facade_key"):
		plan.facade_key = key
		plan.facades = []
	if plan.facades.size() >= plan.target:
		return
	var owner: Texture2D = sea.sprites["house" + str(sea.color_order[f])]
	for lot in range(plan.facades.size(), plan.target):
		var q: Vector2 = plan.homes[lot] - Vector2.DOWN
		var loft: bool = stage >= 2 and lot in plan.lofts and (stage == 3 or lot < 7)
		var chimney := Vector2.ZERO
		var kind := 4
		var local: bool = loft or (lot / 2 + plan.pattern) % 4 == 0 or lot % 4 == 1
		if local:
			kind = 5
		elif stage >= 2 and lot % 4 == 0:
			chimney = Vector2(3, -15)
		else:
			kind = (lot * 3 + i + lot / 4 + plan.pattern) % 4
			if kind in [0, 2]:
				chimney = Vector2(3 if kind == 0 else -2, -14)
		var tex: Texture2D
		if local:
			tex = borough.cottage(plan, lot, loft)
		else:
			tex = owner if kind == 4 else art["hut" + str(kind)]
			if plan.sets:
				tex = sea.card_style.cottage(sea, plan.sets, kind, tex)
			if not _houses_by_texture.has(tex):
				_houses_by_texture[tex] = Units.house(tex, kind == 4)
			tex = _houses_by_texture[tex]
		var rect := Units.bounds(q, tex.get_size())
		var window := q + Vector2([2, -4, -3, -1, -4, -3][kind], [-5, -6, -6, -8, -5, -4][kind])
		plan.facades.append({"texture": tex, "rect": rect, "window": window, "loft": loft,
			"chimney": chimney, "base": borough.doorstep(lot + i, stage >= 2),
			"mast": (12 if kind == 4 else 10) if lot in plan.pennants else 0})


func _houses(sea, i, plan, back, elapsed):
	var f: int = sea.model.s.who[i]
	var quiet: bool = sea.model.s.villages[i].alert < 0
	_garden(sea, plan, back, sea.sites[i])
	if back:
		plan.windows = PackedVector3Array()
		for lot in plan.target:
			if lot >= plan.built and elapsed - plan.since < (lot - plan.built) * 1.45:
				break
			var door: Vector2 = plan.homes[lot]
			if door != plan.paths[lot]:
				sea.line(door, plan.paths[lot], Color("cb9c60ad"), 2.)
	for lot in plan.target:
		var q: Vector2 = plan.homes[lot] - Vector2.DOWN
		if (q.y < sea.sites[i].y) != back:
			continue
		var age: float = elapsed - plan.since - (lot - plan.built) * 1.45
		var building: bool = lot >= plan.built and age < 5.
		if building and age < 0.:
			continue
		var house: Dictionary = plan.facades[lot]
		sea.draw_texture(house.base, q - Vector2(8, 8))
		if building:
			raise_frame(sea, house.texture, house.rect, age / 5.)
			continue
		if sea.detail >= 1.2 and house.mast:
			sea.roof_flag(q - Vector2(0, house.mast), f)
		sea.draw_texture(house.texture, house.rect.position)
		if quiet and sea.app.options.life and sea.detail >= 1.65:
			trades.porch(sea, q, lot + i, plan.crop, tick, dusk)
		if dusk > 0. and plan.lit > 0. and (lot % 4 != 2 or house.loft):
			var glow := smoothstep(.04, .72, dusk - fposmod(lot * .33 + i * .17, .34)) * float(plan.lit)
			if glow > 0.:
				var window: Vector2 = house.window
				plan.windows.append(Vector3(window.x, window.y, glow))
				if house.loft:
					plan.windows.append(Vector3(q.x + 2, q.y - 12, glow * .8))
		if quiet and sea.detail >= 1.6 and house.chimney != Vector2.ZERO and lot % 5 == 0:
			sea.smoke(q + house.chimney)


func prepare(sea, i: int):
	if spots[i] == null:
		_place(sea, i)
	else:
		var old: Dictionary = spots[i]
		if old.owner != sea.model.s.who[i]:
			_place(sea, i)
		elif old.revision != sea.model.s.land_rev:
			var sample := _neighbourhood(sea, sea.sites[i].round())
			if old.land != sample:
				_place(sea, i, sample)
			else:
				old.revision = sea.model.s.land_rev


func yard(sea, i, back):
	var v = sea.model.s.villages[i]
	var stage := H.stage(v)
	var plan: Dictionary = spots[i]
	var elapsed: float = (floorf(tick) if v.alert >= 0 else tick) - v.born - v.paused
	if back:
		var f: int = sea.model.s.who[i]
		# The capital may lose a bridge far beyond this town's cached
		# neighbourhood. Read the same route as Hearth on every frame.
		if not _supply.has(f):
			_supply[f] = sea.model._network(f).linked
		plan.stranded = not _supply[f][i] and plan.marks[3].is_finite() and v.alert < 0
		var look: Dictionary = sea.card_style.look_for(sea, f)
		plan.sets = look.sets
		plan.theme = look.theme
		plan.motif = look.motif
		plan.support = look.support
		plan.hall = borough.hall(plan, look.era, stage, i == sea.model.capital(f))
		plan.lit = 1. - smoothstep(.2, 1.8, tick - v.alert) if v.alert >= 0 else (
			smoothstep(.2, 2.8, tick - v.safe) if v.safe >= 0 else 1.)
		_grow(plan, stage, v, elapsed)
		_facades(sea, i, plan, stage, f, look.choices)
		_yard_ground(sea, i, plan, stage, v)
	_houses(sea, i, plan, back, elapsed)
	if not back and sea.app.options.life and sea.detail >= 1.75 and v.alert < 0 and dusk < .43:
		var walk: int = plan.walk
		if walk >= 0 and walk < plan.target and (walk < plan.built or elapsed - plan.since >= 5. + (walk - plan.built) * 1.45):
			trades.brood(sea, plan.homes[walk], plan.paths[walk], tick)
	for j in plan.order:
		var q: Vector2 = plan.marks[j]
		if (q.y < sea.sites[i].y) != back:
			continue
		if j == 6 and stage == 0:
			continue
		if sea.detail < 1.05 and j in [2, 5, 6]:
			continue
		if back:
			_mark(sea, i, j, q)
		else:
			_foreground.append([q, -1, i, j])
	if not back:
		_residents(sea, i, plan, v)


func _mark(sea, i: int, j: int, q: Vector2):
	var v: Dictionary = sea.model.s.villages[i]
	var w := mini(WIDTHS[j] - 1, 5)
	sea.line(q - Vector2(w, 0), q + Vector2(w, 0), Color("1d302988"))
	if j == 4:
		if dusk > 0.:
			sea.day._glow(sea, q - Vector2(0, 3), 17, .73 * dusk * spots[i].lit)
		img(sea, "fire" + str(int(tick * 5 + i) % 3), q, false,
			Color.WHITE if v.alert < 0 else Color("9b8070"))
	elif j == 3:
		trades.market(sea, spots[i], q, v, tick, dusk)
	elif not trades.worksite(sea, spots[i], j, q, v, tick):
		img(sea, WORK[j], q)
	if sea.detail >= 1.5 and j < 2:
		_stock(sea, v, q + Vector2(0, 2), j, spots[i].stranded)


func _residents(sea, i, plan, v):
	var alarm: bool = v.alert >= 0
	var elapsed: float = tick - (v.alert if alarm else v.safe)
	if alarm and elapsed >= 2.:
		return
	var leaving: bool = not alarm and v.safe >= 0 and elapsed < 1.8
	var work_time: float = floorf(tick) if alarm else tick
	var visible := PackedVector2Array()
	var limit: int = 3 if sea.detail < 1. else 6 if sea.detail < 1.45 else v.n
	for h in mini(limit, v.n):
		var role: int = H.role(v, h)
		var road: PackedVector2Array = plan.roads[role]
		if road.is_empty():
			continue
		var a: float = H.phase(v, h, work_time)
		var returning := a >= .57
		var busy := a >= .32 and not returning and not alarm and not leaving
		var u := clampf((.94 - a) / .37 if returning else a / .32, 0., 1.)
		var spread := float(h % 5) * .09
		if alarm:
			u *= 1. - smoothstep(0., 1.6 + spread, elapsed)
			if u < .01:
				continue
		elif leaving:
			u *= smoothstep(spread, 1.8, elapsed)
		var moving := u > 0 and u < 1.
		var k := 0 if u < .5 else 1
		var inward := alarm or returning and not leaving
		var delta := Vector2(0, h / 6 % 3 * 2)
		if role == 0:
			delta.x = lerpf(-5., 5., smoothstep(.32, .57, a))
		elif role == 4:
			var side := -1 if h % 4 < 2 else 1
			var angle := TAU * clampf((a - .32) / .25, 0., 1.)
			delta = Vector2(side * 6 * cos(angle), 3 * sin(angle))
			moving = moving or busy
		if not plan.space[role]:
			delta = Vector2.ZERO
		var end := road[k + 1] + (delta if k == 1 else Vector2.ZERO)
		var pt := road[k].lerp(end, u * 2. - k).round()
		# Several shifts can reach the same doorstep in a single tick. Keep
		# the leading silhouette there until there is room for the next one.
		var free := true
		for other in visible:
			if pt.distance_squared_to(other) < 14.:
				free = false
				break
		if not free or not _walkable(sea, i, pt):
			continue
		visible.append(pt)
		var face_left := (end.x < road[k].x) != inward
		if end.x == road[k].x:
			face_left = (road[2].x < road[0].x) != inward
		if busy and plan.marks[role].is_finite():
			if role == 4:
				face_left = delta.y * (-1 if h % 4 < 2 else 1) > 0
			else:
				face_left = role != 0 and plan.marks[role].x < pt.x
		var loaded := returning and a < .94 and not alarm
		var skin: int = RETURNING[role] if loaded else OUTBOUND[role]
		var step := int(tick * (8 if alarm or role == 4 else 5) + h) % 2 if moving else 0
		var action := role if busy else 6 if loaded and role == 5 else -1
		if loaded and role == 0 and plan.crop != trades.CORN:
			skin = OUTBOUND[role]
			action = 7
		actors.append([pt, skin, step, face_left, i, h, action])


func _hands(sea, unit):
	var action: int = unit[6]
	var side := -1 if unit[3] else 1
	var beat: float = fposmod(tick * 1.3 + unit[5] * .17, 1.)
	var hand: Vector2 = unit[0] + Vector2(side * 2, -2)
	if (action < 4 or action == 7) and trades.hands(sea, spots[unit[4]], action, beat, side, hand):
		return
	match action:
		0, 1, 2, 3:
			var end := hand + Vector2(side, roundf(sin(beat * TAU)))
			sea.line(hand - Vector2(side, 0), end, Color("f6c08a"))
			if action in [1, 2]:
				sea.line(end, end + Vector2(side, -2), Color("52362b"))
				sea.line(end + Vector2(0, -2), end + Vector2(side * 2, -2), Color("a6b3a7"))
		5:
			var bee := hand + Vector2(3 * sin(beat * TAU), -5 + cos(beat * TAU)).round()
			sea.draw_rect(Rect2(bee, Vector2(2, 1)), Color("4a3424"))
			sea.draw_rect(Rect2(bee, Vector2.ONE), Color("f6d15a"))
		6:
			sea.draw_rect(Rect2(hand - Vector2.ONE, Vector2(2, 2)), Color("8b4b26"))
			sea.draw_rect(Rect2(hand - Vector2.ONE, Vector2(2, 1)), Color("ffbd30"))


func finish(sea):
	# A walker behind the well or market disappears under its roof and
	# emerges at the front. Keep props out of the public resident list.
	_foreground.append_array(actors)
	_foreground.sort_custom(func(a, b): return a[0].y < b[0].y)
	for unit in _foreground:
		if unit[1] == -1:
			_mark(sea, unit[2], unit[3], unit[0])
			continue
		var p = unit[0]
		sea.line(p - Vector2(2, 0), p + Vector2(2, 0), Color("253c2f98"))
		img(sea, "villager%d_%d" % [unit[1], unit[2]], p, unit[3])
		if unit[6] >= 0 and sea.detail >= 1.5:
			_hands(sea, unit)
