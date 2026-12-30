extends SceneTree
## godot --headless --path prototype --script ../tools/growth_check.gd
const Game = preload("res://game.gd")
const Hearth = preload("res://hearth.gd")
const SEED := 12071
var checks := 0
var failures := 0


func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL growth ", label)


func advance(g, seconds: int):
	for t in seconds:
		g.tick([])


func households(g, seconds: int):
	# Isolate the supplies. Exclude taxes, recruitment and card bonuses.
	for t in seconds:
		g.s.t += 1
		Hearth.tick(g)


func autonomous():
	var g = Game.new(SEED)
	var s = g.s
	var p = s.f[0]
	p.g = 0
	p.w = 0
	for i in [1, 2, 3, Game.BEACON]:
		s.who[i] = 0
	s.who[8] = 1 # Hostile neighbour across the strait from 3.
	s.who[6] = 1
	s.who[11] = 2
	s.truce[g.edge(1, 2)] = 400 # Neighbours 6 and 11 have a truce.
	var owners = s.who.duplicate()
	var income = g.income(0)
	var defence = g.defence(3)
	var home = s.villages[0]
	var town = s.villages[2]
	check(Hearth.stage(home) == 1 and Hearth.next_growth(home) == 8, "capital starts with homes")
	check(Hearth.stage(town) == 0 and Hearth.next_growth(town) == 1, "empty hamlet")
	var seen := [0]
	var last_growth := 0
	for tick in 300:
		var previous = town.n
		var received = town.received.duplicate()
		var reserves = [p.g, p.w]
		households(g, 1)
		if s.t == 50:
			check(g.act(0, Game.TREATY, 1, g.treaties.WAR), "hostile border across the strait")
		check(p.g >= reserves[0] and p.w >= reserves[1], "no treasury withdrawal at %d" % s.t)
		for k in 2:
			check(town.received[k] - received[k] in [0, 1, 2], "bounded delivery %d/%d" % [k, s.t])
		if town.n != previous:
			check(town.n == previous + 1 and s.t - last_growth >= 30, "single new home at %d" % s.t)
			last_growth = s.t
		var level := Hearth.stage(town)
		if level != seen[-1]:
			seen.append(level)
		var left: int = [1, 8, 16, town.saved][level] - town.saved
		check(Hearth.next_growth(town) == left and left >= 0, "delivery countdown at %d" % s.t)
		if s.t == 30:
			check(town.received == [1, 0] and town.n == 6, "first harvest funds a home")
		if s.t == 75:
			check(town.received == [2, 1], "separate grain and timber counters")
	check(s.who == owners and s.villages[Game.BEACON].is_empty(), "no new towns")
	check(seen == [0, 1, 2, 3] and Hearth.stage(home) == 3, "all stages reached")
	check(home.n == 22 and town.n == 13, "population limits")
	check(s.build[1] == 2 and s.build[2] == 1 and s.build[3] == 3, "woodland, field, border")
	check(s.build[6] == 2 and s.build[11] == 2, "truce keeps trade open")
	# Compare with equal storage pressure. Diverted supplies are not destroyed.
	var stock := [p.g, p.w]
	p.g = 0
	p.w = 0
	check(g.income(0)[0] > income[0] and g.income(0)[1] > income[1], "productive buildings")
	p.g = stock[0]
	p.w = stock[1]
	check(g.defence(3) > defence, "outpost protects the border")
	var surplus := 0
	for i in [0, 1, 2, 3]:
		var v = s.villages[i]
		check(v.auto_build > 0 and v.auto_build == s.build[i], "builders at %d" % i)
		check(v.received[0] + v.received[1] == v.saved, "lifetime deliveries at %d" % i)
		surplus += v.saved - v.prosper - Hearth.BUILD_COST
	check(p.g + p.w + p.civic == surplus, "all local costs paid exactly once")
	print("Autonomous stages ", seen, " capital ", home.n, " residents, local surplus ", surplus)


