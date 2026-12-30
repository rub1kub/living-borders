extends SceneTree
## Standalone strategy regression. Run: godot --headless --path prototype --script ../tools/playtest.gd
const Game = preload("res://game.gd")
const Hearth = preload("res://hearth.gd")
const SAMPLE = 12


func march(g, site: int) -> bool:
	var owner: int = g.s.who[site]
	if owner >= 0 and not g.at_war(0, owner):
		if g.rate(0, site, Game.ATTACK).err or not g.act(0, Game.TREATY, owner, g.treaties.WAR):
			return false
	return g.act(0, Game.ATTACK, site)


func player(g, mode):
	var p = g.s.f[0]
	var t = g.s.t
	if p.hand:
		for c in [6, 2, 5, p.auto]:
			if g.act(0, Game.PICK, c, p.draft):
				break
	if mode == "watch":
		return
	if t % 5 != 0 and t != 1:
		return
	if mode == "fort":
		for i in [0, 20, 3]:
			if g.act(0, Game.MILITIA, i):
				return
	if march(g, Game.BEACON):
		return
	if mode == "rush" and g.s.who[3] == 0 and g.s.who[8] == 0:
		if march(g, 5):
			return
	for i in [3] if mode == "wait" else [3, 2, 1, 4]:
		if g.act(0, Game.SETTLE, i):
			return
	if mode == "wait":
		return
	if mode == "fort":
		for i in [3, 0, 4, 1]:
			if g.act(0, Game.BUILD, i, 3):
				return
	if mode == "rush" or mode == "fort":
		for i in [5, 15, 10, 8, 18, 13, 19, 16, 7, 12, 14, 9, 11, 6, 17]:
			if g.s.who[i] in [0, -1]:
				continue
			if march(g, i):
				return


func run(mode):
	var wins = [0, 0, 0, 0, 0]
	var causes = {}
	var times = []
	var eliminated = []
	var remaining = []
	var orders = []
	var picks = 0
	for index in range(SAMPLE):
		var g = Game.new(index + 1)
		var out = 0
		var count = 0
		while g.s.t < 800 and g.s.winner < 0:
			g.tick([0, 1, 2, 3] if mode == "bot" else [1, 2, 3])
			if not g.alive(0) and out == 0:
				out = g.s.t
			if g.alive(0) and mode != "bot":
				var start = g.s.jobs.size()
				player(g, mode)
				count += g.s.jobs.size() - start
		if out:
			eliminated.append(out)
		orders.append(count)
		remaining.append(g.countries())
		causes[g.s.reason] = causes.get(g.s.reason, 0) + 1
		wins[g.s.winner] += 1
		times.append(g.s.t)
		for c in g.s.f[0].cards:
			picks += c
	print(
		mode,
		" wins ",
		wins,
		" reasons ",
		causes,
		" finish ",
		times,
		" out0 ",
		eliminated,
		" alive ",
		remaining,
		" orders ",
		orders,
		" avg picks ",
		float(picks) / SAMPLE
	)


