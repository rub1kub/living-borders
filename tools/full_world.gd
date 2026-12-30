extends SceneTree
## godot --headless --path prototype --script ../tools/full_world.gd
## Synthetic simulation load. No human input, bot decisions, rendering or network.
const Game = preload("res://game.gd")
const World = preload("res://maps/world.gd")
const SEED := 12071
const TOWNS := 540
const SEATS := 16
const GROWTH := 270
const SAMPLES := 240
var peak_wave_us := 0
var peak_arrivals := 0
var peak_time := 0
var waves := 0


# Caravans can bring in goods or barter spare parcels. Count their net
# contribution separately from work carried out by local residents.
class CaravanAudit:
	extends "res://nomads.gd"
	var parcels := {}

	func _exchange(g, site: int, item: int) -> int:
		var v: Dictionary = g.s.villages[site]
		var before: int = v.saved + v.gifts[0] + v.gifts[1]
		var paid := super._exchange(g, site, item)
		parcels[site] = parcels.get(site, 0) + v.saved + v.gifts[0] + v.gifts[1] - before
		return paid


func _initialize():
	var world := World.new()
	var tiles := World.make_tiles("random", SEED, 55)
	if not world.configure("random", SEED, "", tiles, [], 9, SEATS):
		printerr("FAIL full world setup")
		quit(1)
		return
	var g := Game.new(SEED, world)
	g.nomads = CaravanAudit.new()
	g.nomads.setup(g)
	quit(0 if run(g) else 1)


func fail(reason: String) -> bool:
	printerr("FAIL full world ", reason)
	return false