func blockade():
	var g = Game.new(SEED)
	g.s.who[8] = 0
	var town = g.s.villages[8]
	households(g, 285)
	check(town.gifts.min() > 2 and town.idle == 285, "workers stockpile during isolation")
	check(town.n == 5 and town.received == [0, 0] and not town.auto_build, "no isolated growth")
	check(g.act(0, Game.TREATY, 1, g.treaties.WAR), "border at the reconnected village")
	g.s.who[3] = 0
	households(g, 15)
	check(town.received == [2, 2] and town.n == 6 and Hearth.stage(town) == 1, "limited first convoy")
	households(g, 30)
	check(town.n == 7 and town.auto_build == 3, "growth resumes at the border")


func orders():
	var g = Game.new(SEED)
	check(g.act(0, Game.SETTLE, 2) and g.act(0, Game.SETTLE, 3), "found two villages")
	check(g.act(1, Game.SETTLE, 8), "found a rival village")
	advance(g, 12 + 130)
	var s = g.s
	var manual = s.villages[2]
	var border = s.villages[3]
	check(g.act(0, Game.BUILD, 2, 2), "manual order before automatic mill")
	check(g.act(1, Game.TREATY, 0, g.treaties.WAR), "declare before the raid")
	check(g.act(1, Game.ATTACK, 3) and g.act(0, Game.MILITIA, 3), "raid and militia")
	var before = border.duplicate(true)
	advance(g, 5)
	check(manual.saved >= 8 and s.build[2] == 0 and not manual.auto_build, "reserve manual site")
	check(border.alert >= 0 and not border.auto_build and border.n == before.n, "no building in battle")
	check(border.work == before.work and border.received == before.received, "production paused")
	advance(g, 60)
	check(s.build[2] == 2 and manual.auto_build == 0, "keep player choice")
	check(s.who[3] == 0 and border.auto_build == 3 and border.saved > before.saved, "after defence")
	check(not g.act(0, Game.BUILD, 3, 3), "do not pay for an identical outpost")
	check(g.act(0, Game.BUILD, 3, 1), "player can replace the automatic outpost")
	advance(g, 60)
	check(s.build[3] == 1 and border.auto_build == 0, "manual replacement retained")


func relocation():
	var g = Game.new(SEED)
	check(g.act(0, Game.SETTLE, 2), "settle before moving")
	advance(g, 12 + 130)
	var s = g.s
	var v = s.villages[2]
	var receipts = v.received.duplicate()
	s.f[0].move = 2
	check(g.act(0, Game.MOVE, 3, 2), "start relocation")
	advance(g, 12)
	check(s.who[2] < 0 and s.villages[2].received == [0, 0], "old location cleared")
	check(is_same(v, s.villages[3]) and v.received == receipts and not v.auto_build, "move without building")
	advance(g, 15)
	check(v.auto_build == 2 and s.build[3] == 2, "specialize on the new terrain")
	check(g.act(0, Game.MOVE, 2, 3), "move an improved town")
	advance(g, 12)
	check(s.build[3] == 0 and s.build[2] == 2 and s.villages[2].auto_build == 2, "keep specialization")


