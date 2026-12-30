extends RefCounted
## A suggestion only. Never reserve ground or place an order. These bounds
## count work, not milliseconds, so machines of different speeds agree.
const W = preload("res://works.gd")
const MAX_QUOTES := 32
const MAX_SAMPLES := 6144
const MAX_ROWS := 1800

var _g
var _grid
var _land: PackedByteArray
var _owner: int
var _kind: int
var _port: bool
var _origin: Vector2
var _reach: float
var _seen := {}
var _quotes := 0
var _samples := 0
var _rows := 0
var _water_rows := {}
var _scale: int
var _obstacles := {}
var _forts := {}
var _sector := 1.
var _local := {}


static func find(g, f: int, kind: int, origin: Vector2) -> Vector2:
	if (kind < W.MILL or kind > W.GRANARY or f < 0 or f >= g.seats
			or not g.alive(f) or g.s.winner >= 0):
		return Vector2.INF
	var request = new()
	return request._search(g, f, kind, origin)


func _search(g, f: int, kind: int, origin: Vector2) -> Vector2:
	_g = g
	_grid = g.frontier.grid
	_land = g.s.land
	_scale = g.map_data.scale
	_owner = f
	_kind = kind
	_origin = origin if origin.is_finite() else g.positions[g.capital(f)]
	_reach = W.fort_radius(g) if kind == W.FORT else g.Plots.radius(g)
	_port = kind == W.HARBOR or kind == W.SHIPYARD
	if _port and not g.map_data.classic and g.map_data.tiles.count(0) < 2:
		return Vector2.INF

	_sector = W.fort_radius(g, 3)
	var booked := {}
	for b in g.s.works:
		if b.kind != kind or b.f != f:
			continue
		if kind != W.FORT:
			booked[b.home] = true
		else:
			var sector := Vector2i((b.pos / _sector).floor())
			if not _forts.has(sector):
				_forts[sector] = []
			_forts[sector].append(b)
	var towns: Array = []
	for i in g._network(f).towns:
		if not booked.has(i):
			towns.append(i)
	if towns.is_empty() or (towns.size() > 8 and not _land.has(f + 1)):
		return Vector2.INF
	var places: Array = g.positions
	towns.sort_custom(func(i, j):
		var a := _origin.distance_squared_to(places[i])
		var b := _origin.distance_squared_to(places[j])
		return i < j if a == b else a < b)
	var ordinary := []
	for i in towns:
		if (kind == W.MINE and g.biome(i) != 2) or (kind == W.FORT and _covered(i)):
			ordinary.append(i)
			continue
		var point := _around(i)
		if point.is_finite() or _done():
			return point
	for i in ordinary:
		var point := _around(i)
		if point.is_finite() or _done():
			return point
	return Vector2.INF


# Check the same coverage as a planned fort, including a neighbour still
# going up. Only the surrounding sectors can contain a covering radius.
func _covered(i: int) -> bool:
	if _forts.is_empty():
		return false
	var cell := Vector2i((_g.positions[i] / _sector).floor())
	var at: int = _g.s.t + maxi(W.TIME[W.FORT], W.UPGRADE_TIME)
	for y in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			var key := Vector2i(x, y)
			if not _forts.has(key):
				continue
			for b in _forts[key]:
				if b.end <= at and W.covers(_g, b.pos, i, W.level(_g, b, at)) and W.supplied(_g, b, _owner):
					return true
	return false


func _done() -> bool:
	return _quotes >= MAX_QUOTES or _samples >= MAX_SAMPLES or _rows >= MAX_ROWS


func _around(i: int) -> Vector2:
	var center: Vector2 = _g.positions[i]
	# Newly founded towns usually have a ring only 8–20 world units wide.
	# Check it first, starting on the side facing the player's cursor.
	var direction := (_origin - center).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	var distance := _origin.distance_to(center)
	var hit := Vector2.INF
	if distance >= W.CLEARANCE and distance <= _reach:
		hit = _try(_grid.index_of(_origin), i)
		if hit.is_finite() or _done():
			return hit
	if _port and not _g.map_data.classic:
		var c := center / float(_grid.STEP)
		if _wet_spans(c.y, (_reach + 33.) / _grid.STEP, c.x, c.x).is_empty():
			return Vector2.INF
	else:
		var near := center + direction * clampf(distance, 33., _reach - 3.)
		hit = _try(_grid.index_of(near), i)
		if hit.is_finite() or _done():
			return hit
		for n in 16:
			var angle := (n + 1) / 2 * TAU / 16. * (1 if n % 2 else -1)
			hit = _try(_grid.index_of(center + direction.rotated(angle) * 34.), i)
			if hit.is_finite() or _done():
				return hit

	# Search the district, including a narrow strip of land that a fixed
	# set of directions could miss. Native row slices skip unowned spans.
	var step: int = _grid.STEP
	var width: int = _grid.W
	var nrows := ceili(_reach / step)
	var cy := floori(center.y / step)
	for n in range(nrows * 2 + 1):
		var y := cy + (n + 1) / 2 * (1 if n % 2 else -1)
		if y < 0 or y >= _grid.H:
			continue
		_rows += 1
		var dy := (y + .5) * step - center.y
		var dx := sqrt(maxf(0., _reach * _reach - dy * dy))
		var x0 := maxi(0, ceili((center.x - dx) / step - .5))
		var x1 := mini(width - 1, floori((center.x + dx) / step - .5))
		if _done():
			break
		if x0 > x1:
			continue
		var spans := _wet_spans(y + .5, 33. / step, x0, x1) if _port else [Vector2i(x0, x1)]
		for span in spans:
			var start: int = y * width + span.x
			var cells := _land.slice(start, y * width + span.y + 1)
			var x := cells.find(_owner + 1)
			while x >= 0:
				hit = _try(start + x, i)
				if hit.is_finite() or _done():
					return hit
				x = cells.find(_owner + 1, x + 1)
	return Vector2.INF


