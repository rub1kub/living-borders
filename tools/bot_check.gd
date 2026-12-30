extends SceneTree
## godot --headless --path prototype --script ../tools/bot_check.gd
## Append -- --conquest to include full last-capital matches.
## Append -- --works for 20/540-site matches with both victory rules.
## See also frontier_balance.gd -- --extended for 24 full 240/540-site games.
const Game = preload("res://game.gd")
const World = preload("res://maps/world.gd")
const AI = preload("res://bots.gd")
const T = preload("res://treaties.gd")
const Works = Game.Works
var checks := 0
var failures := 0


class TrackedCouncil:
	extends AI
	var work_us := 0

	func _commission(g, f: int, style: int) -> bool:
		var start := Time.get_ticks_usec()
		var placed := super._commission(g, f, style)
		work_us += Time.get_ticks_usec() - start
		return placed


class TrackedGame:
	extends Game
	var orders := PackedInt32Array()

	func _init(value: int, world = null):
		super(value, world)
		orders.resize(Works.NAMES.size())

	var last_order := {}
	var projects := {}
	var invalid := 0

	func work(f: int, kind: int, point: Vector2) -> bool:
		var p = s.f[f]
		var wood: int = p.w
		var food: int = p.g
		var gold: int = p.gold
		var squads: int = p.u
		var q = Works.quote(self, f, kind, point)
		if q.err or not super.work(f, kind, point):
			invalid += 1
			return false
		var b = s.works.back()
		projects[f] = projects.get(f, 0) + 1
		for i in positions.size():
			if i != BEACON and point.distance_to(positions[i]) < 36.:
				invalid += 1
		if (wood - p.w != q.w or food != p.g or squads != p.u or p.w < 10 or p.g < 8
				or b.home != q.a or b.end != s.t + q.time or b.launch != q.launch
				or gold - p.gold != q.gold or (q.gold and p.gold < AI.GOLD_RESERVE)
				or s.t < last_order.get(f, -100) + AI.WORK_DELAY[planner.styles[f]] or s.t < 60):
			invalid += 1
		last_order[f] = s.t
		orders[kind] += 1
		return true


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL bots: ", label)
	return ok


func openings():
	var delays := {}
	var farms := 0
	for value in range(1, 9):
		var g = Game.new(value)
		g.s.beacon = true
		var first := {}
		var choices := {}
		for tick in Game.FIRST + 21:
			g.tick([0, 1, 2, 3])
			for j in g.s.jobs:
				if not first.has(j.f):
					first[j.f] = j
			if g.s.t < Game.FIRST:
				continue
			for f in 4:
				if not choices.has(f) and not g.s.f[f].hand:
					choices[f] = g.s.t - Game.FIRST
					delays[choices[f]] = true
		if not check(first.size() == 4 and choices.size() == 4, "all four seats started and picked"):
			continue
		for f in 4:
			check(choices[f] >= 2 and choices[f] < Game.INTERVAL, "deliberate before drafting")
			var j = first[f]
			match g.planner.styles[f]:
				AI.PIONEER:
					check(j.kind == Game.SETTLE, "pioneer expands")
					farms += int(g.is_crop(j.b))
				AI.STEWARD:
					check(j.kind == Game.BUILD and j.opt in [1, 2], "steward invests early")
				AI.WARDEN:
					check(j.kind == Game.BUILD and j.opt == 3, "warden protects the capital")
				AI.PILOT:
					check(j.b in g.adj[Game.BEACON], "pilot opens a landing")
	check(farms >= 4 and delays.size() >= 3, "different openings and decision times")
	print("First draft delays ", delays.keys(), ", pioneers opening on fields ", farms, "/8")


func last_route():
	# Rotate through all four seats, including both ports with two foreign roads.
	var response := {}
	for f in 4:
		var g = Game.new(42 + f)
		g.s.beacon = true
		var rival := f ^ 1
		var port: int = g.capital(f) + 3
		g.s.t = Game.OPEN + 40
		g.s.who[port] = f
		g.s.who[g.capital(rival) + 3] = rival
		g.s.who[Game.BEACON] = f
		g.s.held = 40
		g.s.f[f].u = 2
		check(g.act(rival, Game.TREATY, f, g.treaties.WAR), "declare war on the landing owner")
		check(g.act(rival, Game.ATTACK, port), "raid the only landing")
		var defend := -1
		for tick in 20:
			g.tick([f])
			if defend < 0 and g.job_at(port).get("militia", false):
				defend = tick + 1
				response[defend] = true
		check(defend >= 2 and defend < 15, "timely militia at port %d" % port)
		check(g.s.who[port] == f and g.s.winner == f, "supply survives through victory")
	check(response.size() > 1, "defenders do not all react on the same second")
	print("Last-landing militia delays ", response.keys())


