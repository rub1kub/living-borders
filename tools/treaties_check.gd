extends SceneTree
## godot --headless --path prototype --script ../tools/treaties_check.gd
const Game = preload("res://game.gd")
const T = preload("res://treaties.gd")
var checks = 0
var failures = 0


func check(ok, label):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func stocks(g):
	var a = g.s.f[0]
	var b = g.s.f[1]
	return [a.g, a.w, b.g, b.w]


func trade():
	var g = Game.new(11)
	var id = g.edge(0, 1)
	var before = stocks(g)
	check(g.act(0, Game.TREATY, 1, T.FOOD), "offer food")
	check(not g.act(0, Game.TREATY, 1, T.ACCEPT), "sender cannot accept")
	check(not g.act(1, Game.TREATY, 0, T.GIFT), "one pending offer per pair")
	check(g.act(1, Game.TREATY, 0, T.DECLINE) and g.s.offers.is_empty(), "decline")
	var trust = g.s.relations[id]
	check(trust < 0 and stocks(g) == before, "decline affects trust only")
	check(g.act(0, Game.TREATY, 1, T.WOOD) and g.act(0, Game.TREATY, 1, T.DECLINE), "withdraw")
	check(
		g.s.relations[id] == trust and stocks(g) == before and g.s.offers.is_empty(), "withdrawal has no cost"
	)
	check(g.act(0, Game.TREATY, 1, T.FOOD) and g.act(1, Game.TREATY, 0, T.ACCEPT), "accept food")
	check(stocks(g) == [before[0] - 4, before[1] + 4, before[2] + 4, before[3] - 4], "transfer both goods")
	check(not g.act(1, Game.TREATY, 0, T.ACCEPT), "no duplicate payment")
	check(
		g.act(0, Game.TREATY, 1, T.WOOD) and g.act(1, Game.TREATY, 0, T.ACCEPT) and stocks(g) == before,
		"reverse trade"
	)
	check(g.act(0, Game.TREATY, 1, T.GIFT) and g.act(1, Game.TREATY, 0, T.ACCEPT), "accept gift")
	check(
		stocks(g) == [before[0] - 3, before[1], before[2] + 3, before[3]] and g.s.relations[id] > 0,
		"gift and trust"
	)
	check(g.act(0, Game.TREATY, 1, T.FOOD), "new offer")
	for pair in [[3, 8], [8, 3]]:
		g.s.f[0].g = pair[0]
		g.s.f[1].w = pair[1]
		before = stocks(g)
		check(
			not g.act(1, Game.TREATY, 0, T.ACCEPT) and stocks(g) == before and id in g.s.offers,
			"insufficient funds on either side"
		)
	for i in T.TTL - 1:
		g.tick([])
	check(id in g.s.offers, "offer still open")
	g.tick([])
	check(g.s.offers.is_empty() and not g.act(1, Game.TREATY, 0, T.ACCEPT), "expired offer")


func peace():
	var g = Game.new(12)
	g.s.t = 50
	g.s.who[1] = 1
	var units = g.s.f[0].u
	check(g.act(0, Game.ATTACK, 1), "start attack")
	g.tick([])
	check(g.s.relations[g.edge(0, 1)] < 0, "attack hurts trust")
	check(g.act(0, Game.TREATY, 1, T.PEACE) and g.act(1, Game.TREATY, 0, T.ACCEPT), "accept truce")
	check(g.s.jobs.is_empty() and g.s.f[0].u == units, "cancel attack and return units")
	check(g.peace(1, 0) and not g.act(0, Game.ATTACK, 1), "truce blocks attack")
	for i in 59:
		g.tick([])
	check(g.peace(0, 1), "truce lasts 60 seconds")
	g.tick([])
	check(not g.peace(0, 1), "truce expires")
	g.s.t = Game.OPEN - 1
	check(g.act(0, Game.TREATY, 1, T.PEACE) and g.act(1, Game.TREATY, 0, T.ACCEPT), "late truce")
	check(g.act(0, Game.TREATY, 2, T.GIFT), "gift before opening")
	g.tick([])
	check(not g.peace(0, 1) and not g.act(0, Game.TREATY, 1, T.PEACE), "beacon ends truce")
	check(g.act(2, Game.TREATY, 0, T.ACCEPT), "economic offer survives opening")
	g.s.who[10] = -1
	g.s.who[15] = -1
	check(not g.act(0, Game.TREATY, 1, T.GIFT), "no diplomacy with two countries")


func bots():
	var g = Game.new(13)
	check(g.act(0, Game.TREATY, 1, T.GIFT), "offer gift to bot")
	for i in 3:
		g.tick([1])
	check(g.s.offers.is_empty() and g.s.relations[g.edge(0, 1)] >= 20, "bot accepts gift")
	g = Game.new(14)
	g.s.relations[g.edge(0, 1)] = -30
	check(g.act(0, Game.TREATY, 1, T.PEACE), "offer truce to hostile bot")
	for i in 3:
		g.tick([1])
	check(g.s.offers.is_empty() and not g.peace(0, 1), "hostile bot declines")
	g = Game.new(15)
	for i in 34:
		g.tick([1, 2, 3])
	var offers = g.s.offers.values()
	check(
		offers.size() == 1 and offers[0][1] == 0 and offers[0][0] in [1, 2, 3], "first bot proposal to player"
	)


func _initialize():
	trade()
	peace()
	bots()
	print("Treaties: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