# Another district may reach a neutral plot between the order and its last tick.
# A civilian job must not take even the centre cell from another country.
func disputed_sites():
	var g = Game.new(SEED)
	var s = g.s
	var p = s.f[0]
	var first: int = g.frontier.grid.index_of(g.positions[2])
	var next: int = g.frontier.grid.index_of(g.positions[3])
	var stock := Vector2i(p.g, p.w)
	check(g.act(0, Game.SETTLE, 2), "charter on empty land")
	g.frontier.place(s, first, 1)
	g.finish(g.job_at(2))
	check(s.who[2] < 0 and s.land[first] == 2 and not g.job_at(2), "rival keeps the disputed site")
	check(Vector2i(p.g, p.w) == stock and not p.plot_return.moved, "refund the full founding price")
	if s.who[2] >= 0:
		return
	g.frontier.place(s, first, -1)
	check(g.act(0, Game.SETTLE, 2), "new charter after withdrawal")
	g.finish(g.job_at(2))
	p.move = 1
	var residents = s.villages[2]
	g.frontier.place(s, next, 1)
	check(not g.act(0, Game.MOVE, 3, 2) and p.move == 1, "cannot relocate into a claimed plot")
	if g.job_at(3):
		return
	g.frontier.place(s, next, -1)
	check(g.act(0, Game.MOVE, 3, 2), "relocate onto a vacant plot")
	g.frontier.place(s, next, 1)
	g.finish(g.job_at(3))
	check(s.who[3] == -1 and s.land[next] == 2 and s.who[2] == 0 and p.move == 1
		and p.plot_return.moved and is_same(residents, s.villages[2]),
		"no lost town or move charge on a disputed relocation")

	# Free placement patches the atlas. A failed charter must retire the patch
	# as well, without refunding again when the clock reaches the next tick.
	var manual = Game.new(SEED)
	var point := Vector2(254, 104)
	var site: int = manual.plot(0, point).b
	var original: Vector2 = manual.positions[site]
	check(manual.found(0, point) and manual.s.plots.has(site), "player placed a custom site")
	var job: Dictionary = manual.job_at(site)
	var reserved: int = manual.frontier.grid.index_of(point)
	advance(manual, job.end - 1)
	var funds = manual.s.f[0]
	var expected: Vector2i = Vector2i(funds.g, funds.w) + job.paid
	manual.frontier.place(manual.s, reserved, 1)
	manual.s.land_rev += 1
	advance(manual, 1)
	check(manual.s.land[reserved] == 2 and manual.s.who[site] < 0 and not manual.s.plots.has(site)
		and manual.positions[site] == original, "release the contested custom site and restore the atlas")
	check(Vector2i(funds.g, funds.w) == expected and funds.plot_return.at == manual.s.t,
		"return exactly the reserved supplies when the order expires")
	advance(manual, 1)
	check(Vector2i(funds.g, funds.w) == expected, "refund is applied once")


func populated():
	var world = Game.World.new()
	var tiles = Game.World.make_tiles("random", SEED, 55)
	if not world.configure("random", SEED, "", tiles, [], 9, 16):
		check(false, "large world setup")
		return
	var g = Game.new(SEED, world)
	# Simultaneous founding stresses the busiest delivery tick. Give each site
	# to a connected neighbour and start with empty national stockpiles.
	var wave = world.capitals.duplicate()
	var cursor := 0
	while cursor < wave.size():
		var site = wave[cursor]
		cursor += 1
		for i in g.adj[site]:
			if i != Game.BEACON and g.s.who[i] < 0:
				g.s.who[i] = g.s.who[site]
				wave.append(i)
	for p in g.s.f:
		p.g = 0
		p.w = 0
	var owners = g.s.who.duplicate()
	households(g, 300)
	check(wave.size() == 540 and g.s.who == owners, "full world, stable ownership")
	var types := [0, 0, 0, 0]
	var people := 0
	var supplies := 0
	var spent := 0
	var surplus := 0
	for i in wave:
		var v = g.s.villages[i]
		check(v.saved == v.received[0] + v.received[1], "parcels at %d" % i)
		check(v.auto_build > 0 and v.auto_build == g.s.build[i], "improvement at %d" % i)
		check(Hearth.stage(v) == 3 and Hearth.next_growth(v) == 0, "large city %d" % i)
		types[v.auto_build] += 1
		people += v.n
		spent += v.prosper + Hearth.BUILD_COST
		supplies += v.saved
	for p in g.s.f:
		surplus += p.g + p.w + p.civic
	check(people == 7164 and supplies == spent + surplus, "world population and supplies balance")
	print("Populated world ", types, " people ", people, " local ", spent, " surplus ", surplus)


func _initialize():
	autonomous()
	blockade()
	orders()
	relocation()
	disputed_sites()
	populated()
	print("Growth ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))