func repelled(supplied: bool = false, ready: bool = false):
	var g = Game.new(79)
	g.s.t = 175
	g.s.who[3] = 0
	g.s.who[8] = 0
	g.s.who[7] = 1
	if supplied:
		for town in [1, 2, 4]:
			g.s.who[town] = 0
		g.s.f[0].g = 25
	# One recruitment at t=180. Without a reserve the first expedition is
	# vulnerable to militia. A fully supplied seat should spot that risk.
	g.s.f[0].u = g.cap(0) if ready else 5
	g.timers[0] = 180
	for tick in 5:
		g.tick([0])
	var siege = g.job_at(5)
	if not check(siege.get("kind", -1) == Game.ATTACK, "opportunity to take an exposed capital"):
		return
	if ready:
		check(siege.power > g.defence(5) + 2 and g.s.f[0].u >= 2 and not g.act(1, Game.MILITIA, 5),
			"fund the first decisive expedition against a capital without sacrificing home defence")
		return
	check(g.act(1, Game.MILITIA, 5), "repel the assault")
	g.timers[0] = siege.end
	while g.s.t < siege.end:
		if g.s.t == siege.end - 1:
			g.s.f[0].u = g.cap(0) if supplied else 2
		g.tick([0])
	if supplied:
		var retry = g.job_at(5)
		check(retry.get("opt", 0) == 2 and retry.power > g.defence(5) + 2 and g.s.f[0].u >= 2,
			"pay for a stronger second attack while preserving militia")
		return
	check(g.s.who[5] == 1 and not g.rate(0, 5, Game.ATTACK).err, "same attack remains legal")
	check(not g.job_at(5) and (g.s.jobs or g.s.claims), "change plans after a repulse")


func retaliation():
	var g = Game.new(62)
	g.s.t = 50
	g.s.who[2] = 0
	g.s.who[3] = 0
	g.s.who[7] = 1
	g.s.f[0].u = 0
	check(g.act(1, Game.TREATY, 0, g.treaties.WAR), "declare war on the field owner")
	if not check(g.act(1, Game.ATTACK, 2), "neighbor attacks the fields"):
		return
	var reply: int = g.job_at(2).end + 2
	g.timers[0] = reply
	while g.s.t < reply - 1:
		g.tick([0])
	check(g.s.who[2] == 1 and not g.job_at(2), "fields lost before reinforcements arrive")
	g.s.f[0].u = g.cap(0)
	g.tick([0])
	var counter = g.job_at(2)
	check(counter.get("kind", -1) == Game.ATTACK and counter.f == 0, "return to the lost fields")


func capital_support():
	# A march from town 3 threatens the capital 8 to 5. Each of its
	# three neighbours can lend one guard, but 2 is itself on the front.
	for case in ["full", "easy", "exposed", "short", "rest", "militia"]:
		var g := Game.new(79)
		g.s.beacon = false
		g.s.t = 34
		g.s.next = 120
		g.timers.fill(10000)
		for p in g.s.f:
			p.g = 40
			p.w = 40
		for order in [[0, 1], [0, 2], [0, 4], [1, 7], [1, 8]]:
			if case == "short" and order[1] == 4:
				continue
			if not check(g.act(order[0], Game.SETTLE, order[1]), "prepare relief roads"):
				return
		for tick in 12:
			g.tick([])
		if not check(g.act(1, Game.SETTLE, 3), "approach the capital"):
			return
		for tick in 15:
			g.tick([])
		for i in [1, 2, 4]:
			if g.s.who[i] == 0 and not (case == "exposed" and i == 2):
				g.s.build[i] = 3
		g.s.f[1].u = g.cap(1)
		g.s.f[0].u = 6
		g.act(0, Game.GUARD, 0, 0)
		g.planner._setup(g)
		g.planner.gentle = case == "easy"
		g.planner.styles[0] = AI.WARDEN
		var m = g.planner._memory[0]
		m.ready = 1
		m.next_work = 10000
		if case == "rest":
			m.relief_ready = g.s.t + 40
		if not check(g.act(1, Game.TREATY, 0, g.treaties.WAR)
				and g.act(1, Game.ATTACK, 0, 0 if case == "militia" else 2), "capital attack " + case):
			return
		var job: Dictionary = g.job_at(0)
		g.tick([0])
		check(not job.has("relief") and not job.get("militia", false), "no instant response")
		for tick in 5:
			g.tick([0])
		check(job.get("militia", false) == (case == "militia") and job.has("relief") == (case == "full"),
			"local defence first, transfer only from safe districts: " + case)
		if case == "full":
			check(g.s.f[0].u == 6 and m.relief_ready == job.end + Game.RECOVERY_TIME,
				"the capital borrows guards with a recovery interval")
			while g.s.t < job.end:
				g.tick([])
			var report: Dictionary = g.s.f[0].reports[0]
			check(g.alive(0) and report.relief == 3 and report.defence == report.power and g.defence(2) == 4,
				"the capital holds a tie and the donor gets its guard back")


