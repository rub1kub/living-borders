extends RefCounted
## Patrols follow the occupied cells. A guard waits on the home side of
## each contested road until the actual forces replace it in battle.
var _trails := {}
var _lines := {}
var _revision := []


func contact(sea, lane, origin: int, defender: int) -> Vector2:
	if defender < 0 or lane.water:
		return Vector2.INF
	var grid = sea.model.frontier.grid
	var land: PackedByteArray = sea.model.s.land
	# Walk out from the destination, skipping disconnected enclaves.
	for step in range(2, lane.steps, 2):
		var pt: Vector2 = sea.point_on(lane, origin, 1. - float(step) / lane.steps)
		var idx: int = grid.index_of(pt)
		if grid.site(idx) < 0:
			return Vector2.INF
		if land[idx] != defender + 1:
			return pt
	return Vector2.INF


func _trail(grid, cells: PackedInt32Array) -> PackedVector2Array:
	# The host flood is breadth first. Follow earlier neighbours back
	# to a seed, without jumping between separate patches.
	var path := PackedVector2Array()
	var index := {}
	var idx := cells[-1]
	for k in cells.size():
		index[cells[k]] = k
	for k in 256:
		path.append(grid.center(idx))
		var prev := idx
		for n in [idx - 1, idx + 1, idx - grid.W, idx + grid.W]:
			if index.get(n, cells.size()) < index[prev] and grid.center(idx).distance_squared_to(grid.center(n)) < 10.:
				prev = n
		if prev == idx:
			break
		idx = prev
	path.reverse()
	return path


func _man(sea, battle, pos: Vector2, f: int, left: bool, phase: float, guard: bool):
	if not sea.visible_world.has_point(pos) or sea._water(Vector2i(pos)):
		return
	var pose := 0 if guard and sin(phase) < .25 else int(phase * 2.) % 2
	var tex: Texture2D = battle._figure(sea, f, pose, false, guard, sea.detail < 1.)
	var size := tex.get_size()
	var foot := pos.round()
	sea.line(foot + Vector2.LEFT * 2, foot + Vector2.RIGHT * 2, Color("25302380"), 1.5)
	sea.draw_texture_rect(tex, Rect2(foot - size * Vector2(.5, 1.), size * Vector2(-1 if left else 1, 1)), false)


func _patrol(sea, battle, claim: Dictionary, cache: Dictionary):
	var cells: PackedInt32Array = claim.cells
	if cells.is_empty():
		return
	var id := Vector3i(claim.f, claim.start, cells[-1])
	if not _trails.has(id):
		_trails[id] = _trail(sea.model.frontier.grid, cells)
	var path: PackedVector2Array = _trails[id]
	cache[id] = path
	var t := clampf((sea.app.now() - claim.start) / maxf(1., claim.end - claim.start), 0., 1.)
	var phase := t * (path.size() - 1)
	var k := floori(phase)
	var front := path[k].lerp(path[mini(k + 1, path.size() - 1)], phase - k)
	if not sea.visible_world.has_point(front):
		return
	if sea.overview or sea.detail < .5:
		sea.draw_circle(front, 5. / sea.factor, Color("202534"))
		sea.draw_circle(front, 3.5 / sea.factor, sea.INKS[claim.f])
		return
	var axis := path[maxi(k - 3, 0)].direction_to(path[mini(k + 3, path.size() - 1)])
	for i in range(-1, 2):
		var p := front + i * axis.orthogonal() * 7. - axis * absf(i) * 4.
		_man(sea, battle, p, claim.f, axis.x < 0., sea.clock * 4. + i + 2., false)
	sea.flag(front + Vector2(2, -8), claim.f, false)


func draw(sea, battle):
	var g = sea.model
	var s = g.s
	var key := [g.get_instance_id(), s.land_rev]
	if _revision != key:
		if not _revision or _revision[0] != key[0]:
			_trails.clear()
		_lines.clear()
		_revision = key
	if s.claims or _trails:
		var current := {}
		for claim in s.claims:
			_patrol(sea, battle, claim, current)
		_trails = current
	if sea.overview or sea.detail < .72 or not s.get("wars", {}):
		return
	for lane in sea.visible_lanes:
		if lane.water or lane.steps < 68:
			continue
		var owner: int = s.who[lane.from]
		var rival: int = s.who[lane.to]
		if owner < 0 or rival < 0 or owner == rival or not g.at_war(owner, rival):
			continue
		if g.job_at(lane.from).get("kind", -1) == g.ATTACK or g.job_at(lane.to).get("kind", -1) == g.ATTACK:
			continue
		_watch(sea, battle, lane, lane.from, lane.to, owner)
		_watch(sea, battle, lane, lane.to, lane.from, rival)


func _watch(sea, battle, lane, i: int, other: int, owner: int):
	var g = sea.model
	var key := Vector2i(i, other)
	if not _lines.has(key):
		_lines[key] = contact(sea, lane, other, owner)
	var at: Vector2 = _lines[key]
	if not at.is_finite() or not sea.visible_world.has_point(at):
		return
	var axis := at.direction_to(sea.sites[i])
	var base := at + axis * 8.
	if base.distance_to(sea.sites[i]) < 21.:
		return
	for n in [-1, 1]:
		var pos: Vector2 = base + axis.orthogonal() * (n * 6. + 4. * sin(sea.clock * .52 + i))
		var cell: int = g.frontier.grid.index_of(pos)
		if cell >= 0 and g.s.land[cell] == owner + 1:
			_man(sea, battle, pos, owner, axis.x > 0., sea.clock + i + n + 2, true)
	if g.Works.active(g, i, g.Works.BATTERY):
		var pos := (base + axis * 12.).round()
		if not sea._water(Vector2i(pos)):
			battle._draw_train(sea, {"pos": pos, "side": -1. if axis.x > 0. else 1., "team": owner,
				"gun": true, "wet": false, "opacity": 1., "age": -1.}, sea.clock)
