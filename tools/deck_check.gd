extends SceneTree
## godot --headless --path prototype --script ../tools/deck_check.gd -- --silent
const Game = preload("res://game.gd")
const Deck = preload("res://deck.gd")
const L = preload("res://i18n/catalog.gd")
const REGULAR := [
	"mill", "store", "walled", "harbor", "pit", "market", "barracks",
	"battery", "academy", "granary", "field", "forest", "bridge"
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
	if not expect(card_count >= 216 and card_count == 3 * set_count and set_count == Deck.BONUSES.size(), "catalog shape"):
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
		Deck.on_tick(g, 0)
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
				for event in ["pick", "poor", "rich", "work", "city", "defend", "capture", "rout", "lost", "repel"]:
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


func _init():
	var g = Game.new(7091)
	var ok := catalog(g) and openings(g) and collect(g) and force_sets(g) and effects(g)
	ok = ok and audit(Game.new(137)) and mixed(Game.new(712))
	ok = ok and interruptions(Game.new(74)) and field_test(Game.new(850))
	if ok and not failed:
		print("PASS deck ", card_count, " cards, ", set_count, " sets, ", path_count, " paths, two languages")
	quit(0 if ok and not failed else 1)
