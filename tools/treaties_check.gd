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
	g.s.t = 49
	g.s.who[1] = 1
	var units = g.s.f[0].u
	check(not g.act(0, Game.TREATY, 1, T.WAR), "opening peace bars a declaration")
	g.tick([])
	check(not g.act(0, Game.ATTACK, 1) and g.s.jobs.is_empty(), "a neutral town is protected")
	check(g.act(0, Game.TREATY, 1, T.WAR) and g.at_war(1, 0), "war applies to both sides")
	var wartime_trust = g.s.relations[g.edge(0, 1)]
	check(wartime_trust < 0, "declaration hurts trust")
	check(not g.act(1, Game.TREATY, 0, T.WAR), "cannot declare twice")
	check(g.act(0, Game.ATTACK, 1), "start attack")
	g.tick([])
	check(g.s.relations[g.edge(0, 1)] < wartime_trust, "attack hurts trust further")
	check(g.act(0, Game.TREATY, 1, T.PEACE) and g.act(1, Game.TREATY, 0, T.ACCEPT), "accept truce")
	check(g.s.jobs.is_empty() and g.s.f[0].u == units, "cancel attack and return units")
	check(g.peace(1, 0) and not g.act(0, Game.ATTACK, 1), "truce blocks attack")
	for i in 59:
		g.tick([])
	check(g.peace(0, 1), "truce lasts 60 seconds")
	g.tick([])
	check(not g.peace(0, 1) and not g.at_war(0, 1), "expiry returns the countries to neutrality")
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


func wealth(g):
	var totals := Vector3i.ZERO
	for p in g.s.f:
		totals += Vector3i(p.g, p.w, p.gold)
	return totals


func exchange():
	var g = Game.new(30)
	var id = g.edge(0, 1)
	var offers = g.s.offers
	var a = g.s.f[0]
	var b = g.s.f[1]
	var prices = {
		T.BUY_FOOD: Vector3i(-5, 0, 3), T.BUY_WOOD: Vector3i(0, -5, 3),
		T.SELL_FOOD: Vector3i(5, 0, -3), T.SELL_WOOD: Vector3i(0, 5, -3),
		T.GOLD_GIFT: Vector3i(0, 0, 3)
	}
	for kind in prices:
		var start = Vector3i(a.g, a.w, a.gold)
		var total = wealth(g)
		check(g.act(0, Game.TREATY, 1, kind), "offer %d" % kind)
		check(Vector3i(a.g, a.w, a.gold) == start, "no payment before acceptance")
		var flat = g.treaties.terms(g, 1, 0, T.ACCEPT)
		check(flat == PackedInt64Array(offers[id]), "network reply includes the exact offer")
		check(g.act(1, Game.TREATY, 0, T.ACCEPT), "accept %d" % kind)
		check(Vector3i(a.g, a.w, a.gold) == start - prices[kind], "sender signs %d" % kind)
		check(wealth(g) == total, "payment conserves all resources")
		check(g.treaties.terms(g, 1, 0, T.ACCEPT) != flat, "reply cannot be replayed")
	a.gold = 3
	b.g = 5
	check(g.act(0, Game.TREATY, 1, T.BUY_FOOD), "affordable purchase")
	var first = g.treaties.terms(g, 1, 0, T.ACCEPT)
	for values in [[2, 5], [3, 4]]:
		a.gold = values[0]
		b.g = values[1]
		var before = [stocks(g), a.gold, b.gold]
		check(
			not g.act(1, Game.TREATY, 0, T.ACCEPT) and [stocks(g), a.gold, b.gold] == before,
			"both balances are checked again at acceptance"
		)
	check(g.act(0, Game.TREATY, 1, T.DECLINE), "withdraw purchase")
	check(g.act(0, Game.TREATY, 1, T.BUY_WOOD), "replace purchase in same second")
	check(first != g.treaties.terms(g, 1, 0, T.ACCEPT), "old reply bound to previous goods")
	check(g.treaties.terms(g, 0, 1, T.PEACE).is_empty(), "proposals carry no private terms")
	for invalid in [-1, T.LAST + 1, 100]:
		check(not g.act(0, Game.TREATY, 2, invalid), "unknown treaty")
	check(not g.act(0, Game.TREATY, 0, T.ALLIANCE), "no self alliance")
	check(not g.act(0, Game.TREATY, g.seats, T.ALLIANCE), "no nonexistent ally")


