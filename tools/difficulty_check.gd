extends SceneTree
## godot --headless --path prototype --script ../tools/difficulty_check.gd
## Add -- --extended for the default 7-bot map and extra paired matches.
## Add -- --campaign for a complete 16-bot archipelago match.
## All marches are observed after Game.tick. No simulated network or player profile.
const Game = preload("res://game.gd")
const World = Game.World
const Council = preload("res://bots.gd")
var failures := 0
var checks := 0


func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL difficulty: ", label)


func same_rules():
	var a := Game.new(79)
	var b := Game.new(79)
	check(not a.planner.gentle and not b.planner.gentle, "default planners stay normal")
	b.planner.gentle = true
	# Two connected ports in the bay let a player issue a legal early order.
	# An AI's reluctance to attack must never apply to the command validator.
	for g in [a, b]:
		g.s.beacon = false
		g.s.who[3] = 0
		g.s.who[8] = 1
		check(not g.act(1, Game.ATTACK, 3), "ordinary opening truce is intact")
		for tick in 50:
			g.tick([])
		check(g.act(1, Game.TREATY, 0, g.treaties.WAR), "same declaration rights at the end of the truce")
		check(g.act(1, Game.ATTACK, 3), "player may march once the common truce ends")
	for tick in 50:
		a.tick([])
		b.tick([])
	check(a.s == b.s and a.rng.state == b.rng.state,
		"identical siege, auto defence, income and cards with identical orders")


func simulate(world, value: int, gentle: bool, idle: bool, beacon := false) -> Dictionary:
	var g := Game.new(value, world)
	g.s.beacon = beacon
	g.planner.gentle = gentle
	# Seat zero can also be left to ordinary automatic recruitment and defence.
	var bots := range(1 if idle else 0, g.seats)
	var row := {"first": -1, "siege": -1, "player": -1, "orders": 0, "lost": -1, "won": false, "beacon": false}
	var next := {}
	var repelled := {}
	var rushed := 0
	var legal := true
	var s := g.s
	var limit := 900 if g.seats == 2 else 600
	while s.winner < 0 and s.t < limit:
		g.tick(bots)
		if not gentle and not beacon:
			# Count actual defeats, excluding orders recalled before combat.
			for f in bots:
				for battle in g.outcomes(f):
					if battle.get("attacker", -1) != f:
						continue
					var raid := Vector3i(f, battle.target, battle.defender)
					if battle.won:
						repelled.erase(raid)
					else:
						repelled[raid] = s.t
		if not g.alive(0) and row.lost < 0:
			row.lost = s.t
		if s.t == 150 and gentle:
			check(s.who.count(-1) < s.who.size() - g.seats and s.deal > 0 and s.f[1].choices == s.deal,
				"cities grow and cards are drafted before the first raid")
		var targets := {}
		for job in s.jobs:
			if job.kind != g.ATTACK:
				continue
			if job.b == g.BEACON:
				row.beacon = true
				continue
			var owner: int = s.who[job.b]
			if owner < 0:
				continue
			legal = legal and not targets.has(owner)
			targets[owner] = true
			if job.start != s.t:
				continue
			var raid := Vector3i(job.f, job.b, owner)
			if job.b != g.capital(owner) and s.t - repelled.get(raid, -12) < 12:
				var threat = g.job_at(g.capital(job.f))
				if threat.get("kind", -1) != g.ATTACK or threat.a != job.b:
					rushed += 1
			legal = legal and s.t >= next.get(job.f, 0)
			next[job.f] = job.end + 12
			if row.first < 0:
				row.first = s.t
			if row.siege < 0 and job.b == g.capital(owner):
				row.siege = s.t
			if row.player < 0 and owner == 0:
				row.player = s.t
			if s.t <= 300:
				row.orders += 1
	if not gentle and not beacon:
		check(rushed == 0, "a second raid within 12 seconds requires a direct threat to home")
	if gentle:
		check(legal, "no dogpiling or immediate repeat march")
		if idle:
			check(row.player < 0 or row.player >= Council.GENTLE_SIEGE, "no attack on a lone capital before eight minutes")
		check(row.first < 0 or row.first >= Council.GENTLE_OPENING, "no premature raids")
		check(row.siege < 0 or row.siege >= Council.GENTLE_SIEGE, "no premature siege")
	row.won = s.winner >= 0
	return row


func paired(world, values: Array, idle: bool):
	var quick := 0
	var slow := 0
	var sieges := 0
	for value in values:
		var base := simulate(world, value, false, idle)
		var easy := simulate(world, value, true, idle)
		print("PAIR scale=", world.scale, " seats=", world.capitals.size(), " seed=", value, " idle=", idle,
			" normal=", base, " easy=", easy)
		sieges += int(easy.siege >= 0)
		quick += base.orders
		slow += easy.orders
	check(sieges > 0, "easy mode still reaches a siege")
	check(slow < quick, "fewer offensives during the first five minutes")


func campaign():
	# A single attacking column used to stall between the last two islands.
	var world := World.new()
	var tiles := World.make_tiles("islands", 1229, 55)
	if not world.configure("islands", 1229, "", tiles, [], 9, 16):
		check(false, "archipelago map")
		return
	var g := Game.new(1229, world)
	g.planner.gentle = true
	g.s.beacon = false
	var bots := range(g.seats)
	while g.s.winner < 0 and g.s.t < 3600:
		g.tick(bots)
	print("Archipelago 540/16: winner=", g.s.winner, " t=", g.s.t)
	check(g.s.winner >= 0 and g.countries() == 1, "gentle bots can sustain a long crossing")


func _initialize():
	if OS.get_cmdline_user_args().has("--campaign"):
		campaign()
	same_rules()
	var extended := OS.get_cmdline_user_args().has("--extended")
	var bay := World.new(4)
	var values := [1, 31, 47, 69, 81, 105, 244, 603, 911, 1230, 5261, 7201] if extended else [1, 31, 47]
	paired(World.new(2), values.slice(0, 4), false)
	paired(World.new(2), values.slice(0, 4), true)
	paired(bay, values, false)
	paired(bay, values, true)
	var race := simulate(bay, 49, true, false, true)
	check(race.beacon and race.won, "easy bots still contest the Beacon and can win")
	if extended:
		var tiles := World.make_tiles("random", 12071, 55)
		for scale in [3, 9]:
			var world := World.new()
			if not world.configure("random", 12071, "", tiles, [], scale, 8):
				check(false, "procedural map")
				break
			paired(world, [42, 79, 105, 941], true)
	print("Difficulty QA: %d checks, %d failures" % [checks, failures])
	quit(int(failures != 0))