func run(g) -> bool:
	var s = g.s
	if s.who.size() != TOWNS + 1 or g.countries() != SEATS:
		return fail("wrong initial size")
	var expected := []
	expected.resize(s.who.size())
	expected.fill(-1)
	var wave := []
	var counts := []
	for f in SEATS:
		var home: int = g.capital(f)
		expected[home] = f
		wave.append(home)
		counts.append(1)
		# Only the starting budget is artificial. Settlement and growth use game rules.
		s.f[f].g = 10000
		s.f[f].w = 10000

	# Multi-source BFS. Resolve equal-distance ties in favour of smaller countries.
	while wave:
		var candidates := {}
		for a in wave:
			for i in g.adj[a]:
				if i == Game.BEACON or expected[i] >= 0:
					continue
				if not candidates.has(i):
					candidates[i] = []
				candidates[i].append(expected[a])
		wave = candidates.keys()
		if wave.is_empty():
			break
		waves += 1
		var deadline: int = s.t
		for i in wave:
			var f: int = candidates[i][0]
			for other in candidates[i]:
				if counts[other] < counts[f]:
					f = other
			if not g.act(f, Game.SETTLE, i):
				return fail("order %d -> %d at t=%d" % [f, i, s.t])
			deadline = maxi(deadline, g.job_at(i).end)
			expected[i] = f
			counts[f] += 1
		for tick in deadline - s.t:
			var jobs: int = s.jobs.size()
			var start := Time.get_ticks_usec()
			g.tick([])
			var elapsed := Time.get_ticks_usec() - start
			if elapsed > peak_wave_us:
				peak_wave_us = elapsed
				peak_arrivals = jobs - s.jobs.size()
				peak_time = s.t
		if s.jobs or s.who != expected:
			return fail("ownership after wave %d" % waves)
	if expected.count(-1) != 1 or not verify(g, expected):
		return fail("incomplete settlement at t=%d" % s.t)
	var filled_at: int = s.t
	# The setup grant is only for simultaneous settlements. Return to normal
	# stores before measuring a living economy, including surplus research.
	for p in s.f:
		p.g = 9
		p.w = 9
		p.carry = [0, 0, 0]
		p.civic = 0
	# Every town gets time to grow, and later eras can still add residents.
	for tick in GROWTH:
		g.tick([])
	var mature: Array = s.villages.duplicate(true)
	g.nomads.parcels.clear()
	var balances := []
	for p in s.f:
		balances.append([p.g, p.w])
	var trips := PackedInt64Array()
	trips.resize(s.who.size())
	var times := PackedInt64Array()
	for tick in SAMPLES:
		# Births, new eras and role changes alter the roster. Reconstruct
		# each worker's next trip independently, outside the measured step.
		for i in s.who.size():
			if i == Game.BEACON:
				continue
			var v: Dictionary = s.villages[i]
			var day: int = s.t + 1 - v.born - v.paused
			for h in v.n:
				var role: int = Game.Hearth.role(v, h)
				if role in [0, 1, 5] and (day + Game.Hearth.offset(h)) % Game.Hearth.CYCLE[role] == 0:
					trips[i] += 1
		var start := Time.get_ticks_usec()
		g.tick([])
		times.append(Time.get_ticks_usec() - start)
	if s.t != filled_at + GROWTH + SAMPLES or not verify(g, expected):
		return fail("simulation stopped or ownership changed")
	var people := 0
	var delivered := 0
	var gains := [0, 0]
	for i in s.who.size():
		if i == Game.BEACON:
			continue
		var v = s.villages[i]
		var before = mature[i]
		if v.saved <= before.saved or v.idle or v.paused:
			return fail("no uninterrupted deliveries from %d" % i)
		var imported: int = g.nomads.parcels.get(i, 0)
		if before.n > v.n or trips[i] + 4 * imported != work_total(v) - work_total(before):
			return fail("individual work clocks disagree in %d" % i)
		delivered += v.saved - before.saved
		people += v.n
	for f in SEATS:
		var goods = [s.f[f].g, s.f[f].w]
		# Preview at low stocks to separate production from storage pressure.
		s.f[f].g = 0
		s.f[f].w = 0
		var inc = g.income(f)
		s.f[f].g = goods[0]
		s.f[f].w = goods[1]
		var towns: int = counts[f] - 1
		var gross_minimum: int = 4 + 2 * towns - towns / 2 - towns / 3
		if inc[0] + inc[1] < gross_minimum:
			return fail("missing town income for %d" % f)
		for k in 2:
			var gain: int = goods[k] - balances[f][k]
			if inc[k] <= 0 or gain <= 0:
				return fail("no resource %d income for %d" % [k, f])
			gains[k] += gain
	times.sort()
	print(
		(
			"SYNTHETIC full world seed=%d towns=%d/%d seats=%d people=%d"
			% [SEED, s.who.size() - 1, TOWNS, SEATS, people]
		)
	)
	print("waves=%d filled_at=%d towns_by_country=%s" % [waves, filled_at, counts])
	print(
		(
			"peak_expansion_tick_ms=%.3f at=%d simultaneous_settlements=%d"
			% [peak_wave_us / 1000.0, peak_time, peak_arrivals]
		)
	)
	print(
		(
			"growth_ticks=%d mature_ticks=%d deliveries=%d food_gain=%d wood_gain=%d"
			% [GROWTH, SAMPLES, delivered, gains[0], gains[1]]
		)
	)
	print(
		(
			"tick_ms p50=%.3f p95=%.3f p99=%.3f max=%.3f"
			% [
				times[ceili(SAMPLES * .50) - 1] / 1000.0,
				times[ceili(SAMPLES * .95) - 1] / 1000.0,
				times[ceili(SAMPLES * .99) - 1] / 1000.0,
				times[-1] / 1000.0
			]
		)
	)
	return true


func work_total(v: Dictionary) -> int:
	return v.work[0] + v.work[1] + 4 * (v.gifts[0] + v.gifts[1] + v.saved)


func verify(g, expected: Array) -> bool:
	var s = g.s
	if s.who != expected or s.who[Game.BEACON] != -1 or s.winner != -1 or s.jobs:
		return fail("invalid ownership, Beacon or pending orders")
	var grid = g.frontier.grid
	var seen := {}
	# Recount ownership independently, including road/disc overlaps.
	var areas := []
	for f in SEATS:
		areas.append([0, 0])
	var land: PackedByteArray = s.land
	var yields: PackedByteArray = g.frontier.yields
	for idx in land.size():
		if land[idx]:
			areas[land[idx] - 1][yields[idx]] += 1
	if areas != s.area:
		return fail("terrain income differs from owned cells")
	for f in SEATS:
		var linked = g.connected(f)
		if not g.alive(f) or linked.size() != expected.count(f):
			return fail("disconnected capital %d" % f)
		for i in linked:
			if seen.has(i):
				return fail("duplicate supply route entry %d" % i)
			seen[i] = true
			var cell: int = grid.index_of(g.map_data.sites[i])
			if expected[i] != f or s.land[cell] != f + 1 or grid.site(cell) != i:
				return fail("ownership of site %d and its land disagree" % i)
			var v = s.villages[i]
			if v.origin != i or v.n <= 0 or (i != g.capital(f) and v.born <= 0):
				return fail("invalid household %d" % i)
	return true