func exposed_flank():
	# Two equivalent approaches to the same capital. Swap the fort to
	# distinguish an actual reaction to the guard from a fixed site bias.
	for pair in [[7, 8], [8, 7]]:
		var g := Game.new(79)
		g.s.beacon = false
		g.s.t = 200
		g.s.who[2] = 0
		g.s.who[3] = 0
		g.s.who[7] = 1
		g.s.who[8] = 1
		for other in [2, 3]:
			g.s.truce[g.edge(0, other)] = 500
		var p = g.s.f[0]
		p.u = 10
		p.g = 24
		p.w = 26
		var open: int = pair[0]
		var fort: int = pair[1]
		g.s.build[fort] = 3
		g.planner._setup(g)
		var m = g.planner._memory[0]
		g.planner._plan(g, 0, AI.PIONEER, m)
		var job = g.job_at(open)
		if not check(job.get("kind", -1) == Game.ATTACK and g.at_war(0, 1),
				"prefer the weaker flank regardless of site index"):
			return
		check(g.act(1, Game.MILITIA, open), "repel a border raid")
		g.s.t = job.end
		g.finish(job)
		g.planner._recall(g, 0, m)
		check(g.s.who[open] == 1 and not g.rate(0, open, Game.ATTACK, 2).err,
			"the repelled column can afford a stronger attack")
		g.planner._plan(g, 0, AI.PIONEER, m)
		check(not g.job_at(open) and g.job_at(fort).get("kind", -1) == Game.ATTACK and p.u >= 2,
			"regroup at the repelled town and use the other road with a reserve")


func roads():
	var g = Game.new(63)
	g.s.who[3] = 0
	var original = g.planner._distances(g, Game.BEACON)
	# Find a legal founding site where the new local road reaches the Beacon.
	for x in range(290, 390, 5):
		for y in range(110, 260, 5):
			var point := Vector2(x, y)
			if point.distance_to(g.positions[Game.BEACON]) >= g.Plots.radius(g) * 0.78:
				continue
			var q = g.plot(0, point)
			if q.err or original[q.b] <= 1:
				continue
			if not check(g.found(0, point), "found on the new road"):
				return
			check(g.planner._distances(g, Game.BEACON)[q.b] == 1, "new landing shortens the route")
			g.cancel(g.job_at(q.b))
			check(g.planner._distances(g, Game.BEACON) == original, "remove a cancelled road")
			return
	check(false, "no suitable coastal plot in the bay")


func common_threat():
	var g = Game.new(41)
	g.s.beacon = true
	g.s.t = 121
	g.s.who[3] = 0
	g.s.who[15] = -1
	g.timers[1] = 300
	g.timers[2] = 300
	var pair = g.edge(1, 2)
	g.s.relations[pair] = -30
	var offered := -1
	while g.s.t < 175 and not g.peace(1, 2):
		g.tick([1, 2])
		if offered < 0 and g.s.offers.has(pair):
			offered = g.s.t
	check(offered > 121 and g.s.t >= offered + 2, "take time to consider a truce")
	check(g.peace(1, 2) and not g.peace(1, 0), "rivals cooperate against the sole port owner")
	while g.s.t < g.open_at:
		g.tick([1, 2])
	check(not g.peace(1, 2), "no special bot truce after opening")


