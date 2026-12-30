extends RefCounted
## Patrols follow the occupied cells. A guard waits on the home side of
## each contested road until the actual forces replace it in battle.
var _trails := {}
var _lines := {}
var _revision := []


# A rescue road need not share a single tile with the attacking road.
func on_screen(sea, job: Dictionary, now: float) -> bool:
	for troop in job.get("relief", []):
		if now < troop.start or now > troop.arrival:
			continue
		var path: PackedInt32Array = troop.path
		for n in range(1, path.size()):
			var road: Dictionary = sea.paths.get(sea.path_id(path[n - 1], path[n]), {})
			if road and sea.visible_world.intersects(road.bounds):
				return true
	return false


func _impulse(age: float) -> float:
	return smoothstep(.0, .30, age) * (1. - smoothstep(.32, .96, age))


func surge(job: Dictionary, now: float) -> float:
	var swing := 0.
	for troop in job.get("relief", []):
		swing -= _impulse(now - troop.arrival) * (3. + troop.strength)
	if job.has("counter") and job.counter.get("joined", false):
		swing += _impulse(now - job.counter.arrival) * (3. + job.counter.strength)
	return clampf(swing, -5., 5.)


# Weight each leg like the host, normalising to its committed arrival time
# even when an ice bridge melts in transit. Follow the actual curved paths.
func _road(sea, troop: Dictionary, now: float) -> Dictionary:
	var g = sea.model
	var path: PackedInt32Array = troop.path
	var costs := PackedInt32Array()
	var total := 0
	for n in range(1, path.size()):
		var a := path[n - 1]
		var b := path[n]
		var delay := 2 + ceili(g.positions[a].distance_to(g.positions[b]) / 105.)
		if g.cross(a, b) and not g.iced(a, b):
			delay += 2
		total += delay
		costs.append(total)
	var elapsed := total * clampf((now - troop.start) / maxf(1., troop.arrival - troop.start), 0., 1.)
	var before := 0
	for n in costs.size():
		if elapsed <= costs[n]:
			var a := path[n]
			var b := path[n + 1]
			var lane: Dictionary = sea.paths.get(sea.path_id(a, b), {})
			if not lane:
				return {}
			var u := (elapsed - before) / (costs[n] - before)
			var last := n == costs.size() - 1
			var pos: Vector2 = sea.point_on(lane, a, u)
			var back: Vector2 = sea.point_on(lane, a, maxf(.0, u - .065))
			var next: Vector2 = sea.point_on(lane, a, minf(1., u + .065))
			return {"pos": pos, "axis": back.direction_to(next), "ice": g.iced(a, b), "last": last,
				"leg": n, "u": u}
		before = costs[n]
	return {}


# Draw the actual bends and changes of road, even if the target is off
# screen. Only the remaining section gets a moving head. Counter columns
# use the same approach to the gate as the main force, not its whole road.
func _link(sea, battle, job: Dictionary, troop: Dictionary, stage: Dictionary,
		sample: Dictionary, progress: float, strength: float, elapsed: float):
	var guard := troop.has("path")
	var path: PackedInt32Array = troop.path if guard else PackedInt32Array([job.a, job.b])
	var past := PackedVector2Array()
	var ahead := PackedVector2Array()
	for leg in path.size() - 1:
		var a := path[leg]
		var lane: Dictionary = sea.paths.get(sea.path_id(a, path[leg + 1]), {})
		if not lane or not sea.visible_world.intersects(lane.bounds):
			continue
		var end: float = 1. if guard else progress
		var size: float = lane.steps * sea.factor * (1. if guard else stage.stop * end)
		if size < 18.:
			continue
		var start := minf(.24, maxf(7., 10. * sea.factor) / size)
		var stop := 1. - start if guard else 1.
		var steps := clampi(ceili(size * (stop - start) / 5.), 2, 80)
		for k in steps + 1:
			var u := lerpf(start, stop, float(k) / steps) * end
			var p: Vector2 = sea.point_on(lane, a, u) if guard else battle._column(sea, job, stage, lane, u)
			if leg < sample.leg or (leg == sample.leg and u < sample.u):
				past.append(p)
			else:
				ahead.append(p)
		# Split the track at every town. Do not cut across its roofs.
		var dye: Color = battle._ink(sea, troop.f if guard else job.f)
		battle._track(sea, past, ahead, dye, clampf(.92 / sea.factor, .48, 9.), strength, elapsed)
		ahead.clear()
		past.clear()


