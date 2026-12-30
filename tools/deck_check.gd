extends SceneTree
## godot --headless --path prototype --script ../tools/deck_check.gd -- --silent
const Game = preload("res://game.gd")
const Deck = preload("res://deck.gd")
const L = preload("res://i18n/catalog.gd")
const REGULAR := [
	"mill", "store", "walled", "harbor", "pit", "market", "barracks",
	"battery", "academy", "granary", "field", "forest", "bridge", "calm", "both", "bread"
]
const WALLET := ["food", "wood", "gold", "moves", "squads", "freeze"]
var card_count := Deck.CARDS.size()
var set_count := Deck.FAMILIES.size()
var path_count := Deck.PATHS.size()
var failed := false


func expect(ok: bool, label: String) -> bool:
	if not ok:
		printerr("FAIL deck ", label)
		failed = true
	return ok


func catalog(g) -> bool:
	if not expect(card_count >= 360 and card_count == 3 * set_count and set_count == Deck.BONUSES.size(), "catalog shape"):
		return false
	for locale in ["ru", "en"]:
		L.select(locale)
		for section in [Deck.CARDS, Deck.FAMILIES, Deck.BONUSES, Deck.PATHS]:
			var seen := {}
			for key in section:
				var name := L.t(key)
				if not expect(key != name and name and not seen.has(name), locale + " " + key):
					return false
				seen[name] = true
		var descriptions := {}
		for id in card_count:
			var line: String = g.desc(id, 2)
			if not expect(line != "" and "deck." not in line and not descriptions.has(line), "description " + str(id)):
				return false
			descriptions[line] = true
		for k in set_count:
			var bonus: String = g.bonus(k, 2)
			if not expect(bonus != "" and "deck." not in bonus and not descriptions.has(bonus), "bonus " + str(k)):
				return false
			descriptions[bonus] = true
	# The original assembly already grants a free squad each 30 s (id 6).
	var signatures := {"recruit": true}
	for row in Deck.RULES:
		for rule in row:
			var shape := PackedStringArray()
			for key in rule:
				if rule[key] is int:
					shape.append(key)
				else:
					for reward in rule[key]:
						shape.append(key + "/" + reward)
			shape.sort()
			var signature := ",".join(shape)
			if not expect(signature and not signatures.has(signature), "repeated mechanic " + signature):
				return false
			signatures[signature] = true
	return true


func draft(g, p: Dictionary) -> bool:
	g.s.deal += 1
	g.draw(0)
	if not expect(p.hand.size() == 3 and p.auto in p.hand and p.draft == g.s.deal, "deal"):
		return false
	for id in p.hand:
		if not expect(id >= 0 and id < card_count and p.hand.count(id) == 1, "unique choices"):
			return false
	return true


func openings(g) -> bool:
	var p: Dictionary = g.s.f[0]
	var counts := []
	counts.resize(path_count)
	counts.fill(0)
	var seen := {}
	for i in 4096:
		if not draft(g, p):
			return false
		var paths := {}
		for id in p.hand:
			seen[id] = true
			paths[Deck.path(id / 3)] = true
		if not expect(paths.size() == 3, "three paths at the start"):
			return false
		counts[Deck.path(p.auto / 3)] += 1
	if not expect(seen.size() == card_count, "every card can be in the first hand"):
		return false
	for n in counts:
		if not expect(n >= 390 and n <= 640, "autopick skew " + str(counts)):
			return false
	print("Opening autopicks ", counts)
	return true