func aid():
	var g = Game.new(171)
	g.s.beacon = true
	g.s.t = 240
	g.s.who[3] = 0
	g.s.who[8] = 1
	g.s.who[Game.BEACON] = 0
	g.s.who[15] = -1
	g.s.f[2].g = 15
	g.s.f[2].w = 15
	check(g.act(0, Game.TREATY, 1, g.treaties.WAR), "holder declares war on the other port")
	check(g.act(0, Game.ATTACK, 8), "holder raids another port")
	for tick in 3:
		g.tick([])
	g.treaties._initiative(g, [2])
	var offer = g.s.offers.get(g.edge(1, 2), [])
	if not check(offer and offer[3] == T.GIFT, "aid the country resisting the holder"):
		return
	var food = g.s.f[1].g
	check(g.act(1, Game.TREATY, 2, T.ACCEPT) and g.s.f[1].g == food + 3, "normal gift terms")
	g.s.f[2].w = 40
	for tick in 59:
		g.tick([])
		g.treaties._initiative(g, [2])
		if g.s.offers:
			break
	check(g.s.offers.is_empty(), "no burst of follow-up offers")


func privacy():
	var a = Game.new(281)
	var b = Game.new(281)
	# A host also has the opponents' private data. Change only what would be
	# redacted for this seat and check that the same public board gets the same orders.
	for g in [a, b]:
		g.s.next = 300
		g.s.who[8] = 1
	b.s.f[1].u = 0
	b.s.f[1].g = 500
	b.s.f[1].w = 200
	b.s.f[1].hand = [0, 3, 6]
	b.s.f[1].cards[6] = 15
	for tick in 140:
		a.tick([0])
		b.tick([0])
		if not check(a.s.jobs == b.s.jobs and a.s.offers == b.s.offers and a.s.works == b.s.works,
				"private inputs at %d" % tick):
			break
	check(a.s.who == b.s.who and a.s.f[0] == b.s.f[0], "same orders and costs")


func coastal_projects():
	# Two human seats issue normal settlement orders. Two bots inherit
	# matching ports, with ordinary campaigns held until after the exercise.
	var g = TrackedGame.new(123)
	g.s.beacon = true
	g.s.next = 300
	g.planner._setup(g)
	g.planner.styles[0] = AI.PILOT
	g.planner.styles[2] = AI.WARDEN
	for f in 4:
		g.s.f[f].w = 60
		g.s.f[f].g = 60
		g.timers[f] = 300
		check(g.act(f, Game.SETTLE, g.capital(f) + 3), "settle on the coast")
	while g.s.t < 12:
		g.tick([0, 2])
	var port: Vector2 = g.positions[3]
	var coast := PackedVector2Array()
	for offset in [Vector2(-42, -55), Vector2(60, -55), Vector2(60, 55), Vector2(-42, 55), Vector2(-42, -55)]:
		coast.append(port + offset)
	check(g.claim(0, coast), "secure enough coast for a shipyard clear of the port")
	while g.s.t < 59:
		g.tick([0, 2])
	var before = g.rate(0, 8, Game.ATTACK)
	var defence: int = g.defence(13) - g.perk(2, "defense")
	check(g.s.works.is_empty(), "no rush before the first minute")
	while g.s.t < 74:
		g.tick([0, 2])
	if not check(g.invalid == 0 and g.s.works.size() == 2 and g.projects == {0: 1, 2: 1},
			"only bots buy world buildings using player rules"):
		return
	var after = g.rate(0, 8, Game.ATTACK)
	check(Works.active(g, 3, Works.SHIPYARD) and not before.err and not after.err
		and before.w - after.w == 2 and before.time - after.time == 3, "pilot saves a crossing")
	check(Works.assigned(g, 2, 13, Works.FORT) and g.defence(13) - g.perk(2, "defense") == defence, "fort still under construction")
	check(g.act(1, Game.TREATY, 2, g.treaties.WAR), "declare war before raiding the fort")
	if not check(g.act(1, Game.ATTACK, 13), "player raids before the fort opens"):
		return
	var raid = g.job_at(13)
	while g.s.t < raid.end:
		g.tick([0, 2])
	check(not raid.get("militia", false) and g.s.who[13] == 2 and g.defence(13) - g.perk(2, "defense") == defence + 2,
		"a fort ready before arrival saves the militia")
	check(g.s.works.size() == 2, "no burst of secondary purchases")