func reinforcements(sea, battle, job: Dictionary, frame, stage: Dictionary, progress: float, push: float):
	var index := 0
	for troop in job.get("relief", []):
		_column(sea, battle, job, troop, frame, stage, progress, push, index)
		index += 1
	if job.has("counter"):
		_column(sea, battle, job, job.counter, frame, stage, progress, push, -1)


# A road arriving from the front requires a half turn. Keep the ranks
# spaced and turn on the same side even if the last bend crosses 180°.
func _wheel(axis: Vector2, face: Vector2, approach: Vector2, join: float) -> Vector2:
	if axis.is_zero_approx():
		return face.normalized()
	var turn := approach.angle_to(face)
	return axis.rotated((turn + axis.angle_to(approach)) * join)


# Join the rear from a flank. During a long approach, early-arriving
# defenders wait at their own gate and the second wave follows the first.
func _column(sea, battle, job: Dictionary, troop: Dictionary, frame, stage: Dictionary,
		progress: float, push: float, index: int):
	var now: float = frame.clock
	if now < troop.start:
		return
	var guard := index >= 0
	var team: int = troop.f if guard else job.f
	var age: float = now - troop.arrival
	var t: float = frame.t
	var scale: float = frame.unit
	var face: Vector2 = stage.axis * (-1. if guard else 1.)
	var flank := -1. if index == 1 else 1.
	var depth := 28. if index == 2 else 19.
	var offset := Vector2(0, (9. if index == 2 else 20.) * flank)
	var engage := smoothstep(frame.deploy, .5, t) if guard else smoothstep(-.25, .87, t)
	var rear: Vector2 = frame.gate if guard else frame.rear
	var lost := maxf(.0, push if guard else -push) * smoothstep(4.56, 5.95, t)
	var won := maxf(.0, -push if guard else push) * smoothstep(4.52, 5.84, t)
	var attack: Vector3 = battle._motion(t - .08, int(flank), guard)
	var distance := depth - 6. * attack.y - 12. * won + 3. * attack.z
	var rank: Vector2 = frame.contact + (offset - face * distance) * scale
	var dest := (rear + (offset * .5 - face * 9.) * scale).lerp(rank, engage)
	dest = dest.lerp(rear, lost)
	var axis := face.normalized()
	var pos := dest
	var ice: bool = frame.ice
	var join := 1.
	if age < 0.:
		var sample: Dictionary
		if guard:
			sample = _road(sea, troop, now)
			if not sample:
				return
			pos = sample.pos
			axis = sample.axis
			ice = sample.ice
			join = smoothstep(-1.18, .0, age) if sample.last else 0.
		else:
			var lane = sea.paths[sea.path_id(job.a, job.b)]
			var u := progress * clampf((now - troop.start) / maxf(1., troop.arrival - troop.start), 0., 1.)
			sample = {"leg": 0, "u": u}
			pos = battle._column(sea, job, stage, lane, u)
			var forward: Vector2 = battle._column(sea, job, stage, lane, minf(1., u + .05))
			axis = pos.direction_to(forward)
			join = smoothstep(-1.03, .0, age)
		if ((guard or t >= 0.) and (battle._guides.has(job.b) or sea.app.me == team)):
			var elapsed: float = now - troop.start
			var opacity := .92 * smoothstep(0., .28, elapsed) * (1. - join)
			if opacity > .03:
				_link(sea, battle, job, troop, stage, sample, progress, opacity, elapsed)
		pos = pos.lerp(dest, join)
		if join > 0.:
			var approach := face
			if guard:
				var path: PackedInt32Array = troop.path
				approach = sea.sites[path[-2]].direction_to(sea.sites[path[-1]])
				# Use the same side of the yard through the entire turn.
				if approach.dot(face) > .0:
					pos.y += 17. * sin(PI * join) * minf(1.4, scale)
			axis = _wheel(axis, face, approach, join)
	if not sea.visible_world.grow(30. * scale).has_point(pos):
		return
	var facing := -1. if axis.x < 0. else 1.
	var wet: bool = not ice and sea._water(Vector2i(pos.round()))
	var opacity := smoothstep(0., .16, now - troop.start) * (1. - .95 * lost)
	if opacity < .02:
		return
	var count: int = troop.strength + 1
	var marching := age < 0. or engage < .96 or lost > .05 or won > .05
	if wet:
		pos.y += sin(now * 3.5 + index) * .78 * scale
		# The ferry can be miles from the battlefield. Its wake must not
		# turn a land engagement's dust into spray or suppress side clashes.
		frame.units.append([pos + Vector2(0, .25)])
	# Keep the small standard visible through the first push.
	var furl := .08 if frame.tiny else .38
	for n in count:
		var gait := now * 3.1 + n * .37 + index
		var stagger := Vector2(-(n * 7.), 4. if n == 1 else -3. if n else 0.)
		if ice and age < 0.:
			# The frozen lane is only a few pixels wide. Keep single file
			# until the guard steps ashore and fans out to meet the ranks.
			stagger.y *= join
		var foot := pos + (axis * stagger.x + axis.orthogonal() * stagger.y) * scale
		if wet:
			foot = pos + Vector2((n - (count - 1.) * .5) * 6., 0.) * scale
		elif not ice:
			foot = battle._footing(sea, foot, pos.round(), false, scale)
		if not wet:
			sea.draw_rect(Rect2(foot - Vector2(4, 1) * scale, Vector2(8, 2) * scale), Color("1d292d", .64 * opacity))
			if marching:
				foot.y -= maxf(0., sin(gait * TAU)) * scale
		var pose := floori(gait * 2.) % 2 if marching else 2 if attack.y > .4 else 3 if attack.z > .45 else 0
		if n == count - 1 and age < furl + .48 and lost < .1:
			var fold := smoothstep(furl, furl + .48, age)
			var lift := .51 if frame.tiny else .51 + .23 * _impulse(age)
			frame.flags.append([foot, team, facing, fold, guard, lift, true])
			pose = 4
		frame.units.append([foot, team, pose, false, (facing < 0.) != (lost > .5), guard, opacity])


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