func collect(g) -> bool:
	var p: Dictionary = g.s.f[0]
	for turn in card_count:
		if not draft(g, p):
			return false
		var pick := -1
		for id in p.hand:
			if not p.cards[id]:
				pick = id
				break
		if not expect(pick >= 0 and g.act(0, Game.PICK, pick, p.draft), "fresh choice " + str(turn)):
			return false
	if not expect(Deck.total(p.cards) == card_count and p.cards.count(1) == card_count, "collect the whole deck"):
		return false
	if not expect(g.act(0, Game.PIN, card_count - 1), "pin final id"):
		return false
	for i in 128:
		if not draft(g, p):
			return false
		if not expect(card_count - 1 in p.hand and g.act(0, Game.PICK, card_count - 1, p.draft), "pinned repeat"):
			return false
	return expect(Deck.total(p.cards) == card_count + 128 and p.cards[card_count - 1] == 129, "uncapped collection")


func force_sets(g) -> bool:
	# Test every possible pinned starting card, not just the first path.
	var p: Dictionary = g.s.f[0]
	for first in card_count:
		p.cards.fill(0)
		p.cards[first] = 1
		p.last = first
		p.pin = first
		var k := int(first / 3)
		for layer in 2:
			for step in 2:
				if not draft(g, p):
					return false
				var missing := -1
				for id in p.hand:
					if int(id / 3) == k and id != first and p.cards[id] == layer:
						missing = id
				if not expect(first in p.hand and missing >= 0, "pinned guidance " + str(first)):
					return false
				if not expect(g.act(0, Game.PICK, missing, p.draft), "take guided card"):
					return false
			if not expect(g.family(0, k) == layer + 1, "complete tied set"):
				return false
			if not draft(g, p) or not expect(g.act(0, Game.PICK, first, p.draft), "next layer"):
				return false
	return true


func effects(g) -> bool:
	var p: Dictionary = g.s.f[0]
	p.cards.fill(0)
	p.cards[24] = 2
	var base := Deck.effects(p.cards)
	if not expect(base.get("fort") == 2 and not base.has("growth"), "inactive synergy"):
		return false
	p.cards[3] = 1
	if not expect(Deck.effects(p.cards).get("growth") == 48, "two copies and a second path"):
		return false
	p.cards.fill(1)
	var once := Deck.effects(p.cards)
	p.cards.fill(2)
	var twice := Deck.effects(p.cards)
	for stat in once:
		if not expect(once[stat] > 0 and twice.get(stat) == once[stat] * 2, "stack " + stat):
			return false
	p.g = 0
	p.w = 0
	p.u = 0
	p.gold = 0
	p.move = 0
	p.cards.fill(0)
	p.cards[9] = 1
	g.s.t = 45
	Deck.on_tick(g, 0)
	if not expect(p.g == 0, "no harbor payout on land"):
		return false
	var home: int = g.capital(0)
	g.s.works.append({"kind": 4, "f": 0, "home": home, "pos": g.positions[home], "end": 20})
	Deck.on_tick(g, 0)
	if not expect(p.g == 3, "shipyard enables shellfish"):
		return false
	p.cards[9] = 2
	g.s.t = 90
	Deck.on_tick(g, 0)
	if not expect(p.g == 9, "second copy pays twice"):
		return false
	p.cards.fill(1)
	g.s.t = 180
	p.pin = 12
	Deck.on_pick(g, 0, p.pin)
	p.reports = [{"time": 180, "attacker": 0, "defender": 1, "won": true}]
	Deck.on_tick(g, 0)
	return expect(p.gold > 0 and p.w > 0 and p.move > 0 and p.u > 0, "triggered income")