func budget():
	var g = TrackedGame.new(445)
	g.s.beacon = false
	g.planner._setup(g)
	g.s.next = 300
	g.planner.styles[0] = AI.STEWARD
	check(g.act(0, Game.SETTLE, 3), "second town for the steward")
	for tick in 60:
		g.tick([])
	var p = g.s.f[0]
	p.w = 14
	p.g = 20
	check(not g.planner._commission(g, 0, AI.STEWARD) and p.w == 14, "preserve wood for settlers")
	p.w = 30
	p.g = 7
	check(not g.planner._commission(g, 0, AI.STEWARD) and p.w == 30, "food shortage postpones investment")
	p.g = 20
	p.cards[0] = 1
	p.cards[1] = 1
	p.cards[2] = 1
	check(not g.planner._commission(g, 0, AI.PILOT), "winter roads already cover the ferry")
	check(g.planner._commission(g, 0, AI.STEWARD) and g.invalid == 0
		and g.orders[Works.STORE] + g.orders[Works.MILL] == 1, "steward invests the surplus")


func specialities():
	var g = TrackedGame.new(317)
	g.planner._setup(g)
	var p = g.s.f[0]
	for style in 4:
		p.skills = [0, 0, 0]
		var branch: int = [1, 0, 2, 0][style]
		var price := Game.Chronicle.cost(p, branch)
		p.gold = price + AI.GOLD_RESERVE - 1
		g.planner._invest(g, 0, style, g.planner._memory[0])
		check(p.skills == [0, 0, 0], "do not drain the treasury for training")
		p.gold += 1
		g.planner._invest(g, 0, style, g.planner._memory[0])
		check(p.skills[branch] == 1 and p.gold == AI.GOLD_RESERVE, "style chooses training and pays once")
	g.s.t = 121
	var centre: int = g.capital(0)
	var grid = g.frontier.grid
	for idx in grid.disc(g.positions[centre], 92.):
		g.frontier.place(g.s, idx, 0)
	for kind in range(Works.MINE, Works.GRANARY + 1):
		g.s.works.clear()
		p.w = Works.COST[kind] + AI.WOOD_RESERVE
		p.gold = Works.GOLD[kind] + AI.GOLD_RESERVE - 1
		p.g = 15
		check(not g.planner._place_work(g, 0, centre, kind) and g.s.works.is_empty(),
			"gold reserved on " + Works.NAMES[kind])
		p.gold += 1
		check(g.planner._place_work(g, 0, centre, kind) and p.gold == AI.GOLD_RESERVE
			and p.w == AI.WOOD_RESERVE, "legal plot and price for " + Works.NAMES[kind])
		g.s.t += 100
	check(g.invalid == 0, "new buildings use normal host prices and spacing")


func commerce_cards():
	var picked := [0, 0, 0]
	for source in 3:
		for value in range(1, 13):
			var g = Game.new(value)
			g.planner._setup(g)
			if source == 1:
				var plot = Works.suggest(g, 0, g.capital(0), Works.MARKET)
				if not check(plot.is_finite() and g.work(0, Works.MARKET, plot), "market for draft"):
					return
				g.s.t = g.s.works[0].end
			elif source == 2:
				g.s.fleet.append({"f": 0, "trade": true, "hp": 4})
			var p = g.s.f[0]
			p.hand = [0, 3, 12]
			g.planner._draft(g, 0, AI.PIONEER)
			picked[source] += p.cards[12]
	check(picked[0] > 0 and picked[0] < picked[1] and picked[1] == picked[2], "trade follows active commerce")


func campaign_cards():
	var world := World.new()
	var tiles := World.make_tiles("islands", 623, 55)
	if not check(world.configure("islands", 623, "", tiles, [], 6, 2), "island campaign"):
		return
	var g := Game.new(623, world)
	g.planner._setup(g)
	g.s.beacon = false
	g.s.t = 900
	var p: Dictionary = g.s.f[0]
	for i in g.s.who.size():
		if i != Game.BEACON and g.s.who[i] < 0:
			g.s.who[i] = 0
	p.hand = [0, 3, 6]
	g.planner._draft(g, 0, AI.WARDEN)
	check(not p.hand and p.choices == 1 and p.pin == -1, "no free logistics card on a long campaign")
	# A stronger travel bonus earned earlier is still available to pin.
	var fast := 96
	for id in [fast, 11]:
		p.hand = [id, 1, 7]
		check(g.act(0, Game.PICK, id, p.draft), "choose existing travel card")
	p.hand = [0, 3, 6]
	g.planner._draft(g, 0, AI.WARDEN)
	check(p.pin == fast and p.choices == 4 and not p.hand,
		"prepare the next crossing by pinning the strongest owned travel card")
	var before: int = p.cards[fast]
	g.draw(0)
	check(fast in p.hand, "normal draw honours the pin")
	g.planner._draft(g, 0, AI.WARDEN)
	check(p.cards[fast] == before + 1 and p.choices == 5 and not p.hand,
		"the next copy still costs a full draft")


