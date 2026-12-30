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
	# Keep a full overland charter with the next council decision imminent.
	# If a harvest is due first, use part of it for the next charter and keep
	# the recruitment reserve in hand. Never pre-spend the harvest itself.
	var reserve := 4
	if g.timers[f] >= s.t + g.INCOME - s.t % g.INCOME:
		reserve = 2
	# Approaching the Beacon often needs the two extra wood for a ferry.
	var ferry := 2 if s.beacon and s.t < g.open_at else 0
	var stock := mini(p.g, p.w - ferry)
	var surplus := stock - reserve
	if surplus <= 0:
		# A string of towns can consume every delivery on another road.
		# If no decision is imminent, let a three-town country defer one
		# charter for its starter field, except when saving for a ferry
		# to the Beacon. Keep recruitment funds intact.
		if ferry or p.settled or stock < 3 or g.timers[f] - s.t < g.INCOME / 2 or g.count(f) < 3:
			return
		surplus = 1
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
	# Size a compact first field for the starter price. Larger harvests
	# can support wider annexations. The real quote still has the last word.
	var extent := 9.5
	if surplus == 1:
		extent = 6.8 if p.settled else 7.8
	elif surplus >= 4 and towns.size() >= 4 and mini(income[0], income[1]) >= 5:
		extent = 12.
	var radius: float = g.frontier.tile_step * extent
	var target := _target(g, f, towns, round_id, phase, radius, need, style)
	if not target.is_finite():
		return
	var points := _contour(g, f, target, radius, phase, need)
	g.frontier.order(g, f, points, PackedInt64Array(), surplus)


func _target(
	g, f: int, towns: Array, cycle: int, phase: float, radius: float, need: int, style: int
) -> Vector2:
	var home: int = g.capital(f)
	var anchors := PackedVector2Array([g.positions[home]])
	var grid = g.frontier.grid
	var land: PackedByteArray = g.s.land
	# Rotate through a bounded sample, including the approaches between towns.
	# Don't use the middle of a strait or a severed road as a starting point.
	var roads := PackedVector2Array()
	var narrow := PackedVector2Array()
	var count := mini(4, towns.size() - 1)
	for k in count:
		var i: int = towns[1 + (cycle + k * (towns.size() - 1) / count) % (towns.size() - 1)]
		var pos: Vector2 = g.positions[i]
		anchors.append(pos)
		for step in g.adj[i].size():
			var j: int = g.adj[i][(step + cycle) % g.adj[i].size()]
			if j == g.BEACON or g.s.who[j] != f or g.cross(i, j):
				continue
			var mid := pos.lerp(g.positions[j], .5)
			var idx: int = grid.index_of(mid)
			if idx < 0 or land[idx] != f + 1 or mid in roads:
				continue
			# Buy across the road to widen both banks, or fill a pocket
			# on either side if the middle is already well developed.
			var before := anchors.size()
			var flank := (pos - mid).orthogonal().normalized() * (radius * .6)
			for side in [mid + flank, mid - flank]:
				var edge: int = grid.index_of(side)
				if edge >= 0 and grid.site(edge) >= 0 and not land[edge]:
					anchors.append(side)
			# A developed road shouldn't hide a thinner one at the same town.
			if anchors.size() == before:
				continue
			if anchors.size() == before + 2:
				narrow.append(mid)
			roads.append(mid)
			break
	var best := -INF
	var target := Vector2.INF
	var axis := Vector2.from_angle(phase)
	for mid in roads:
		var value := _score(g, f, mid, axis, radius, need, style, true)
		if mid in narrow:
			value += 12. # One patrol can cover both open sides.
		if value > best:
			best = value
			target = mid
	for k in anchors.size():
		var anchor := anchors[k]
		var cell: int = grid.index_of(anchor)
		if cell < 0:
			continue
		if not land[cell]:
			var value := _score(g, f, anchor, axis, radius, need, style)
			if value > best:
				best = value
				target = anchor
			continue
		var rays := 8 if k == 0 else 4
		for n in rays:
			var dir := Vector2.from_angle(phase + k * GOLDEN_ANGLE + TAU * n / rays)
			# Probe outwards until we meet a neutral cell. Stop at a coast or
			# neighbour instead of jumping to an unrelated patch further away.
			for step in range(1, 15):
				var pos := anchor + dir * (step * radius * .18)
				var idx: int = grid.index_of(pos)
				if idx < 0 or grid.site(idx) < 0:
					break
				if land[idx] == f + 1:
					continue
				if land[idx] != 0:
					break
				var value := _score(g, f, pos, dir, radius, need, style)
				value -= maxf(0., step - 6.) * 1.6
				if k == 0:
					value += 4. if style == Council.WARDEN else 1.
				if value > best:
					best = value
					target = pos
				break
	return target


func _score(
	g, f: int, pos: Vector2, axis: Vector2, radius: float, need: int, style: int, road := false
) -> float:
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
	if friendly == 0 or foreign > 2 or (road and neutral < 6):
		return -INF
	var score := neutral * (1.45 if style == Council.PIONEER else 1.)
	score += useful * (1.7 if style == Council.STEWARD else .85)
	score += mini(friendly, 6) * 1.7 + mini(opposite, 3) * 3.5
	if road:
		score += 21.
	elif opposite >= 4 or (opposite >= 3 and friendly >= 9):
		# A surrounded pocket has few unclaimed samples. Prefer closing it
		# even when the outer edge promises a larger immediate harvest.
		score += 30.
	score += mini(coast, 4) * (1.65 if style == Council.PILOT else .3)
	return score - foreign * 6.


func _contour(g, f: int, center: Vector2, radius: float, phase: float, need: int) -> PackedVector2Array:
	var grid = g.frontier.grid
	var land: PackedByteArray = g.s.land
	var points := PackedVector2Array()
	for i in SIDES:
		var angle := TAU * i / SIDES
		var dir := Vector2.from_angle(phase + angle)
		var reach := .97 + .09 * sin(angle * 2. + phase) + .065 * cos(angle * 3. - phase)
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
			if step >= 4 and land[idx] == f + 1:
				reach = maxf(reach, step * .2 + .04)
			elif step == 4 and g.frontier.yields[idx] == need:
				reach += .065
		points.append(center + dir * radius * maxf(.05, reach))
	points.append(points[0])
	return points