# Exercise the command and the actual wallet, not just the text database.
# Each forecast lists independently which game events occurred in the fixture.
func payout(g, id: int, info: Array, n: int, event: String) -> bool:
	var s: Dictionary = g.s
	var p: Dictionary = s.f[0]
	var rich := event == "rich"
	var tags := [event]
	p.u = 4 if rich else 0
	p.g = 10 if rich else 0
	p.w = p.g
	p.gold = p.g
	p.move = 0
	p.carry.fill(0)
	p.reports = []
	s.t = 80
	s.jobs.clear()
	s.bridges.clear()
	s.works.clear()
	s.who[1] = 0
	s.who[2] = 0
	s.who[3] = 0 if rich else -1
	s.who[4] = 0 if rich else -1
	s.villages[1].born = 0
	var before := [p.g, p.w, p.gold, 0, p.u, 0]
	if event == "pick":
		p.hand = [id]
		p.pin = id if n > 1 else -1
		p.cards[id] -= 1
		tags.append_array(["draw", "new"] if n == 1 else ["draw", "repeat", "pin"])
		if info.size() == 4:
			tags.append("trio")
		if not expect(g.act(0, g.PICK, id, p.draft), "pick " + str(id)):
			return false
	else:
		match event:
			"poor", "rich":
				s.t = 90 if rich else 45
				tags.append_array(REGULAR)
				tags.append_array(["large", "season"] if rich else ["hunger", "low_wood", "small", "empty"])
				for kind in range(1, 12):
					s.works.append({"kind": kind, "f": 0, "home": 0, "pos": g.positions[0], "end": 20})
				g.freeze(1, 16, 1)
				before[5] = 1
			"work":
				s.works.append({"kind": 2, "f": 0, "home": 0, "pos": g.positions[0], "end": s.t})
			"city":
				s.villages[1].born = s.t
			"defend":
				s.jobs.append({"kind": g.ATTACK, "b": 1, "start": s.t - 1})
			"capture", "rout", "lost", "repel":
				var side := 0 if event in ["capture", "rout"] else 1
				p.reports = [{"time": s.t, "attacker": side, "defender": 1 - side, "won": event in ["capture", "lost"]}]
				tags.append("battle")
		Deck.on_tick(g, 0, int(event == "age"))
	if event == "pick":
		tags.append("take")
	var expected := before.duplicate()
	for rule in info:
		for trigger in tags:
			if rule.has(trigger):
				if trigger == "take" and rule != Deck._rule(id):
					continue
				for stat in rule[trigger]:
					var value: int = rule[trigger][stat] * (1 if trigger == "take" else n)
					expected[WALLET.find(stat)] += value
	expected[4] = mini(g.cap(0), expected[4])
	expected[5] = maxi(before[5], expected[5] - before[5])
	var ice := 0
	for road in s.bridges:
		if road.a == 1 and road.b == 16:
			ice = road.end - s.t
	var observed := [p.g, p.w, p.gold, p.move, p.u, ice]
	return expect(observed == expected, "%s #%d/%d want %s got %s" % [event, id, n, expected, observed])


func passives(g, rules: Array, n: int) -> bool:
	var p: Dictionary = g.s.f[0]
	var additives := {}
	var others := {}
	for rule in rules:
		for key in rule:
			if rule[key] is int:
				additives[key] = additives.get(key, 0) + rule[key] * n
			elif key.begins_with("with_"):
				var path := int(key.right(1))
				if not others.has(path):
					others[path] = {}
				for stat in rule[key]:
					others[path][stat] = others[path].get(stat, 0) + rule[key][stat] * n
	if not expect(Deck.effects(p.cards) == additives, "base modifiers " + str(rules)):
		return false
	for key in additives:
		if not expect(g.perk(0, key) == additives[key], "simulation " + key):
			return false
	for partner in others:
		var extra: int = partner * 3
		p.cards[extra] = 1
		var combo := Deck.effects(p.cards)
		p.cards[extra] = 0
		for key in others[partner]:
			var difference: int = combo.get(key, 0) - additives.get(key, 0) - Deck._rule(extra).get(key, 0)
			if not expect(difference == others[partner][key], "path bonus " + key):
				return false
	return true


