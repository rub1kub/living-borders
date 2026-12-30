extends RefCounted
## Ownership is mutable per cell. The coast and underlying site are shared
## across all matches and sampled once at the same centres as the drawing tool.
enum Gesture { EMPTY, STROKE, LOOP }
const M = preload("res://basin.gd")
const BASE_W := 280
const BASE_H := 160
const STEP := 3
const HALF := 1.5
var W := BASE_W
var H := BASE_H
var COUNT := W * H
static var _original := PackedByteArray()
var _sites := PackedByteArray()
var _regions := PackedInt32Array()
var _scale := 1
var _players := 4


func _init(world = null):
	if world != null:
		_players = world.capitals.size()
	if world != null and not world.classic:
		W *= world.scale
		H *= world.scale
		COUNT = W * H
		_scale = world.scale
		_regions = world.regions
		# Keep the full region ID only once per terrain tile. The hot flood
		# fill loops read a dense one-byte mask even past the 255th town.
		var mask := PackedByteArray()
		mask.resize(_regions.size())
		for idx in _regions.size():
			mask[idx] = int(_regions[idx] != 0 and _regions[idx] != 21)
		_sites = expand(mask)
		return
	if not _original.is_empty():
		_sites = _original
		return
	var cache := PackedByteArray()
	cache.resize(COUNT)
	for region in 20:  # The beacon has a separate objective, never a land claim.
		var tex: Texture2D = load("res://art/regions/%d.png" % region)
		var mask := tex.get_image()
		mask.convert(Image.FORMAT_RGBA8)
		var data := mask.get_data()
		var origin := Vector2i(M.BOUNDS[region])
		var end := origin + mask.get_size()
		var x0 := maxi(0, ceili((origin.x - HALF) / STEP))
		var x1 := mini(W, ceili((end.x - HALF) / STEP))
		var y0 := maxi(0, ceili((origin.y - HALF) / STEP))
		var y1 := mini(H, ceili((end.y - HALF) / STEP))
		for y in range(y0, y1):
			var offset := ((y * STEP + 1 - origin.y) * mask.get_width() + 1 - origin.x) * 4 + 3
			for x in range(x0, x1):
				# Both the faint interior and the opaque rim count as land.
				if data[offset + x * STEP * 4] > 0:
					cache[y * W + x] = region + 1
	_original = cache
	_sites = cache


## Expand static labels once. Every resulting cell has independent ownership.
func expand(values: PackedByteArray) -> PackedByteArray:
	assert(values.size() == BASE_W * BASE_H)
	if W == BASE_W:
		return values
	var labels := Image.create_from_data(BASE_W, BASE_H, false, Image.FORMAT_R8, values)
	labels.resize(W, H, Image.INTERPOLATE_NEAREST)
	return labels.get_data()


func site(idx: int) -> int:
	if idx < 0 or idx >= COUNT or not _sites[idx]:
		return -1
	if not _regions.is_empty():
		return _regions[(idx / (W * _scale)) * BASE_W + (idx % W) / _scale] - 1
	return _sites[idx] - 1


func index_of(p: Vector2) -> int:
	if not p.is_finite() or p.x < 0 or p.y < 0 or p.x >= W * STEP or p.y >= H * STEP:
		return -1
	return floori(p.y / STEP) * W + floori(p.x / STEP)


func center(idx: int) -> Vector2:
	return Vector2((idx % W) * STEP + HALF, floori(float(idx) / W) * STEP + HALF)