func probes():
	var g = Game.new(42)
	for t in Game.OPEN - 1:
		g.tick([])
	g.s.who[3] = 0
	g.s.f[0].u = 7
	g.tick([])
	g.act(0, Game.ATTACK, 20)
	while g.s.who[20] != 0 and g.s.t < Game.OPEN + 30:
		g.tick([])
	print("captured ", g.s.t, " held ", g.s.held)
	assert(g.s.held == 0 and g.s.who[20] == 0)
	var now = g.s.t
	while g.s.winner < 0 and g.s.t < Game.OPEN + Game.HOLD + 40:
		g.tick([])
	print("beacon win after ", g.s.t - now, "s")
	assert(g.s.winner == 0 and g.s.t - now == Game.HOLD)
	g = Game.new(99)
	for t in 10000:
		g.tick([])
		for f in 4:
			var p = g.s.f[f]
			if p.hand:
				assert(
					(
						p.hand.size() == 3
						and p.hand[0] != p.hand[1]
						and p.hand[0] != p.hand[2]
						and p.hand[1] != p.hand[2]
					)
				)
				if f == 0:
					if p.pin >= 0:
						assert(p.pin in p.hand)
					assert(g.act(0, Game.PICK, p.pin if p.pin >= 0 else p.hand[0], p.draft))
					if p.pin == -1:
						g.act(0, Game.PIN, p.cards.find(1))
				if f == 1:
					g.act(f, Game.PICK, p.auto, p.draft)
	print("long, pin ", g.s.f[0].cards.max(), " normal ", g.s.f[1].cards.max())
	assert(g.s.f[0].cards.max() == g.s.deal and g.s.deal == 1 + int((10000 - Game.FIRST) / Game.INTERVAL))
	g = Game.new(3)
	g.s.who[3] = 0
	g.s.who[8] = 1
	for t in 60:
		g.tick([])
	assert(g.act(1, Game.TREATY, 0, g.treaties.WAR))
	print("attack available at 60 ", g.rate(1, 3, Game.ATTACK))
	print("attack ", g.act(1, Game.ATTACK, 3), " response ", g.rate(0, 3, Game.BUILD, 3))
	var units = g.s.f[0].u
	assert(g.rate(0, 3, Game.MILITIA).u == 2 and g.rate(0, 3, Game.MILITIA).err == "")
	assert(not g.act(1, Game.MILITIA, 3))
	assert(g.act(0, Game.MILITIA, 3) and g.s.f[0].u == units - 2 and g.defence(3) == 4)
	assert(not g.act(0, Game.MILITIA, 3))
	for t in g.job_at(3).end - g.s.t + 1:
		g.tick([])
	assert(g.s.who[3] == 0 and g.defence(3) == 2)
	print("militia stopped capture and expired")
	g = Game.new(8)
	g.s.who[3] = 0
	g.s.who[8] = 1
	for t in Game.CUMULATIVE - 8:
		g.tick([])
	g.s.who[Game.BEACON] = 0
	for t in 8:
		g.tick([])
	assert(g.s.totals[0] == 8)
	assert(g.act(1, Game.TREATY, 0, g.treaties.WAR))
	assert(g.act(1, Game.ATTACK, Game.BEACON))
	assert(g.act(0, Game.MILITIA, Game.BEACON))
	assert(g.defence(Game.BEACON) == 5)
	for t in g.job_at(Game.BEACON).end - g.s.t + 1:
		g.tick([])
	assert(g.s.who[Game.BEACON] == 0 and g.defence(Game.BEACON) == 3)
	# Exercise the cumulative clock through two uncontested changes of hands.
	for seat in [0, 1]:
		assert(g.act(seat, Game.GUARD, 0, 0))
	assert(g.act(1, Game.ATTACK, Game.BEACON))
	for t in g.job_at(Game.BEACON).end - g.s.t + 1:
		g.tick([])
	var bank = g.s.totals[0]
	assert(g.s.who[Game.BEACON] == 1 and g.s.held == 1 and bank > 0)
	assert(g.act(0, Game.ATTACK, Game.BEACON))
	for t in g.job_at(Game.BEACON).end - g.s.t + 1:
		g.tick([])
	assert(g.s.held == bank + 1 and g.s.who[Game.BEACON] == 0)
	print("beacon resumed at ", bank, "s, remaining ", Game.HOLD - g.s.held)


func stalemate():
	var g = Game.new(7)
	var longest = 0
	var flips = 0
	var last = -1
	while g.s.t < 4000 and g.s.winner < 0:
		g.tick([1, 2, 3])
		if g.alive(0):
			player(g, "fort")
		if last != g.s.who[20]:
			last = g.s.who[20]
			flips += 1
		longest = maxi(longest, g.s.held)
		if g.s.t % 200 == 0:
			print("s ", g.s.t, " held ", g.s.held, " flips ", flips, " peak ", longest, " owners ", g.s.who)
	print("finish ", g.s.t, " flips ", flips, " winner ", g.s.winner, " cause ", g.s.reason)