func agree(g, f, other, kind):
	return g.act(f, Game.TREATY, other, kind) and g.act(other, Game.TREATY, f, T.ACCEPT)


func alliances():
	var g = Game.new(31)
	g.s.beacon = false
	g.s.t = 50
	g.s.who[1] = 1
	var id = g.edge(0, 1)
	var home = g.defence(g.capital(0))
	var foreign = g.defence(g.capital(1))
	var town = g.defence(1)
	var troops = g.s.f[0].u
	check(g.act(0, Game.TREATY, 1, T.WAR), "declare before the raid")
	check(g.act(0, Game.ATTACK, 1), "raid before alliance")
	check(agree(g, 0, 1, T.ALLIANCE), "accept defensive pact")
	check(g.s.jobs.is_empty() and g.s.f[0].u == troops, "pact returns both armies")
	check(g.peace(1, 0) and g.peace(0, 1) and not g.allied(0, 1), "peace without merging teams")
	check(not g.act(1, Game.TREATY, 0, T.ALLIANCE), "cannot renew a live pact")
	check(not g.act(0, Game.TREATY, 1, T.TRIBUTE), "cannot charge tribute twice")
	check(not g.act(0, Game.ATTACK, 1), "no military attack on a partner")
	check(g.defence(g.capital(0)) == home + 1 and g.defence(g.capital(1)) == foreign + 1, "both capitals")
	check(g.defence(1) == town, "ordinary cities receive no capital bonus")
	check(g.s.alliances[id][2] == g.s.t + 180, "three minute alliance")
	check(agree(g, 0, 2, T.ALLIANCE), "a second partner")
	check(not g.peace(1, 2) and g.defence(g.capital(0)) == home + 1, "non-transitive and no stacking")
	check(agree(g, 0, 1, T.GIFT), "aid still available")
	var trust = g.s.relations[id]
	check(g.act(1, Game.TREATY, 0, T.DISSOLVE), "either country can leave")
	check(not g.act(0, Game.TREATY, 1, T.DISSOLVE), "cannot dissolve twice")
	check(g.s.relations[id] == trust - 25, "loses trust")
	check(g.defence(g.capital(0)) == home + 1 and g.defence(g.capital(1)) == foreign, "bonus follows pacts")
	check(g.peace(0, 1) and not g.act(0, Game.ATTACK, 1), "notice prevents immediate ambush")
	g.s.t += T.NOTICE - 1
	check(g.peace(0, 1), "protected for the entire notice")
	g.s.t += 1
	check(not g.peace(0, 1), "notice expired")
	g.s.t = 230
	g.treaties.tick(g, [])
	check(g.s.alliances.is_empty() and not g.peace(0, 2), "natural expiry")
	check(g.defence(g.capital(0)) == home, "natural expiry removes defence")