func final_crossing():
	# Keep the last island and its coastal approaches in the defender's hands.
	var world := World.new()
	var tiles := World.make_tiles("islands", 623, 55)
	if not check(world.configure("islands", 623, "", tiles, [], 6, 2), "final crossing"):
		return
	var g := Game.new(623, world)
	g.planner._setup(g)
	g.s.beacon = false
	g.s.t = 510
	var home := g.capital(1)
	for i in g.s.who.size():
		if i != Game.BEACON:
			g.s.who[i] = int(i == home or i in g.adj[home])
	var p = g.s.f[0]
	p.g = 32
	p.w = 32
	p.u = 12
	g.planner._plan(g, 0, AI.PILOT, g.planner._memory[0])
	if not check(g.at_war(0, 1) and g.s.jobs.size() == 1, "declare before the landing"):
		return
	var j = g.s.jobs[0]
	check(j.kind == Game.ATTACK and j.b != home and g.cross(j.a, j.b)
		and j.power > g.defence(j.b) + 2 and not g.act(1, Game.MILITIA, j.b),
		"secure the landing against militia without a speed card")
	check(p.u == 12 - j.units and p.u >= 2 and p.g < 32 and p.w < 32, "pay for crossing and keep a reserve")


func vacant_beacon():
	var g := Game.new(920)
	g.s.beacon = true
	g.planner._setup(g)
	var m = g.planner._memory[0]
	m.holder = -1
	m.respond_at = g.cumulative_at - 10
	g.s.t = m.respond_at + g.HOLD - 1
	check(not g.planner._open_route(g, m), "a brief supply interruption does not change the strategy")
	g.s.t += 1
	check(g.planner._open_route(g, m), "a long vacancy warrants another approach")
	m.holder = 1
	check(not g.planner._open_route(g, m), "a new holder redirects the campaign immediately")
	m.holder = -1
	g.s.beacon = false
	check(not g.planner._open_route(g, m), "an inactive Beacon never attracts a campaign")


func fleet_orders():
	var g = Game.new(772)
	g.planner._setup(g)
	g.s.t = 60
	var p = g.s.f[0]
	var trader := {"f": 1, "trade": true, "hp": 4, "hull": 4}
	var ship := {"f": 0, "trade": false, "hp": 8, "hull": 8}
	g.s.fleet = [ship, trader]
	g.planner._admiralty(g, 0, AI.PILOT)
	check(p.naval == AI.Fleet.PATROL, "the pilot leaves a neutral merchant alone")
	check(g.act(0, Game.TREATY, 1, T.WAR), "declare before a naval raid")
	g.planner._admiralty(g, 0, AI.PILOT)
	check(p.naval == AI.Fleet.RAID, "a pilot sees an exposed merchant")
	if not check(g.act(0, Game.TREATY, 1, T.PEACE) and g.act(1, Game.TREATY, 0, T.ACCEPT), "agree to a truce"):
		return
	g.planner._admiralty(g, 0, AI.PILOT)
	check(p.naval == AI.Fleet.PATROL, "a truce ends the raid")
	g.s.t = g.s.truce[g.edge(0, 1)]
	check(g.act(1, Game.TREATY, 0, T.WAR), "war resumes after the truce expires")
	g.s.fleet.append({"f": 0, "trade": true, "hp": 3, "hull": 4})
	g.planner._admiralty(g, 0, AI.PILOT)
	check(p.naval == AI.Fleet.ESCORT, "an endangered convoy takes priority")