func _try(index: int, town: int) -> Vector2:
	_samples += 1
	if index < 0 or _land[index] != _owner + 1 or _seen.get(index, -1) == town:
		return Vector2.INF
	_seen[index] = town
	var point: Vector2 = _grid.center(index)
	var distance := point.distance_squared_to(_g.positions[town])
	if distance < W.CLEARANCE ** 2 or distance > _reach * _reach:
		return Vector2.INF
	if _g.s.works and _blocked(point):
		return Vector2.INF
	_quotes += 1
	var q := W.quote(_g, _owner, _kind, point)
	if q.get("site_ok", false) and (_kind != W.MINE or q.a == town):
		return q.pos
	return Vector2.INF


func _blocked(point: Vector2) -> bool:
	# A local index avoids walking every building on the map for each
	# blocked sample. The full quote still checks the final footprint.
	if _obstacles.is_empty():
		for work in _g.s.works:
			var key := Vector2i((work.pos / 40.).floor())
			if not _obstacles.has(key):
				_obstacles[key] = []
			_obstacles[key].append(work.pos)
	var bucket := Vector2i((point / 40.).floor())
	if not _local.has(bucket):
		var nearby := []
		for y in range(bucket.y - 1, bucket.y + 2):
			for x in range(bucket.x - 1, bucket.x + 2):
				var key := Vector2i(x, y)
				if _obstacles.has(key):
					nearby.append_array(_obstacles[key])
		_local[bucket] = nearby
	for pos in _local[bucket]:
		if point.distance_squared_to(pos) < 39. * 39.:
			return true
	return false


# Cache runs of water in the original atlas, not the 3.6M-cell claim grid.
# One tile spans _scale claim cells. A single ocean tile without a water
# neighbour cannot satisfy Works.coast, even when it borders our own plot.
func _sea_row(y: int) -> Array:
	if _water_rows.has(y):
		return _water_rows[y]
	var spans := []
	_water_rows[y] = spans
	var w: int = _g.map_data.W
	var tiles: PackedByteArray = _g.map_data.tiles
	var start := y * w
	var classic: bool = _g.map_data.classic
	if not classic and not tiles.slice(start, start + w).has(0):
		return spans
	var begin := -1
	for x in w:
		var idx := start + x
		var sea: bool = _grid.site(idx) < 0 if classic else tiles[idx] == 0
		if sea and begin < 0:
			begin = x
		if begin >= 0 and (not sea or x == w - 1):
			var end := x + int(sea)
			var single := end == begin + 1 and not classic
			if (not single or (y > 0 and tiles[start + begin - w] == 0)
					or (start + begin + w < tiles.size() and tiles[start + begin + w] == 0)):
				spans.append(Vector2i(begin, end) * _scale)
			begin = -1
	return spans


# Conservative horizontal bounds for a row. Actual open water, the launch
# channel and the nearest supplied home are always checked by Works.quote.
func _wet_spans(y: float, radius: float, left: float, right: float) -> Array:
	var low := maxi(0, floori((y - radius) / _scale))
	var high := mini(_g.map_data.H - 1, floori((y + radius) / _scale))
	var bounds := []
	for row in range(low, high + 1):
		var runs := _sea_row(row)
		if runs.is_empty():
			continue
		var dy := maxf(0., absf(y - (row + .5) * _scale) - _scale * .5)
		var dx := sqrt(maxf(0., radius * radius - dy * dy))
		for run in runs:
			if run.x - dx > right + .5 or run.y + dx < left:
				continue
			var a := maxi(floori(left), ceili(run.x - dx - .5))
			var b := mini(ceili(right), floori(run.y + dx - .5))
			if a <= b:
				bounds.append(Vector2i(a, b))
	return bounds
