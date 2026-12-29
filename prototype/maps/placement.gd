extends RefCounted
## Positions are planned in cell coordinates. Only the public result uses world units.
const W := 280
const H := 160
const STRIDE := W + 1
const Rules = preload("res://match_rules.gd")
const CENTER := Vector2(139.5, 79.5)
const SPACING := 55.0 / 3.0
const CORNERS := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]


static func arrange(tiles: PackedByteArray, seed_value: int, kind: String, size_scale: int = 3) -> Array:
	var target := Rules.towns(size_scale) + 1
	if target <= 1 or tiles.size() != W * H:
		return []
	# A summed-area table makes the cost of checking both growth radii constant.
	# Keep one land candidate per 4x4 block, including thin coasts and tiny islands.
	var sums := PackedInt32Array()
	sums.resize(STRIDE * (H + 1))
	var samples := PackedInt32Array()
	samples.resize((W >> 2) * (H >> 2))
	samples.fill(-1)
	var beacon := Vector2.ZERO
	var best := INF
	var mirror := kind == "wall"
	for y in H:
		var row := 0
		for x in W:
			var i := y * W + x
			if tiles[i]:
				row += 1
				var p := Vector2(x, y)
				var d := p.distance_squared_to(CENTER)
				if d < best:
					best = d
					beacon = p
				var block := (y >> 2) * (W >> 2) + (x >> 2)
				if samples[block] == -1 or ((x & 3) == 1 and (y & 3) == 1):
					samples[block] = i
				if mirror and not tiles[y * W + W - 1 - x]:
					mirror = false
			sums[i + y + STRIDE + 1] = sums[i + y + 1] + row
	var count := sums[-1]
	if count < target:
		return []
	if count < samples.size():
		samples.clear()
		for i in tiles.size():
			if tiles[i]:
				samples.append(i)

	var points := PackedVector2Array()
	var costs := PackedVector2Array()
	for i in samples:
		if i < 0:
			continue
		var x := i % W
		var y := floori(float(i) / W)
		var p := Vector2(x, y)
		if p == beacon or (mirror and (x >= W / 2 or _opposite(p) == beacon)):
			continue
		points.append(p)
		var coast := 1.0 - _area(sums, x, y, 8) / 289.0
		var growth := 1.0 - _area(sums, x, y, 20) / 1681.0
		var edge := mini(mini(x, W - 1 - x), mini(y, H - 1 - y))
		var loss := 30.0 * coast + 38.0 * growth + 2.0 * maxi(0, 17 - edge)
		# Leave dry ground for the keep and the ring of houses around it.
		# A narrow island is still playable when there is no room inland.
		loss += 45.0 * (1.0 - _area(sums, x, y, 5) / 121.0)
		loss += 280.0 * maxf(0.0, growth - 0.70)
		costs.append(Vector2(loss, 9.0 * coast))

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var spread := Vector2(rng.randi_range(76, 86), rng.randi_range(39, 46))
	var countries := [0, 3] if mirror else [0, 1, 2, 3]
	var sites := []
	sites.resize(21)
	sites[20] = beacon
	# Reconsider the first starts once all other capitals are known.
	for pass_index in 2:
		for f in countries:
			var goal: Vector2 = CENTER + CORNERS[f] * spread
			best = INF
			var choice := Vector2.ZERO
			for i in points.size():
				var p := points[i]
				var score := p.distance_to(goal) + costs[i].x
				if score >= best:
					continue
				score += 1.1 * maxf(0.0, 60.0 - p.distance_to(beacon))
				if kind == "wall" and (p.x < CENTER.x) != (goal.x < CENTER.x):
					score += 1000.0
				var gap := 80.0
				for other in 4:
					if other != f and sites[5 * other] != null:
						gap = minf(gap, p.distance_to(sites[5 * other]))
				if gap == 0.0:
					continue
				score += 1.6 * (80.0 - gap) + 4.0 * maxf(0.0, 45.0 - gap)
				if score < best:
					best = score
					choice = p
			sites[5 * f] = choice
			if mirror:
				sites[5 * (1 if f == 0 else 2)] = _opposite(choice)

	# Place the same role for every country before allocating the next one.
	# Keep a running nearest-site distance instead of rescanning all 21 sites.
	var nearest := PackedFloat32Array()
	var home := PackedFloat32Array()
	for p in points:
		var d := INF
		for f in 4:
			d = minf(d, p.distance_to(sites[5 * f]))
		home.append(d)
		d = minf(d, p.distance_to(beacon))
		if mirror:
			d = minf(d, minf(_opposite(p).distance_to(beacon), W - 1 - 2 * p.x))
		nearest.append(d)
	for slot in [3, 1, 2, 4]:
		for f in countries:
			var capital: Vector2 = sites[5 * f]
			var forward := capital.direction_to(beacon)
			var side := forward.orthogonal() * (1.0 if f % 2 == 0 else -1.0)
			var goal: Vector2 = (
				capital + [Vector2.ZERO, -forward * 31.0, side * 30.0, forward * 39.0, -side * 30.0][slot]
			)
			best = INF
			var choice := Vector2.ZERO
			for i in points.size():
				if nearest[i] == 0.0:
					continue
				var p := points[i]
				var score := p.distance_to(goal) + costs[i].y
				if score >= best:
					continue
				score += 1.5 * (p.distance_to(capital) - home[i])
				if nearest[i] < SPACING:
					score += 65.0 + 12.0 * (SPACING - nearest[i])
				if kind == "wall" and (p.x < CENTER.x) != (capital.x < CENTER.x):
					score += 1000.0
				if score < best:
					best = score
					choice = p
			sites[5 * f + slot] = choice
			if mirror:
				sites[5 * (1 if f == 0 else 2) + slot] = _opposite(choice)
			for i in points.size():
				nearest[i] = minf(nearest[i], points[i].distance_to(choice))
	if target > sites.size() and not _fill(tiles, sites, sums, target, size_scale, mirror, rng):
		return []
	for i in sites.size():
		sites[i] = (sites[i] + Vector2(0.5, 0.5)) * (size_scale * Rules.CELL)
	return sites