func audit(g) -> bool:
	var p: Dictionary = g.s.f[0]
	for k in range(Deck.CLASSIC, set_count):
		for slot in 4:
			var id: int = k * 3 + mini(slot, 2)
			for n in [1, 2]:
				p.cards.fill(0)
				var rules := []
				if slot == 3:
					for j in 3:
						p.cards[k * 3 + j] = n
						rules.append(Deck._rule(k * 3 + j))
					rules.append(Deck._bonus_rule(k))
				else:
					p.cards[id] = n
					rules.append(Deck._rule(id))
				p.choices += 1
				if not passives(g, rules, n):
					return false
				for event in ["pick", "poor", "rich", "age", "work", "city", "defend", "capture", "rout", "lost", "repel"]:
					if not payout(g, id, rules, n, event):
						return false
	return true


func mixed(g) -> bool:
	var p: Dictionary = g.s.f[0]
	# Mint and Mirror. A pinned duplicate is both a pin and a repeat. The
	# repeated card is deliberately from a third path and has no pick gift.
	for k in [12, 29]:
		for j in 3:
			p.cards[3 * k + j] = 1
	p.pin = 9
	p.cards[p.pin] = 1
	p.choices = 7
	p.hand = [p.pin]
	p.g = 0
	p.w = 0
	p.gold = 0
	p.u = 0
	if not expect(g.act(0, Game.PICK, p.pin, p.draft), "pinned repeat"):
		return false
	if not expect([p.g, p.w, p.gold, p.u] == [2, 2, 5, 3], "both sets pay for both conditions"):
		return false
	# Glass and Aurora. Completing the first set activates its cross-path
	# passive immediately and pays both completed sets on that same choice.
	p.cards.fill(0)
	for k in [5, 56]:
		for j in 3:
			p.cards[3 * k + j] = 1
	p.cards[17] = 0
	p.pin = -1
	p.hand = [17]
	p.choices = 5
	p.u = 0
	if not expect(g.perk(0, "science") == 1 and g.act(0, Game.PICK, 17, p.draft), "complete glass"):
		return false
	return expect(g.perk(0, "science") == 3 and p.u == 3 and p.g == 5, "newly completed set activates")


func previews(g) -> bool:
	var p: Dictionary = g.s.f[0]
	var kinds := ["food", "wood", "gold"]
	var tested := 0
	for id in card_count:
		var take: Dictionary = Deck._rule(id).get("take", {})
		if not take.has("food") and not take.has("wood") and not take.has("gold"):
			continue
		tested += take.size() # Seven cards, one pays in two resources.
		for extra in [-10, 2, 26]:
			var limits: Vector3i = Game.Economy.capacity(g, 0)
			p.g = limits.x + extra
			p.w = limits.y + extra
			p.gold = limits.z + extra
			p.carry = [0, 937574, 0]
			p.civic = 0
			p.cards.fill(0)
			p.pin = -1
			if extra == 2:
				# The same packet includes a repeat, a pin and a draw.
				for source in [id, 36, 87, 88, 89]:
					p.cards[source] = 1
				p.pin = id
			p.choices = Deck.total(p.cards)
			p.hand = [id]
			var before: Dictionary = g.s.duplicate(true)
			var stock := Vector3i(p.g, p.w, p.gold)
			var receipt := Deck.payout(g, 0, id)
			if not expect(before == g.s and g.pick(0, id), "non-mutating payout " + str(id)):
				return false
			var delta := Vector3i(p.g, p.w, p.gold) - stock
			for i in 3:
				if not expect(receipt.resources.get(kinds[i], 0) == delta[i], "actual credit " + str(id)):
					return false
			if not expect(receipt.surplus == p.civic, "research overflow " + str(id)):
				return false
	if not expect(tested >= 8, "all immediate stock gifts"):
		return false
	# Compare the preview against the actual extra passives produced by a
	# first card of each path, including cross-set bonuses and stacked cards.
	for route in path_count:
		for i in card_count:
			p.cards[i] = 0 if Deck.path(i / 3) == route else 3
		var links: Dictionary = Deck.connections(p.cards).links
		if not expect(links.has(route) and links.size() == 1, "missing path " + str(route)):
			return false
		var before := Deck.effects(p.cards)
		var single: Array = p.cards.duplicate()
		single.fill(0)
		single[route * 3] = 1
		var own := Deck.effects(single)
		p.cards[route * 3] = 1
		var after := Deck.effects(p.cards)
		for key in after:
			var actual: int = after[key] - before.get(key, 0) - own.get(key, 0)
			if not expect(actual == links[route].stats.get(key, 0), "cross-link " + str(route) + " " + key):
				return false
		if not expect(Deck.connections(p.cards).links.is_empty(), "no repeat unlocks"):
			return false
	return true