func _sentry(sea, pos: Vector2, f: int, left: bool, phase: float, night: float,
		lamp: bool, alpha := 1.):
	# Off the battlefield these are the same seven-pixel figures as the
	# watch at a fort. The world has already received its night wash.
	var pose := 0 if sin(phase) < .25 else int(phase * 2.) % 2
	var foot := pos.round()
	var light := Color(Color.WHITE.lerp(sea.day.NIGHT, .18 * night), alpha)
	var dye: Color = sea.INKS[f] * light
	sea.draw_rect(Rect2(foot - Vector2(2, 0), Vector2(5, 1)), Color("16251f", .5 * alpha))
	sea.sprite("person" + str(pose), foot, light, left)
	sea.draw_rect(Rect2(foot - Vector2(1, 6), Vector2(3, 1)), dye)
	sea.draw_rect(Rect2(foot - Vector2(1, 3), Vector2(3, 1)), dye)
	var hand := foot + Vector2(-3 if left else 1, -4)
	sea.draw_rect(Rect2(hand, Vector2(3, 3)), Color("202b2e", alpha))
	sea.draw_rect(Rect2(hand + Vector2.ONE, Vector2(1, 2)), dye)
	if lamp and night > .1:
		var wick := hand + Vector2(-1 if left else 3, 1)
		sea.day._glow(sea, wick, 7, .32 * night * alpha)
		sea.draw_rect(Rect2(wick, Vector2.ONE), Color("ffce6a", night * alpha))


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
	var pose := int(sea.clock * 8.) % 2
	var tex: Texture2D = battle._figure(sea, claim.f, pose, false, false, sea.detail < 1.)
	var size := tex.get_size()
	for i in range(-1, 2):
		var p := (front + i * axis.orthogonal() * 7. - axis * absf(i) * 4.).round()
		if not sea.visible_world.has_point(p) or sea._water(Vector2i(p)):
			continue
		sea.line(p + Vector2.LEFT * 2, p + Vector2.RIGHT * 2, Color("253023", .5), 1.5)
		sea.draw_texture_rect(tex, Rect2(p - size * Vector2(.5, 1.),
			size * Vector2(-1 if axis.x < 0. else 1, 1)), false)
	sea.flag(front + Vector2(2, -8), claim.f, false)