func limits():
	var g = Game.new(32)
	g.s.t = 90
	var gold = g.s.f[0].gold
	var other = g.s.f[1].gold
	check(agree(g, 0, 1, T.TRIBUTE), "tribute buys peace")
	check(g.s.f[0].gold == gold - 4 and g.s.f[1].gold == other + 4, "transfer tribute once")
	check(agree(g, 0, 1, T.ALLIANCE), "alliance can replace a truce")
	check(g.act(0, Game.TREATY, 1, T.DISSOLVE), "dissolve alliance after tribute")
	check(g.s.truce[g.edge(0, 1)] == g.s.t + 90, "earlier truce not shortened")
	g.s.t = g.open_at - 3
	check(agree(g, 0, 2, T.ALLIANCE), "alliance before opening")
	check(g.s.alliances[g.edge(0, 2)][2] == g.open_at, "cannot block Beacon play")
	check(g.act(0, Game.TREATY, 3, T.TRIBUTE), "pending tribute")
	g.s.t = g.open_at
	g.treaties.tick(g, [])
	check(g.s.alliances.is_empty() and g.s.offers.is_empty(), "opening dissolves pacts")
	check(not g.act(0, Game.TREATY, 1, T.ALLIANCE), "no alliance after opening")
	check(agree(g, 0, 1, T.GOLD_GIFT), "non-military aid survives opening")
	g = Game.new(33)
	check(g.set_teams(Game.TWO_TEAMS, 2), "teams")
	check(not g.act(0, Game.TREATY, 1, T.ALLIANCE), "no rival alliance in team mode")
	check(not g.act(0, Game.TREATY, 2, T.DISSOLVE) and g.allied(0, 2), "fixed teams cannot split")
	check(agree(g, 0, 2, T.BUY_WOOD), "teammates can trade")
	g = Game.new(34)
	check(agree(g, 0, 1, T.ALLIANCE), "pact before duel")
	g.s.who[g.capital(2)] = 3
	g.s.who[g.capital(3)] = 0
	check(not g.peace(0, 1) and g.surviving_side() == -1, "duel starts immediately without joint victory")
	g.treaties.tick(g, [])
	check(g.s.alliances.is_empty() and g.treaties.support(g, 1) == 0, "last two must fight")
	g = Game.new(35)
	check(agree(g, 0, 1, T.ALLIANCE), "pact before elimination")
	g.s.who[g.capital(1)] = 3
	g.treaties.tick(g, [])
	check(g.s.alliances.is_empty() and g.treaties.support(g, 0) == 0, "fallen partner leaves the pact")


func _last_siege(teams := false, shared_win := false, guard := false):
	var g = Game.new(143)
	if teams:
		check(g.set_teams(Game.TWO_TEAMS, 4), "Two fixed teams")
	g.s.t = 61
	g.s.next = 240
	g.s.beacon = false
	g.timers.fill(10000)
	g.s.who[g.capital(1 if shared_win else 2)] = 0 if shared_win else 1
	for site in [1, 16]:
		g.s.who[site] = 0
	g.s.f[0].u = 8
	g.s.f[3].guard = guard
	check(g.countries() == 3 and g.act(0, Game.TREATY, 3, T.WAR)
			and g.act(0, Game.ATTACK, g.capital(3)), "Third capital is under siege")
	var end: int = g.job_at(g.capital(3)).get("end", g.s.t + 10)
	while g.s.t < end - 10:
		g.tick([])
	return g


func _breaks(g) -> int:
	return g.s.log.filter(func(row): return row[1] == "event.duel_peace").size()


func duel_transition():
	for kind in [T.PEACE, T.TRIBUTE, T.ALLIANCE]:
		var g = _last_siege(kind == T.PEACE)
		var id = g.edge(0, 1)
		check(agree(g, 0, 1, kind), "Signed treaty before duel %d" % kind)
		check(g.act(0, Game.TREATY, 1, T.GIFT), "An unrelated outstanding offer")
		var funds: int = g.s.f[0].gold
		for tick in 9:
			g.tick([])
		check(g.peace(0, 1) and g.countries() == 3 and _breaks(g) == 0, "Protected until the third capital falls")
		g.tick([])
		check(g.countries() == 2 and not g.peace(0, 1) and not g.at_war(0, 1)
				and g.s.offers.is_empty() and not g.s.truce.has(id) and not g.s.alliances.has(id)
				and g.s.f[0].gold == funds and _breaks(g) == 1, "Instant neutral duel. No stale timer, refund or attack")
		check(not g.act(1, Game.TREATY, 0, T.ACCEPT) and not g.act(0, Game.ATTACK, g.capital(1)),
			"No stale response or unauthorised march")
		g.tick([])
		check(_breaks(g) == 1 and g.can_declare(1, 0), "One notice, then ordinary declarations")
	for holds in [false, true]:
		var g = _last_siege(false, false, holds)
		var funds: int = g.s.f[0].gold
		check(g.act(0, Game.TREATY, 1, T.TRIBUTE), "Payment awaits an AI signature")
		for tick in 9:
			g.tick([])
		g.tick([1])
		check(g.peace(0, 1) == holds and g.s.f[0].gold == funds - (4 if holds else 0)
				and g.s.offers.is_empty() and _breaks(g) == 0, "Only a surviving truce is signed and paid on the siege tick")
	var saved = _last_siege()
	check(saved.act(0, Game.TREATY, 3, T.TRIBUTE), "Offer peace to the besieged country")
	for tick in 9:
		saved.tick([])
	saved.tick([3])
	check(saved.alive(3) and saved.peace(0, 3) and not saved.job_at(saved.capital(3)),
		"The two belligerents can still stop their own battle on its final tick")
	var team = _last_siege(true, true)
	for tick in 10:
		team.tick([])
	check(team.won(0) and team.won(2) and team.peace(0, 2) and not _breaks(team),
		"The last two teammates win together without a duel")
	var beacon = _last_siege()
	beacon.s.beacon = true
	beacon.open_at = beacon.s.t + 10
	check(agree(beacon, 0, 1, T.TRIBUTE) and beacon.s.truce[beacon.edge(0, 1)] == beacon.open_at,
		"Tribute ends at Beacon opening")
	for tick in 10:
		beacon.tick([])
	check(not beacon.peace(0, 1) and not _breaks(beacon), "No early-break notice when a truce expires naturally")


