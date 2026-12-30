extends RefCounted
## Advancement is counted in a continuously growing sequence of eras. No
## era removes access to a previous technology or changes the player's deck.
const L = preload("res://i18n/catalog.gd")
const NAMES := ["clans", "guilds", "towers", "sails", "scholars", "foundries", "voyages", "stars"]
const SKILLS := ["supply", "attack", "defense"]
const BASE_RESEARCH := 2
const SURPLUS_UNIT := 8
const W = preload("res://works.gd")
# IDs 0–15 are permanent upgrades, including upgrades to existing sites.
# The third option in each era has its own rule, IDs 16–23. Keep save
# and snapshot IDs separate from the number of buttons in a command.
const OPTIONS := 3
enum { BARTER = 16, WATCH, CONVOYS, EXCHANGE, SHIFTS, SURVEY, APPRENTICES, RELIEF }
const SITES := [
	W.MILL, W.STORE, W.FORT, W.BARRACKS, W.HARBOR, W.SHIPYARD, W.ACADEMY, W.MARKET,
	W.BATTERY, W.MINE, W.GRANARY, 0, 0, 0, 0, 0
]
const EFFECTS := [
	"milling", "lumber", "fort", "bunks", "trade", "navy", "scholar", "exchange",
	"redoubt", "mine", "grain", "recruit", "build", "speed", "attack", "supply"
]
const AMOUNTS := [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 25, 20, 1, 2]


static func pending(p: Dictionary) -> int:
	# A host from an earlier release only has the three paid skills.
	return maxi(0, p.era - p.charters.size()) if p.has("charters") else 0


static func first_option(era: int) -> int:
	return ((era - 1) % NAMES.size()) * 2


static func charter(era: int, side: int) -> int:
	return first_option(era) + side if side < 2 else BARTER + (era - 1) % NAMES.size()


static func command(era: int, option: int) -> int:
	# Encode the exact transition. A duplicate click or late packet cannot
	# choose a branch for the following era, even with several pending.
	return SKILLS.size() + OPTIONS * (era - 1) + option


static func available(p: Dictionary, id: int) -> bool:
	if id < SKILLS.size():
		return id >= 0
	return pending(p) > 0 and (id - SKILLS.size()) / OPTIONS == p.charters.size()


static func valid(p: Dictionary) -> bool:
	if not p.has("charters"):
		return true
	if not p.charters is PackedByteArray or not p.get("era") is int or p.charters.size() > p.era:
		return false
	for i in p.charters.size():
		var id: int = p.charters[i]
		if id != charter(i + 1, 2) and (id >= BARTER or id / 2 != i % NAMES.size()):
			return false
	return true


static func rank(p: Dictionary, option: int) -> int:
	return p.charters.count(option) if p.has("charters") else 0


static func auto_charter(g, f: int):
	var p: Dictionary = g.s.f[f]
	while pending(p):
		var era: int = p.charters.size() + 1
		var first := first_option(era)
		var left := W.count(g, f, SITES[first]) if SITES[first] else 0
		var right := W.count(g, f, SITES[first + 1]) if SITES[first + 1] else 0
		var option := int(right > left)
		# Prefer a rule that helps the country now. Otherwise keep investing
		# in existing buildings. Tie-breaking never advances the deck RNG.
		if _useful(g, f, p, charter(era, 2)):
			option = 2
		elif left == right:
			option = posmod(hash(Vector3i(g.map_data.seed, f, era)), 2)
		if not upgrade(g, f, command(era, option)):
			break