func draw(sea, battle):
	var g = sea.model
	var s = g.s
	var key := [g.get_instance_id(), s.land_rev, g.plot_revision]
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
	if sea.overview or sea.detail < .62:
		return
	var now: float = clampf(sea.app.now(), s.t, s.t + .99999)
	var night: float = sea.day.sky(now).z if sea.app.options.day and (sea.app.running or sea.app.page == "watch") else 0.
	var fighting := {}
	for order in s.jobs:
		if order.kind == g.ATTACK:
			fighting[order.b] = true
	# An occupation can outlast the public report and the war itself.
	for i in sea.visible_sites:
		if s.who[i] >= 0 and i != g.BEACON and i not in fighting and i not in sea.moving:
			var count: int = g.occupation(i, s.t)
			if count:
				_garrison(sea, i, count, now, night)
	if sea.detail < .72 or not s.get("wars", {}):
		return
	for lane in sea._visible_roads:
		if lane.water or lane.steps < 68:
			continue
		var owner: int = s.who[lane.from]
		var rival: int = s.who[lane.to]
		if owner < 0 or rival < 0 or owner == rival or not g.at_war(owner, rival):
			continue
		if lane.from in fighting or lane.to in fighting or lane.from in sea.moving or lane.to in sea.moving:
			continue
		var pair := Vector3i(lane.from, lane.to, owner * g.seats + rival)
		if not _lines.has(pair):
			# An atlas edge can skip a border town. Consult both sides
			# once per border revision, using the host's access rule.
			var open: bool = (g.front_access.allows(g, rival, lane.to, lane.from)
				and g.front_access.allows(g, owner, lane.from, lane.to))
			_lines[pair] = [contact(sea, lane, lane.to, owner),
				contact(sea, lane, lane.from, rival)] if open else []
		var posts: Array = _lines[pair]
		if posts:
			_watch(sea, battle, posts[0], lane.from, owner, now, night)
			_watch(sea, battle, posts[1], lane.to, rival, now, night)


func _garrison(sea, i: int, count: int, now: float, night: float):
	var g = sea.model
	var remaining: float = g.s.villages[i].watch_until - now
	var age: float = g.HOLD_GROUND - remaining
	# Let the victorious column file into the gate, then take up one post
	# per actual point of defence. Retrace those steps at the end of duty.
	var gate: Vector2 = sea.sites[i] + Vector2(0, 2)
	for n in count:
		var leg := smoothstep(1.2, 2.4, age - .2 * n) * smoothstep(0., 1.25, remaining)
		if leg <= .01:
			continue
		var side := -1 if n == 0 else 1
		var pos := gate + Vector2(side * 7, 5) * leg
		if not sea.parish._walkable(sea, i, pos):
			pos = gate + Vector2(side * 4, 1) * leg
			if not sea.parish._walkable(sea, i, pos):
				continue
		var phase := now * 4. if leg < 1. else 0.
		_sentry(sea, pos, g.s.who[i], (side < 0) != (remaining < 1.25), phase,
			night, true, smoothstep(0., .46, leg))


func _watch(sea, battle, at: Vector2, i: int, owner: int, now: float, night: float):
	var g = sea.model
	if not at.is_finite() or not sea.visible_world.has_point(at):
		return
	var axis := at.direction_to(sea.sites[i])
	var base := at + axis * 8.
	if base.distance_to(sea.sites[i]) < 21.:
		return
	var swing := 4. * sin(now * .52 + i)
	var lamp := true
	for n in [-1, 1]:
		var pos: Vector2 = base + axis.orthogonal() * (n * 6. + swing)
		if sea.parish._walkable(sea, i, pos):
			_sentry(sea, pos, owner, axis.x > 0., now + i + n + 2, night, lamp)
			lamp = false
	if g.Works.active(g, i, g.Works.BATTERY):
		var pos := (base + axis * 12.).round()
		if sea.parish._walkable(sea, i, pos):
			battle._draw_train(sea, {"pos": pos, "side": -1. if axis.x > 0. else 1., "team": owner,
				"gun": true, "wet": false, "opacity": 1., "age": -1.}, now)
