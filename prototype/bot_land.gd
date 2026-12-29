extends RefCounted
## Civilian land orders. Search locally on the public map, then price just the
## chosen outline. Settlement, war and the deck remain the council's decisions.
const Council = preload("res://bots.gd")
const PERIOD := 17
const SIDES := 16
const GOLDEN_ANGLE := 2.39996323


func turn(g, f: int) -> void:
	var s = g.s
	# Different seconds for all 16 seats, independent of turn order and game RNG.
	var elapsed: int = s.t - 2 * g.INCOME
	if elapsed < 0 or elapsed % PERIOD != (f * 7) % PERIOD:
		return
	if s.winner >= 0 or not g.alive(f):
		return
	var p = s.f[f]
	# A village with a ferry costs 4 food and 6 wood. Keep two more food for
	# recruitment. Don't delay the first foundation to buy a field.
	var surplus := mini(p.g - 6, p.w - 6)
	if surplus <= 0:
		return
	for claim in s.claims:
		if claim.f == f:
			return
	var towns: Array = g.connected(f)
	if towns.size() < 2 and s.t < 4 * g.INCOME:
		return
	var capital: int = g.capital(f)
	if g.job_at(capital).get("kind", -1) == g.ATTACK:
		return
	var style: int = g.planner.styles[f] if f < g.planner.styles.size() else f % 4
	var income: Array = g.income(f)
	var need := int(p.w + 2 * income[1] < p.g + 2 * income[0])
	var round_id := elapsed / PERIOD
	var phase: float = GOLDEN_ANGLE * (round_id + f * 3) + (g.map_data.seed % 360) * PI / 180.
	var generous := surplus >= 4 and towns.size() >= 4 and mini(income[0], income[1]) >= 5
	var radius: float = g.frontier.tile_step * (10.8 if generous else 9.2)
	var target := _target(g, f, towns, round_id, phase, radius, need, style)
	if not target.is_finite():
		return
	var points := _contour(g, f, target, radius, phase, need)
	if _civilian(g, f, points, surplus):
		g.claim(f, points)


func _civilian(g, f: int, points: PackedVector2Array, surplus: int) -> bool:
	# claim() already runs the authoritative preview. A dry outline bounds the
	# cost from above, without a second flood fill or scanning all live claims.
	var land: PackedByteArray = g.s.land
	var free := 0
	for idx in g.frontier.grid.outline(points, g.frontier.brush()):
		if not land[idx]:
			free += 1
		elif land[idx] != f + 1:
			return false
	if free > surplus * 320 * g.frontier.cells_per_tile:
		# The coast or an order in flight can make the actual price lower.
		var q = g.frontier.preview(g, f, points)
		return not q.err and not q.foreign and not q.u and q.g <= surplus and q.w <= surplus
	return free > 0


func _target(
	g, f: int, towns: Array, cycle: int, phase: float, radius: float, need: int, style: int
) -> Vector2:
	var home: int = g.capital(f)
	var anchors := PackedVector2Array([g.positions[home]])
	var grid = g.frontier.grid
	var land: PackedByteArray = g.s.land
	# Rotate through a bounded sample, including the approaches between towns.
	# Don't use the middle of a strait or a severed road as a starting point.
	var count := mini(3, towns.size() - 1)
	for k in count:
		var i: int = towns[1 + (cycle + k * (towns.size() - 1) / count) % (towns.size() - 1)]
		var pos: Vector2 = g.positions[i]
		anchors.append(pos)
		for j in g.adj[i]:
			if j == g.BEACON or g.s.who[j] != f:
				continue
			var mid := pos.lerp(g.positions[j], .5)
			var idx: int = grid.index_of(mid)
			if idx >= 0 and land[idx] == f + 1:
				anchors.append(mid)
				break
	var best := -INF
	var target := Vector2.INF
	for k in anchors.size():
		var anchor := anchors[k]
		var rays := 8 if k == 0 else 4
		for n in rays:
			var dir := Vector2.from_angle(phase + k * GOLDEN_ANGLE + TAU * n / rays)
			# Probe outwards until we meet a neutral cell. Stop at a coast or
			# neighbour instead of jumping to an unrelated patch further away.
			for step in range(1, 17):
				var pos := anchor + dir * (step * radius * .18)
				var idx: int = grid.index_of(pos)
				if idx < 0 or grid.site(idx) < 0:
					break
				if land[idx] == f + 1:
					continue
				if land[idx] != 0:
					break
				var value := _score(g, f, pos, dir, radius, need, style)
				if k == 0:
					value += 4. if style == Council.WARDEN else 1.
				if value > best:
					best = value
					target = pos
				break
	return target


func _score(g, f: int, pos: Vector2, axis: Vector2, radius: float, need: int, style: int) -> float:
	var grid = g.frontier.grid
	var land: PackedByteArray = g.s.land
	var yields: PackedByteArray = g.frontier.yields
	var friendly := 0
	var opposite := 0
	var neutral := 0
	var useful := 0
	var coast := 0
	var foreign := 0
	# Opposing friendly banks indicate a gap or an inlet in the border.
	# Closing one is usually more valuable than making another long finger.
	for n in 8:
		var dir := axis.rotated(PI * n / 8.)
		var sides := 0
		for sign_x in [-1., 1.]:
			var sample: Vector2 = pos + dir * (radius * (.52 if n % 2 == 0 else .86) * sign_x)
			var idx: int = grid.index_of(sample)
			if idx < 0 or grid.site(idx) < 0:
				coast += 1
			elif land[idx] == f + 1:
				friendly += 1
				sides += 1
			elif land[idx] == 0:
				neutral += 1
				useful += int(yields[idx] == need)
			else:
				foreign += 1
		opposite += int(sides == 2)
	if friendly == 0 or foreign > 2:
		return -INF
	var score := neutral * (1.45 if style == Council.PIONEER else 1.)
	score += useful * (1.7 if style == Council.STEWARD else .85)
	score += mini(friendly, 6) * 1.7 + mini(opposite, 3) * 3.5
	if opposite >= 5:
		# A surrounded pocket has few unclaimed samples. Prefer closing it
		# even when the outer edge promises a larger immediate harvest.
		score += 16.
	score += mini(coast, 4) * (1.65 if style == Council.PILOT else .3)
	return score - foreign * 6.


func _contour(g, f: int, center: Vector2, radius: float, phase: float, need: int) -> PackedVector2Array:
	var grid = g.frontier.grid
	var land: PackedByteArray = g.s.land
	var points := PackedVector2Array()
	for i in SIDES:
		var angle := TAU * i / SIDES
		var dir := Vector2.from_angle(phase + angle)
		var reach := .96 + .12 * sin(angle * 2. + phase) + .09 * cos(angle * 3. - phase)
		# Follow useful ground, hug friendly banks and trim the arc short of
		# competing borders. The authoritative preview checks every cell.
		for step in range(1, 7):
			var idx: int = grid.index_of(center + dir * (radius * step * .2))
			if idx < 0 or grid.site(idx) < 0:
				reach = minf(reach, step * .2)
				break
			if land[idx] != 0 and land[idx] != f + 1:
				reach = minf(reach, (step - 1) * .2)
				break
			if step == 4 and (land[idx] == f + 1 or g.frontier.yields[idx] == need):
				reach += .09
		points.append(center + dir * radius * maxf(.05, reach))
	points.append(points[0])
	return points
