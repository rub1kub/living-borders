extends RefCounted
## Split a road once at the actual shoreline. A carrier belongs to one stretch
## of road for the entire round trip. Only the parcel changes hands.
const INK := Color("392c26")
const PLANK := Color("9e693e")
const SUN := Color("e2b770")
const HANDOFF := 17
enum { ROAD, SEA, RELAY }


static func plan(sea, r) -> Dictionary:
	if r.has("freight"):
		return r.freight
	var runs: Array[Vector3i] = []
	var bridges: Array[Vector2i] = []
	var wet := false
	var start := 0
	for k in r.steps + 1:
		var pos: Vector2 = sea._path_point(r, float(k) / r.steps)
		var water: bool = sea._water(Vector2i(pos))
		if k and water != wet:
			# A brook can carry a short timber span, but not a ferry.
			if wet and start and k - start < 22:
				bridges.append(Vector2i(start - 1, k))
				start = runs.pop_back().x
			else:
				runs.append(Vector3i(start, k - 1, int(wet)))
				start = k
		wet = water
	runs.append(Vector3i(start, r.steps, int(wet)))
	var stops := PackedFloat32Array()
	for leg in runs:
		var room := mini((leg.y - leg.x) / 2, 10 if leg.z else 7)
		for k in [leg.x + (room if leg.x > 0 else 0), leg.y - (room if leg.y < r.steps else 0)]:
			stops.append(float(k) / r.steps)
	var data := {"runs": runs, "bridges": bridges, "stops": stops}
	if r.has("water"):
		r.freight = data
	return data


static func _timber(sea, p: Vector2, q: Vector2):
	var normal := p.direction_to(q).orthogonal()
	sea.line(p, q, INK, 6)
	sea.line(p, q, PLANK, 4)
	for n in range(0, int(p.distance_to(q)), 3):
		var step := p.move_toward(q, n)
		sea.line(step - normal * 2., step + normal * 2., SUN)
	for end in [p, q]:
		for side in [-2, 2]:
			var post: Vector2 = (end + normal * side).round()
			sea.draw_rect(Rect2(post - Vector2(1, 3), Vector2(2, 5)), INK)
			sea.draw_rect(Rect2(post - Vector2(1, 3), Vector2(2, 1)), SUN)


static func _crate(sea, p: Vector2):
	var corner := p.round() - Vector2(2, 4)
	sea.draw_rect(Rect2(corner, Vector2(5, 4)), INK)
	sea.draw_rect(Rect2(corner + Vector2.ONE, Vector2(3, 2)), SUN)
	sea.draw_rect(Rect2(corner + Vector2(2, 1), Vector2(1, 2)), PLANK)


static func _load_point(pos: Vector2, left: bool, aboard: int) -> Vector2:
	return pos - Vector2(-3 if left else 3, 3 if aboard else 5)


# Return the kind of a continuous road so callers can keep their own
# wagon and escort. An ice bridge also carries a wagon the whole way.
static func transfer(sea, r, start: int, u: float, team := -1, trim := Color.WHITE) -> int:
	if sea.model.iced(r.from, r.to):
		return ROAD
	var data := plan(sea, r)
	for span in data.bridges:
		var p: Vector2 = sea._path_point(r, float(span.x) / r.steps)
		if sea.visible_world.has_point(p):
			_timber(sea, p, sea._path_point(r, float(span.y) / r.steps))
	var legs: Array = data.runs
	if legs.size() == 1:
		return legs[0].z
	var reverse: bool = start != r.from
	var phase: float = (1. - u if reverse else u) * (r.steps + HANDOFF * (legs.size() - 1))
	var stops: PackedFloat32Array = data.stops
	var load := Vector2.INF
	for n in legs.size():
		var leg: Vector3i = legs[n]
		var begin := leg.x + HANDOFF * n
		var end := leg.y + HANDOFF * n
		if n > 0:
			var from := stops[n * 2 - 1]
			var to := stops[n * 2]
			var a: Vector2 = sea._path_point(r, from)
			var b: Vector2 = sea._path_point(r, to)
			if sea.visible_world.has_point(a):
				# Leave room for the waiting horse on the dry side.
				var gap := minf(6., a.distance_to(b) * .4)
				_timber(sea, a.move_toward(b, gap) if leg.z else a, b if leg.z else b.move_toward(a, gap))
			if phase > begin - HANDOFF - 1 and phase < begin:
				var t := smoothstep(begin - HANDOFF - 1, begin, phase)
				a = _load_point(a, sea._faces_left(r, start, 1. - from if reverse else from), legs[n - 1].z)
				b = _load_point(b, sea._faces_left(r, start, 1. - to if reverse else to), leg.z)
				load = a.lerp(b, t) - Vector2(0, 5 * sin(t * PI))
		var progress := clampf((phase - begin) / maxf(1., end - begin), 0., 1.)
		var at := lerpf(stops[n * 2], stops[n * 2 + 1], progress)
		var pos: Vector2 = sea._path_point(r, at)
		if not sea.visible_world.has_point(pos):
			continue
		var left: bool = sea._faces_left(r, start, 1. - at if reverse else at)
		if leg.z:
			var lift := roundf(sin(sea.app.now() * 2.17 + n) * .72)
			sea.line(pos - Vector2(8, 0), pos + Vector2(8, 0), Color("b5e7deaa"))
			sea.sprite("boat", pos + Vector2(0, 1 + lift), trim, left)
		elif leg.y - leg.x < 14:
			sea.sprite("person0", pos, trim, left)
		else:
			sea.sprite("cart", pos, Color.WHITE, left)
		if phase >= begin and phase <= end:
			load = _load_point(pos, left, leg.z)
			if team >= 0:
				sea.flag(pos - Vector2(0, 15 if leg.z else 7), team, false)
	if load.is_finite() and sea.detail >= .9:
		_crate(sea, load)
	return RELAY