static func _useful(g, f: int, p: Dictionary, rule: int, at: int = -1) -> bool:
	if at < 0:
		at = g.s.t
	match rule:
		BARTER:
			return p.g < 6 and p.w >= 15
		WATCH:
			if p.u < g.cap(f, at, p):
				for job in g.s.jobs:
					if job.kind == g.ATTACK and g.s.who[job.b] == f and (at == g.s.t or job.end > at):
						return true
		CONVOYS:
			for ship in g.s.fleet:
				if ship.f == f and ship.trade and ship.pay >= 3 and ship.paid_on > at - g.INCOME:
					return true
		EXCHANGE:
			if g.treaties.support(g, f):
				return true
			if g.s.teams:
				for other in g.seats:
					if f != other and g.alive(other) and g.allied(f, other):
						return true
		SHIFTS:
			for line in p.production:
				if line.quantity and line.end > g.s.t:
					return true
		SURVEY:
			var biomes := {}
			for town in g._network(f).towns:
				biomes[g.biome(town)] = true
				if biomes.size() >= 3:
					return true
		APPRENTICES:
			return p.skills.max() > p.skills.min()
		RELIEF:
			return g._network(f).towns.size() == 1
	return false


# Apply charter effects only to the supplied wallet and its production lines.
static func _harvest(g, f: int, p: Dictionary, at: int, limits: Vector3i) -> int:
	var trades := 0
	var barter := rank(p, BARTER)
	for step in barter:
		if not _useful(g, f, p, BARTER):
			break
		p.w -= 3
		p.g += 2
		trades += 1
	var watchers := rank(p, WATCH)
	if watchers and _useful(g, f, p, WATCH, at):
		p.u = mini(g.cap(f, at, p), p.u + watchers)
	var convoys := rank(p, CONVOYS)
	if convoys and _useful(g, f, p, CONVOYS, at):
		g.Economy.deposit(p, limits, 0, 2 * convoys)
	var shifts := rank(p, SHIFTS)
	if shifts:
		for line in p.production:
			if line.quantity and line.end > at:
				line.end = maxi(at, line.end - 5 * shifts)
	var surveys := rank(p, SURVEY)
	if surveys and at % 90 == 0 and _useful(g, f, p, SURVEY):
		p.move += surveys
	var relief := rank(p, RELIEF)
	if relief and _useful(g, f, p, RELIEF):
		g.Economy.deposit(p, limits, 2 * relief, 2 * relief)
	return trades


static func title(era: int) -> String:
	var number: int = 1 + era / NAMES.size()
	var title_key: String = NAMES[era % NAMES.size()]
	var name := L.t("era." + title_key)
	return name if number == 1 else L.t("era.cycle") % [name, number]


static func threshold(era: int) -> int:
	return 16 + era * 9 + era * era * 2


static func progress(g, f: int) -> float:
	var p: Dictionary = g.s.f[f]
	return clampf(float(p.tech) / threshold(p.era), 0., 1.)


## Snapshot of the same research sources used on the next collection.
## The capital already contributes the base amount, so exclude it from
## both the linked-town counter and the target displayed to the player.
static func research(g, f: int, at: int = -1) -> Dictionary:
	var towns := maxi(0, g._network(f).towns.size() - 1)
	var urban := floori(sqrt(towns))
	var academies: int = g.Works.count(g, f, g.Works.ACADEMY, at) * (1 + g.perk(f, "scholar"))
	var cards: int = g.perk(f, "science")
	var surplus := floori(sqrt(float(g.s.f[f].civic) / SURPLUS_UNIT))
	var treaties := 2 * rank(g.s.f[f], EXCHANGE)
	if treaties and not _useful(g, f, g.s.f[f], EXCHANGE):
		treaties = 0
	var steady := BASE_RESEARCH + urban + academies + cards + treaties
	return {
		"towns": towns, "target": (urban + 1) * (urban + 1),
		"urban": urban, "academies": academies, "cards": cards, "treaties": treaties,
		"surplus": surplus, "steady": steady, "gain": steady + surplus
	}


static func rate(g, f: int) -> int:
	return research(g, f).gain