func interruptions(g) -> bool:
	var p: Dictionary = g.s.f[0]
	p.g = 0
	p.w = 0
	p.cards[12] = 1 # A market grants food.
	p.cards[19] = 1 # Construction grants timber.
	p.choices = 2
	g.s.t = 45
	var market := {"kind": g.Works.MARKET, "f": 0, "home": -1, "pos": g.positions[0], "end": 45}
	g.s.works.append(market)
	Deck.on_tick(g, 0)
	if not expect(p.g == 0 and p.w == 0, "cut-off market grants neither construction nor income"):
		return false
	g.s.t = 90
	market.end = 90
	market.home = 0
	Deck.on_tick(g, 0)
	if not expect(p.g == 3 and p.w == 2, "supplied market grants both"):
		return false
	p.cards.fill(0)
	p.cards[151] = 1 # +1 gold for each land battle.
	p.choices += 1
	p.gold = 0
	g.s.t = 91
	for i in 8:
		g._remember(0, {"time": 91, "attacker": 0, "defender": 1, "won": bool(i % 2)})
	g._remember(0, {"time": 91, "cause": "truce"})
	Deck.on_tick(g, 0)
	if not expect(p.reports.size() == 6 and p.gold == 8, "eight battles, one cancellation, six visible reports"):
		return false
	g.tick([])
	return expect(g.outcomes(0).is_empty() and p.gold == 8, "do not pay old battles twice")


func field_test(g) -> bool:
	g.s.t = 60
	g.s.next = 9999
	var p: Dictionary = g.s.f[0]
	g.s.who[1] = 1
	var plot: Vector2 = g.Works.suggest(g, 0, 0, g.Works.MILL)
	var march: Dictionary = g.rate(0, 1, g.ATTACK)
	var mill: Dictionary = g.Works.quote(g, 0, g.Works.MILL, plot)
	if not expect(not march.err and not mill.err, "opening attack and mill must be legal"):
		return false
	# Even the smallest bonuses must be felt before the second copy.
	p.cards[29] = 1
	p.cards[38] = 1
	p.cards[171] = 1
	p.choices = 3
	if not expect(g.rate(0, 1, g.ATTACK).time < march.time, "march duration"):
		return false
	if not expect(g.Works.quote(g, 0, g.Works.MILL, plot).time < mill.time, "mill construction time"):
		return false
	var town: Dictionary = g.s.villages[0]
	var start: int = town.n
	for j in 10:
		town.gifts = [2, 2]
		g.Hearth._supply(g, 0, 0, town, 15 * (j + 1), false)
	if not expect(town.n == start + 6, "five regular residents and one from growth"):
		return false
	p.cards[34] = 5
	p.cards[11] = 9
	p.choices += 14
	var ship := {"p": g.positions[1], "trade": false, "hp": 12, "f": 0}
	g.s.fleet.append(ship)
	if not expect(g.fleet.strength(g, 0, 1) == 11, "one ship and five double-strength cards"):
		return false
	ship.trade = true
	var leg := {"partner": -1, "returning": false, "path": PackedVector2Array([ship.p, ship.p]), "next": 1}
	g.fleet._trade(g, ship, leg, {})
	return expect(ship.cargo == 10, "nine extra gold on a single-port voyage")