func disc(p: Vector2, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	if radius < 0 or not is_finite(radius) or not p.is_finite():
		return out
	var y0 := maxi(0, ceili((p.y - radius - HALF) / STEP))
	var y1 := mini(H - 1, floori((p.y + radius - HALF) / STEP))
	for y in range(y0, y1 + 1):
		var dy := y * STEP + HALF - p.y
		var dx := sqrt(maxf(0.0, radius * radius - dy * dy))
		var x0 := maxi(0, ceili((p.x - dx - HALF) / STEP))
		var x1 := mini(W - 1, floori((p.x + dx - HALF) / STEP))
		for idx in range(y * W + x0, y * W + x1 + 1):
			if _sites[idx]:
				out.append(idx)
	return out


func polygon(points: PackedVector2Array) -> PackedInt32Array:
	# Even-odd fill. Include the top end of each edge and omit the bottom so
	# a shared vertex is counted exactly once when crossing a scanline.
	var out := PackedInt32Array()
	if points.size() < 3:
		return out
	# A short road usually intersects only a few dozen rows of a huge world.
	# Offset the scratch space only. Intersections stay in world coordinates.
	var low := INF
	var high := -INF
	for point in points:
		if not point.is_finite():
			return out
		low = minf(low, point.y)
		high = maxf(high, point.y)
	var first := maxi(0, ceili((low - HALF) / STEP))
	var end := mini(H, ceili((high - HALF) / STEP))
	if first >= end:
		return out
	var spans: Array[Array] = []
	spans.resize(end - first)
	var previous := points[-1]
	for point in points:
		var a := previous if previous.y < point.y else point
		var b := point if previous.y < point.y else previous
		previous = point
		var top := maxi(0, ceili((a.y - HALF) / STEP))
		var bottom := mini(H, ceili((b.y - HALF) / STEP))
		if top >= bottom:
			continue
		var slope := (b.x - a.x) / (b.y - a.y)
		for y in range(top, bottom):
			spans[y - first].append(a.x + (y * STEP + HALF - a.y) * slope)
	for y in range(first, end):
		var row := spans[y - first]
		if row.size() < 2:
			continue
		row.sort()
		for j in range(1, row.size(), 2):
			var x0 := maxi(0, ceili((row[j - 1] - HALF) / STEP))
			var x1 := mini(W, ceili((row[j] - HALF) / STEP))
			for idx in range(y * W + x0, y * W + x1):
				if _sites[idx]:
					out.append(idx)
	return out


func outline(points: PackedVector2Array, radius: float) -> PackedInt32Array:
	var path := _gesture_path(points, radius)
	match _gesture(path, radius):
		Gesture.STROKE:
			return _stroke_cells(path, radius)
		Gesture.LOOP:
			return polygon(path)
	return PackedInt32Array()


func is_stroke(points: PackedVector2Array, radius: float) -> bool:
	return _gesture(_gesture_path(points, radius), radius) == Gesture.STROKE


func _gesture_path(points: PackedVector2Array, radius: float) -> PackedVector2Array:
	if points.size() < 2 or points.size() > 192 or not (radius > 0. and radius <= 96.):
		return PackedVector2Array()
	var margin := Vector2(160, 160)
	var limit := Vector2(W * STEP, H * STEP) + margin
	for p in points:
		if not p.is_finite() or p.clamp(-margin, limit) != p:
			return PackedVector2Array()
	# Drop collinear samples, allowing for float32 interpolation at map scale.
	return NavigationServer2D.simplify_path(points, .002)


func _gesture(points: PackedVector2Array, radius: float) -> Gesture:
	if points.size() < 2:
		return Gesture.EMPTY
	var origin := points[0] if points[0] < points[-1] else points[-1]
	var previous := points[0]
	var axis := Vector2.ZERO
	var length := 0.
	for p in points:
		length += previous.distance_to(p)
		previous = p
		if p.distance_squared_to(origin) > axis.length_squared():
			axis = p - origin
	# Ignore pointer jitter. Bound work if a malformed path zigzags across
	# the whole map at every sample.
	if axis.length() < HALF or length > 4 * (W + H) * STEP:
		return Gesture.EMPTY
	# A missing side of a square is still a loop. A sweep, even if curved,
	# keeps its round tip. Use travelled distance, never the number of samples.
	if points[0].distance_to(points[-1]) * 3. > length + minf(radius, length * .1):
		return Gesture.STROKE
	# Retracing a straight line back to its origin encloses no usable area.
	var width := axis.length() * HALF
	for p in points:
		if absf((p - origin).cross(axis)) >= width:
			return Gesture.LOOP
	return Gesture.STROKE


func _stroke_cells(points: PackedVector2Array, radius: float) -> PackedInt32Array:
	# A moving round brush sweeps out a capsule per segment. Compute one
	# interval per intersected row, so a long diagonal costs no more than
	# a vertical line. The round caps meet even with sparse touch events.
	var rows: Array[Array] = []
	var limits := Rect2(points[0], Vector2.ZERO)
	for point in points:
		limits = limits.expand(point)
	var first := maxi(0, ceili((limits.position.y - radius - HALF) / STEP))
	var end := mini(H, floori((limits.end.y + radius - HALF) / STEP) + 1)
	var out := PackedInt32Array()
	if first >= end:
		return out
	rows.resize(end - first)
	var r2 := radius * radius
	for n in range(1, points.size()):
		var a := points[n - 1]
		var b := points[n]
		if a == b:
			continue
		if a.y > b.y or (a.y == b.y and a.x > b.x):
			a = points[n]
			b = points[n - 1]
		var dx := b.x - a.x
		var dy := b.y - a.y
		var tilt := radius * dx / sqrt(dx * dx + dy * dy)
		var top := maxi(first, ceili((a.y - radius - HALF) / STEP))
		var bottom := mini(end - 1, floori((b.y + radius - HALF) / STEP))
		for y in range(top, bottom + 1):
			var h := y * STEP + HALF - a.y
			# The left and right tangent points lie on opposite sides of
			# the line. Clamping to the segment selects an end disc instead.
			var u := clampf((h - tilt) / dy, 0., 1.) if dy > 0. else 0.
			var v := clampf((h + tilt) / dy, 0., 1.) if dy > 0. else 1.
			var left := a.x + u * dx - sqrt(maxf(0., r2 - (h - u * dy) ** 2))
			var right := a.x + v * dx + sqrt(maxf(0., r2 - (h - v * dy) ** 2))
			# Preserve exact tangencies after evaluating the circle roots.
			var x0 := maxi(0, ceili((left - HALF - 1e-8) / STEP))
			var x1 := mini(W - 1, floori((right - HALF + 1e-8) / STEP))
			if x0 <= x1:
				rows[y - first].append(x0 * W + x1)
	# Merge overlaps in scanline order before testing land. Every cell costs
	# exactly once and the result is independent of drawing direction.
	for y in range(first, end):
		var row := rows[y - first]
		row.sort()
		var next := 0
		for span: int in row:
			var start := maxi(next, span / W)
			var stop := span % W + 1
			if start >= stop:
				continue
			for idx in range(y * W + start, y * W + stop):
				if _sites[idx]:
					out.append(idx)
			next = stop
	return out


func touching(cells: PackedInt32Array, land: PackedByteArray, f: int, seed := -1) -> PackedInt32Array:
	# Multi-source flood from shared edges. A diagonal corner alone is not
	# a supply route. The returned cells are ordered from the frontier outwards.
	var queue := PackedInt32Array()
	if cells.is_empty() or land.size() != COUNT or f < 0 or f >= _players:
		return queue
	# A town only needs the rows containing its district. Include one
	# extra row either side for the orthogonal probes in the flood.
	var first := 0
	var last := COUNT - 1
	if seed >= 0:
		first = COUNT
		last = -1
		for idx in cells:
			if idx >= 0 and idx < COUNT:
				first = mini(first, idx)
				last = maxi(last, idx)
		if first > last:
			return queue
		first = maxi(0, first - W)
		last = mini(COUNT - 1, last + W)
	var flags := PackedByteArray()
	flags.resize(last - first + 1)
	var owner := f + 1
	for idx in cells:
		var cell := idx - first
		if idx < 0 or idx >= COUNT or flags[cell] or not _sites[idx]:
			continue
		var x := idx % W
		# A district is supplied from its town, even before it changes hands.
		if idx == seed or (seed < 0 and (
			land[idx] == owner
			or (x > 0 and land[idx - 1] == owner)
			or (x < W - 1 and land[idx + 1] == owner)
			or (idx >= W and land[idx - W] == owner)
			or (idx < COUNT - W and land[idx + W] == owner)
		)):
			queue.append(idx)
			flags[cell] = 2
		else:
			flags[cell] = 1
	var head := 0
	while head < queue.size():
		var idx := queue[head]
		var cell := idx - first
		head += 1
		var x := idx % W
		if x > 0 and flags[cell - 1] == 1:
			flags[cell - 1] = 2
			queue.append(idx - 1)
		if x < W - 1 and flags[cell + 1] == 1:
			flags[cell + 1] = 2
			queue.append(idx + 1)
		if idx >= W and flags[cell - W] == 1:
			flags[cell - W] = 2
			queue.append(idx - W)
		if idx < COUNT - W and flags[cell + W] == 1:
			flags[cell + W] = 2
			queue.append(idx + W)
	return queue