func villagers():
	# Hold recruitment constant to isolate what the households actually deliver.
	var g = Game.new(4)
	g.s.f[0].u = g.cap(0)
	var c = g.s.villages[0]
	var people = c.n
	var baseline = [0, 0]
	var start = [g.s.f[0].g, g.s.f[0].w]
	for t in 45:
		if (t + 1) % g.INCOME == 0:
			var due = g.income(0)
			for k in 2:
				baseline[k] += due[k]
		g.tick([])
	var bonus = [g.s.f[0].g - start[0] - baseline[0], g.s.f[0].w - start[1] - baseline[1]]
	assert(c.n > people and c.saved > 0)
	assert(bonus[0] + bonus[1] + c.n - people == c.saved)
	assert(bonus[0] + bonus[1] > 0)
	print(
		"households after 45s, delivered ",
		c.saved,
		", net food/wood ",
		bonus,
		", extra people ",
		c.n - people
	)

	# Real settlement grows for 30 seconds, moves and survives a raid.
	g = Game.new(21)
	assert(g.act(0, Game.SETTLE, 2) and g.act(1, Game.SETTLE, 8))
	for t in 42:
		g.tick([])
	g.s.f[0].hand = [7]
	assert(g.act(0, Game.PICK, 7, g.s.f[0].draft))
	var village = g.s.villages[2]
	var before = village.duplicate(true)
	var roles = []
	for h in before.n:
		roles.append(Hearth.role(village, h))
	assert(g.act(0, Game.MOVE, 3, 2))
	for t in 12:
		g.tick([])
	assert(g.s.who[2] == -1 and g.s.who[3] == 0 and g.s.villages[3] == village)
	assert(before.born == village.born and before.origin == village.origin and before.n == village.n)
	assert(before.n > 5 and before.prosper == village.prosper and village.saved >= before.saved)
	for h in before.n:
		assert(roles[h] == Hearth.role(g.s.villages[3], h))
	print("moved from 2 to 3 at ", g.s.t, ", retained ", village.n, " roles ", roles)
	assert(g.act(1, Game.TREATY, 0, g.treaties.WAR))
	assert(g.act(1, Game.ATTACK, 3))
	assert(g.act(0, Game.MILITIA, 3))
	before = village.duplicate(true)
	var frozen = Hearth.phase(village, 0, g.s.t)
	var duration = g.job_at(3).end - g.s.t
	for t in duration - 1:
		g.tick([])
		assert(village.alert >= 0 and village.paused == t + 1)
		assert(
			(
				village.n == before.n
				and village.work == before.work
				and village.gifts == before.gifts
				and village.saved == before.saved
			)
		)
		assert(Hearth.phase(village, 0, g.s.t) == frozen)
	assert(village.alert >= 0 and village.paused == duration - 1)
	g.tick([])
	assert(g.s.who[3] == 0 and village.alert == -1 and village.safe == g.s.t)
	for t in 90:
		g.tick([])
	assert(village.saved > before.saved and village.n > before.n)
	print(
		"attack paused work ",
		village.paused,
		" of ",
		duration,
		" ticks, then delivered ",
		village.saved - before.saved,
		" additional parcels"
	)


func seat_test(n):
	var wins = [0, 0, 0, 0]
	var losses = [0, 0, 0, 0]
	var avg_alive = [0, 0, 0, 0]
	var avg_size = [0, 0, 0, 0]
	var incomplete = 0
	var cause = {}
	for index in range(n):
		var g = Game.new(index + 1)
		var first = false
		while g.s.t < 800 and g.s.winner < 0:
			g.tick([0, 1, 2, 3])
			if g.s.t == 150:
				for f in 4:
					avg_size[f] += g.count(f)
			for f in 4:
				if g.alive(f):
					avg_alive[f] += 1
				elif not first:
					first = true
					losses[f] += 1
		if g.s.winner < 0:
			incomplete += 1
		else:
			wins[g.s.winner] += 1
		cause[g.s.reason] = cause.get(g.s.reason, 0) + 1
		if (index + 1) % 25 == 0:
			print(
				index + 1,
				" games, wins ",
				wins,
				" first out ",
				losses,
				" alive seconds ",
				avg_alive,
				" size at 150 ",
				avg_size,
				" incomplete ",
				incomplete,
				" ",
				cause
			)


func _initialize():
	if "--seats" in OS.get_cmdline_user_args():
		seat_test(100)
		quit()
		return
	villagers()
	stalemate()
	probes()
	if "--probes-only" in OS.get_cmdline_user_args():
		quit()
		return
	for mode in ["bot", "watch", "wait", "fort", "rush"]:
		run(mode)
	quit()