func partners():
	for score in [0, 25]:
		var g = Game.new(40)
		g.s.relations[g.edge(0, 1)] = score
		check(g.act(0, Game.TREATY, 1, T.ALLIANCE), "ask a bot for an alliance")
		for t in 8:
			g.s.t += 1
			g.treaties.tick(g, [1])
		check(g.treaties.alliance(g, 0, 1) == (score > 0), "bot values mutual trust")
	var g = Game.new(41)
	var id = g.edge(0, 1)
	g.s.relations[id] = 25
	g.treaties._initiative(g, [1])
	check(g.s.offers.get(id, [0, 0, 0, -1])[3] == T.ALLIANCE, "trusted bot proposes alliance")
	g = Game.new(42)
	g.s.f[1].w = 12
	check(g.act(0, Game.TREATY, 1, T.BUY_WOOD), "buy surplus timber from bot")
	for t in 8:
		g.s.t += 1
		g.treaties.tick(g, [1])
	check(g.s.f[1].w == 7 and g.s.offers.is_empty(), "bot accepts when it can keep enough timber")
	g.s.f[1].w = 5
	check(g.act(0, Game.TREATY, 1, T.BUY_WOOD), "try to buy last timber")
	for t in 8:
		g.s.t += 1
		g.treaties.tick(g, [1])
	check(g.s.f[1].w == 5 and g.s.offers.is_empty(), "bot protects its reserve")


func perspective():
	var g = Game.new(43)
	var sheet = preload("res://ui/diplomacy.gd").new()
	for locale in ["ru", "en"]:
		Game.L.select(locale)
		for kind in T.COST:
			check(not sheet.offer_title(kind).contains("."), "localized offer name")
			check(not sheet._terms(g, kind, true).contains("envoy."), "recipient terms")
			check(not sheet._terms(g, kind).contains("envoy."), "sender terms")
		for kind in sheet.TRADE:
			var opposite: int = sheet.REVERSE[kind]
			check(T.COST[kind] == -T.COST[opposite], "trade terms are symmetric")
			check(sheet._terms(g, kind, true) == sheet._terms(g, opposite), "trade stated in my direction")
		var capital = g.capital(1)
		g.s.who[g.BEACON] = 1
		g.s.who[1] = 1
		check(sheet._population(g, 1) == g.s.villages[capital].n + g.s.villages[1].n, "public population")
		g.s.f[1].cards[3] = 5
		check(sheet._paths(g, g.s.f[1].cards) == Game.L.t(g.Deck.PATHS[g.path_index(1)]), "public build path")


func _initialize():
	trade()
	peace()
	bots()
	exchange()
	alliances()
	limits()
	duel_transition()
	partners()
	perspective()
	print("Treaties: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