func situations(g) -> bool:
	var p: Dictionary = g.s.f[0]
	var s: Dictionary = g.s
	var partners := 0
	var others := 0
	var ice := Deck.CARDS.find("deck.card.floes_2")
	p.cards[ice] = 1
	p.last = ice
	p.choices = 1
	for i in 600:
		if not draft(g, p):
			return false
		for id in p.hand:
			if Deck.path(id / 3) == 0:
				continue
			if Deck.path(id / 3) == 3 or Deck._rule(id).has("with_0"):
				partners += 1
			else:
				others += 1
	if not expect(partners > 170 and others > 170, "compatible and exploratory offers"):
		return false
	p.cards.fill(0)
	for card in ["anchorage_1", "embassy_1", "weave_1", "outriders_1", "rally_1", "civic_1", "breakwater_2"]:
		p.cards[Deck.CARDS.find("deck.card." + card)] = 1
	p.choices = 7
	p.g = 0
	p.gold = 0
	p.w = 0
	p.u = g.cap(0)
	s.t = 45
	s.sides[2] = s.sides[0]
	s.claims.append({"f": 0, "start": 43, "end": 46})
	Deck.on_tick(g, 0)
	if not expect([p.g, p.gold, p.w] == [0, 8, 6], "capital, pact, patrol, 3 paths, peace, reserve"):
		return false
	s.sides[2] = 2
	s.who[1] = 0
	s.claims.clear()
	p.u = 1
	s.t = 90
	s.wars[g.edge(0, 1)] = [0, 1, 88]
	Deck.on_tick(g, 0)
	return expect([p.g, p.gold, p.w] == [3, 10, 6], "war and mixed paths only")


# Isolate card choices from elimination and terrain. A different council
# seed rotates all four personalities on the same opening bay.
func bot_drafts() -> bool:
	var paths := {}
	var sets := {}
	var builds := {}
	var players := 0
	var winter := 0
	var completed := 0
	for seed_id in 64:
		var g = Game.new(900 + seed_id)
		g.s.beacon = seed_id % 2 == 0
		g.planner._setup(g)
		for turn in 10:
			g.s.t = 45 + 90 * turn
			g.s.deal += 1
			for f in g.seats:
				g.draw(f)
				g.planner._draft(g, f, g.planner.styles[f])
		var style = preload("res://card_style.gd").new()
		var sea := {"model": g, "INKS": preload("res://heraldry.gd").PALETTE}
		for f in g.seats:
			var cards: Array = g.s.f[f].cards
			if not expect(Deck.total(cards) == 10, "bot missed a draft"):
				return false
			players += 1
			var look: Dictionary = style.look_for(sea, f)
			paths[look.theme] = paths.get(look.theme, 0) + 1
			builds[cards] = true
			winter += int(look.winter > 0)
			var found := false
			for k in set_count:
				if Deck.rank(cards, k):
					sets[k] = true
					found = true
			completed += int(found)
	print("Bot drafts ", players, ", distinct collections ", builds.size(), ", complete ", completed,
		", unique sets ", sets.size(), ", winter ", winter, ", themes ", paths)
	return expect(paths.size() == path_count and winter * 3 < players and completed * 2 > players
		and sets.size() > set_count / 2 and builds.size() * 2 > players, "diversity of bot choices")


func _init():
	var g = Game.new(7091)
	var ok := catalog(g) and openings(g) and collect(g) and force_sets(g) and effects(g)
	ok = ok and audit(Game.new(137)) and mixed(Game.new(712)) and previews(Game.new(912))
	ok = ok and situations(Game.new(91)) and interruptions(Game.new(74)) and field_test(Game.new(850))
	if "--bots" in OS.get_cmdline_user_args():
		ok = ok and bot_drafts()
	if ok and not failed:
		print("PASS deck ", card_count, " cards, ", set_count, " sets, ", path_count, " paths, two languages")
	quit(0 if ok and not failed else 1)