static func forecast(g, f: int) -> Dictionary:
	var p: Dictionary = g.s.f[f]
	var due: int = g.INCOME - g.s.t % g.INCOME
	var info := research(g, f, g.s.t + due)
	# The first collection consumes the known surplus once. Estimate later
	# collections at today's steady rate, without inventing future deliveries.
	var remaining := maxi(0, threshold(p.era) - p.tech - info.gain)
	var later := int((remaining + info.steady - 1) / info.steady)
	info.next_in = due
	info.eta = info.next_in + later * g.INCOME
	return info


static func advance(g, f: int):
	collect(g, f, g.s.f[f], g.s.t, g.Economy.capacity(g, f))


static func collect(g, f: int, p: Dictionary, at: int, limits: Vector3i) -> int:
	var trades := 0
	p.tech += research(g, f, at).gain
	p.civic %= SURPLUS_UNIT
	if p.has("charters") and not p.charters.is_empty():
		trades = _harvest(g, f, p, at, limits)
	while p.tech >= threshold(p.era):
		p.tech -= threshold(p.era)
		p.era += 1
	return trades


static func cost(p: Dictionary, branch: int) -> int:
	var level: int = p.skills[branch]
	var price := 6 + 5 * level + level * level + int((p.skills[0] + p.skills[1] + p.skills[2]) / 3)
	var lessons := rank(p, APPRENTICES)
	if lessons and level < p.skills.max():
		price = maxi(1, ceili(price * pow(.75, lessons)))
	return price


## Compare the same army before and after training. A fixed land party
## keeps naval support, siege equipment and automatic squad counts out of
## the example. Orders already under way keep their original strength.
static func training(g, f: int, branch: int) -> Dictionary:
	var p: Dictionary = g.s.f[f]
	var price := cost(p, branch)
	var after := p.duplicate()
	after.skills = p.skills.duplicate()
	after.skills[branch] += 1
	var key: String = SKILLS[branch]
	var change := perk(after, key) - perk(p, key)
	var preview := {
		"price": price, "shortfall": maxi(0, price - p.gold),
		"available": g.s.winner < 0 and g.alive(f)
	}
	match branch:
		0:
			preview.before = g.cap(f)
			preview.recruits = g.recruits(f)
			preview.next_recruits = preview.recruits + perk(after, "recruit") - perk(p, "recruit")
		1:
			preview.before = 3 + g.perk(f, "attack") + g.family(f, 2)
		2:
			preview.before = g.defence(g.capital(f))
	preview.after = preview.before + change
	return preview


static func upgrade(g, f: int, branch: int) -> bool:
	if g.s.winner >= 0 or not g.alive(f):
		return false
	var p: Dictionary = g.s.f[f]
	if not available(p, branch):
		return false
	if branch >= SKILLS.size():
		p.charters.append(charter(p.charters.size() + 1, (branch - SKILLS.size()) % OPTIONS))
		return true
	var price := cost(p, branch)
	if p.gold < price:
		return false
	p.gold -= price
	p.skills[branch] += 1
	return true


static func perk(p: Dictionary, key: String) -> int:
	var base := _base(p, key)
	if not p.has("charters") or p.charters.is_empty():
		return base
	var id := EFFECTS.find(key)
	return base + rank(p, id) * AMOUNTS[id] if id >= 0 else base


static func _base(p: Dictionary, key: String) -> int:
	var era: int = p.era
	var cycles: int = era / NAMES.size()
	var phase: int = era % NAMES.size()
	match key:
		"supply": return p.skills[0] * 2 + cycles + int(phase >= 1)
		"recruit": return p.skills[0] / 2
		"fort": return cycles + int(phase >= 2)
		"trade": return cycles + int(phase >= 3)
		"gold": return cycles + int(phase >= 4)
		"siege": return cycles + int(phase >= 5)
		"navy": return cycles + int(phase >= 6)
		"attack": return p.skills[1] + cycles + int(phase >= 7)
		"defense": return p.skills[2] + cycles
	return 0
