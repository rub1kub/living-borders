extends SceneTree
## godot --headless --path prototype --script ../tools/frontier_balance.gd -- --extended
## --trace random 6 4 replays one case and prints each change of Beacon control.
## The 1,500 s observation limit belongs to this benchmark only. No profile I/O.
const Game = preload("res://game.gd")
const World = preload("res://maps/world.gd")
const LIMIT := 1500
const MAPS := {"random": 1229, "classic": 623, "islands": 3041}
const SEATS := [2, 4, 8, 16]


func _initialize():
	var args := OS.get_cmdline_user_args()
	var extended := args.has("--extended")
	var trace := args.has("--trace")
	if (
		trace
		and (
			args.size() != 4 or args[1] not in MAPS or int(args[2]) not in [6, 9] or int(args[3]) not in SEATS
		)
	):
		printerr("Expected --trace <random|classic|islands> <6|9> <2|4|8|16>")
		quit(1)
		return
	var results := []
	var start := Time.get_ticks_msec()
	for kind in MAPS:
		if trace and kind != args[1]:
			continue
		var seed_value: int = MAPS[kind]
		var tiles := World.make_tiles(kind, seed_value, 56)
		for scale in [6, 9]:
			for seats in SEATS:
				if trace:
					if scale != int(args[2]) or seats != int(args[3]):
						continue
				elif not extended and not quick_case(kind, scale, seats):
					continue
				var world := World.new()
				if not world.configure(kind, seed_value, "", tiles, [], scale, seats):
					printerr("FAIL setup ", [kind, seed_value, scale, seats])
					quit(1)
					return
				var row := simulate(world, seed_value, trace)
				if row.is_empty():
					quit(1)
					return
				print("MATCH ", JSON.stringify(row))
				results.append(row)
	for scale in [6, 9]:
		for seats in SEATS:
			var group := results.filter(func(r): return r.scale == scale and r.seats == seats)
			if group:
				summary(group)
	var unfinished := results.filter(func(r): return r.winner < 0)
	print(
		(
			"TOTAL played=%d unfinished=%d elapsed_ms=%d"
			% [results.size(), unfinished.size(), Time.get_ticks_msec() - start]
		)
	)
	quit(0 if unfinished.is_empty() else 2)


func quick_case(kind: String, scale: int, seats: int) -> bool:
	return (
		(kind == "random" and scale == 6 and seats in [2, 8])
		or (kind == "islands" and scale == 9 and seats in [4, 16])
	)


func simulate(world, seed_value: int, trace: bool) -> Dictionary:
	var g = Game.new(seed_value, world)
	var s = g.s
	var bots := range(g.seats)
	var towns: int = s.who.size() - 1
	var opened := -1
	var peak: int = g.seats
	var early := 0
	var first_capture := -1
	var first_holder := -1
	var holders := {}
	var previous := -1
	var lost_supply := 0
	var switches := 0
	var resets := 0
	var totals: Array = s.totals.duplicate()
	var start := Time.get_ticks_msec()
	while s.winner < 0 and s.t < LIMIT:
		g.tick(bots)
		var owner: int = s.who[Game.BEACON]
		if owner != previous:
			if previous >= 0:
				if owner < 0:
					lost_supply += 1
				else:
					switches += 1
			if trace:
				print("BEACON t=%d %d -> %d held=%d totals=%s" % [s.t, previous, owner, s.held, s.totals])
			previous = owner
		if s.t >= g.cumulative_at:
			for f in bots:
				if s.totals[f] < totals[f]:
					resets += 1
				totals[f] = s.totals[f]
			if trace and (s.t == g.cumulative_at or s.t % 150 == 0):
				var roads := []
				for f in bots:
					if Game.BEACON in g.reach(f):
						roads.append(f)
				print("SUPPLY t=%d reach=%s totals=%s" % [s.t, roads, totals])
		# Count all claimed towns, including capitals but excluding the Beacon.
		var occupied: int = towns - s.who.count(-1) + int(owner < 0)
		peak = maxi(peak, occupied)
		if s.t == g.open_at:
			opened = occupied
		if s.t <= 180:
			early = g.seats - g.countries()
		if owner >= 0:
			holders[owner] = true
			if first_capture < 0:
				first_capture = s.t
				first_holder = owner
	return {
		"kind": world.kind,
		"seed": seed_value,
		"scale": world.scale,
		"seats": g.seats,
		"towns": towns,
		"open_s": g.open_at,
		"open_count": opened,
		"open_pct": snappedf(100.0 * opened / towns, .1) if opened >= 0 else null,
		"peak_count": peak,
		"peak_pct": snappedf(100.0 * peak / towns, .1),
		"out_180": early,
		"first_s": first_capture,
		"first_holder": first_holder,
		"cumulative_s": g.cumulative_at,
		"totals": s.totals,
		"resets": resets,
		"cut_off": lost_supply,
		"takeovers": switches,
		"holders": holders.size(),
		"winner": s.winner,
		"reason": s.reason if s.winner >= 0 else "timeout",
		"alive": g.countries(),
		"seconds": s.t,
		"elapsed_ms": Time.get_ticks_msec() - start,
	}


func summary(group: Array):
	var opened := 0
	var at_open := 0
	var peak := 0
	var out := 0
	var duration := 0
	var completed := 0
	var first_wins := 0
	var causes := {}
	for row in group:
		if row.open_count >= 0:
			at_open += row.open_count
			opened += 1
		peak += row.peak_count
		out += row.out_180
		causes[row.reason] = causes.get(row.reason, 0) + 1
		if row.winner >= 0:
			duration += row.seconds
			completed += 1
			first_wins += int(row.first_holder == row.winner)
	var sample = group[0]
	var n := group.size()
	print(
		"GROUP ",
		JSON.stringify(
			{
				"scale": sample.scale,
				"seats": sample.seats,
				"games": n,
				"avg_open_pct": snappedf(100. * at_open / (opened * sample.towns), .1) if opened else null,
				"avg_peak_pct": snappedf(100. * peak / (n * sample.towns), .1),
				"out_180": out,
				"avg_seconds": snappedf(float(duration) / completed, .1) if completed else null,
				"first_holder_wins": first_wins,
				"outcomes": causes
			}
		)
	)