func keep_deadline():
	var g = Game.new(614)
	g.planner._setup(g)
	var home: int = g.capital(0)
	var p = g.s.f[0]
	var m = g.planner._memory[0]
	p.w = 42
	p.g = 16
	var spot := Works.suggest(g, 0, home, Works.FORT)
	if not check(spot.is_finite() and g.work(0, Works.FORT, spot), "fort for tier III"):
		return
	g.s.t = g.s.works[0].end
	check(Works.upgrade(g, 0, 0), "tier II funded")
	g.s.t = g.s.works[0].upgrade_end
	var job := {"b": home, "end": g.s.t + Works.KEEP_TIME - 1}
	var battle := {"wins": true, "gap": 1}
	check(not g.planner._upgrade_in_time(g, 0, m, job, battle), "a late upgrade cannot hold this town")
	job.end += 1
	p.gold = Works.KEEP_GOLD + AI.GOLD_RESERVE - 1
	check(not g.planner._upgrade_in_time(g, 0, m, job, battle), "keep needs its full gold budget")
	p.gold += 1
	check(g.planner._upgrade_in_time(g, 0, m, job, battle)
		and g.s.works[0].keep_end == job.end and p.gold == AI.GOLD_RESERVE,
		"a timely keep adds the decisive point")


func match_check(scale: int, seats: int, kind: String, value: int, beacon: bool = false):
	var world := World.new(seats) if scale == 1 else World.new()
	if scale > 1:
		var tiles := World.make_tiles(kind, value, 55)
		if not check(world.configure(kind, value, "", tiles, [], scale, seats), "prepare " + kind):
			return
	var g = TrackedGame.new(value, world)
	g.planner = TrackedCouncil.new()
	g.s.beacon = beacon
	var bots := range(seats)
	var falls := []
	var sieges := 0
	var limit := 3600 if scale >= 6 else 1800
	var start := Time.get_ticks_msec()
	while g.s.winner < 0 and g.s.t < limit:
		g.tick(bots)
		if not beacon and (g.s.who[Game.BEACON] != -1 or g.job_at(Game.BEACON)):
			check(false, "inactive Beacon targeted")
			return
		for order in g.s.jobs:
			if order.start == g.s.t and order.kind == Game.ATTACK and order.b == g.capital(g.s.who[order.b]):
				sieges += 1
		while falls.size() < seats - g.countries():
			falls.append(g.s.t)
	print("BEACON " if beacon else "CONQUEST ", kind, " ", world.sites.size() - 1, "/", seats, " seed=", value,
		" falls=", falls, " sieges=", sieges, " winner=", g.s.winner,
		" t=", g.s.t, " ms=", Time.get_ticks_msec() - start, " works=", g.orders.slice(1),
		" work_us=", g.planner.work_us, " ", g.s.reason)
	check(g.invalid == 0 and Array(g.orders).reduce(func(a, b): return a + b) == g.s.works.size(),
		"legal orders, price, reserve and cadence")
	check(not g.s.works.is_empty(), "world construction during a full match")
	if beacon and g.s.reason == "event.beacon_held":
		check(g.s.who[g.BEACON] == g.s.winner and g.s.held >= g.HOLD, "Beacon held")
		return
	check(g.s.reason == "event.last_capital" and g.countries() == 1 and g.alive(g.s.winner),
		"last capital on " + kind + " " + str(value))


func _initialize():
	ProjectSettings.set_setting("application/config/name", "bot_check_%d" % OS.get_process_id())
	openings()
	last_route()
	repelled()
	repelled(true)
	repelled(true, true)
	repelled(false, true)
	retaliation()
	capital_support()
	exposed_flank()
	roads()
	common_threat()
	aid()
	privacy()
	coastal_projects()
	budget()
	specialities()
	commerce_cards()
	campaign_cards()
	final_crossing()
	vacant_beacon()
	fleet_orders()
	keep_deadline()
	var conquest := "--conquest" in OS.get_cmdline_user_args()
	var works := "--works" in OS.get_cmdline_user_args()
	if conquest:
		for seed_value in [42, 623, 12071]:
			match_check(3, 2, "random", seed_value)
		for seed_value in [623, 1229]:
			match_check(9, 16, "islands", seed_value)
		for kind in ["islands", "wall"]:
			match_check(9, 8, kind, 12071)
	if conquest or works:
		for beacon in [false, true] if works else [false]:
			for seed_value in [42, 623, 12071]:
				match_check(1, 2, "classic", seed_value, beacon)
			if works:
				match_check(9, 2, "random", 12071, beacon)
			match_check(9, 8, "random", 12071, beacon)
	print("Bots: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