# Select a blue-noise distribution of additional sites. Thin islands need a
# denser sample than a continent. Only the current best distance is updated.
static func _fill(
	tiles: PackedByteArray,
	sites: Array,
	sums: PackedInt32Array,
	target: int,
	size_scale: int,
	mirror: bool,
	rng: RandomNumberGenerator
) -> bool:
	var step := clampi(floori(sqrt(sums[-1] / (target * 2.4))), 1, 5)
	var span := W / 2 if mirror else W
	var points := PackedVector2Array()
	var quality := PackedFloat32Array()
	var gap := PackedFloat32Array()
	var coast_radius := maxi(1, roundi(15. / size_scale))
	var area := float((2 * coast_radius + 1) ** 2)
	var min_dist := 48.0 / (size_scale * Rules.CELL)
	var threshold := min_dist * min_dist
	for y in range(0, H, step):
		for x in range(0, span, step):
			var dx := mini(step, span - x)
			var dy := mini(step, H - y)
			var at := rng.randi_range(0, dx * dy - 1)
			for sample in dx * dy:
				var slot := (at + sample) % (dx * dy)
				var px := x + slot % dx
				var py := y + slot / dx
				if tiles[px + py * W] == 0:
					continue
				var p := Vector2(px, py)
				var best := INF
				for q in sites:
					best = minf(best, p.distance_squared_to(q))
				if mirror:
					best = minf(best, p.distance_squared_to(_opposite(p)))
					best = minf(best, _opposite(p).distance_squared_to(sites[20]))
				if best < threshold:
					continue
				points.append(p)
				gap.append(best)
				quality.append(0.55 + 0.45 * _area(sums, px, py, coast_radius) / area)
				break
	while sites.size() < target:
		var winner := -1
		var best := -INF
		for i in points.size():
			var score := gap[i] * quality[i]
			if score > best:
				best = score
				winner = i
		if winner < 0:
			return false
		var p := points[winner]
		sites.append(p)
		if mirror:
			sites.append(_opposite(p))
		# Drop newly excluded candidates by swapping the tail into their slot.
		var n := points.size()
		for j in range(n - 1, -1, -1):
			var distance := points[j].distance_squared_to(p)
			if distance < threshold:
				n -= 1
				points[j] = points[n]
				gap[j] = gap[n]
				quality[j] = quality[n]
			else:
				gap[j] = minf(gap[j], distance)
		points.resize(n)
		gap.resize(n)
		quality.resize(n)
	return true


static func _area(sums: PackedInt32Array, x: int, y: int, r: int) -> int:
	var left := maxi(0, x - r)
	var right := mini(W, x + r + 1)
	var top := maxi(0, y - r) * STRIDE
	var bottom := mini(H, y + r + 1) * STRIDE
	return sums[bottom + right] - sums[bottom + left] - sums[top + right] + sums[top + left]


static func _opposite(p: Vector2) -> Vector2:
	return Vector2(W - 1 - p.x, p.y)
