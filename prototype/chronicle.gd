extends RefCounted
## Advancement is counted in a continuously growing sequence of eras. No
## era removes access to a previous technology or changes the player's deck.
const L = preload("res://i18n/catalog.gd")
const NAMES := ["clans", "guilds", "towers", "sails", "scholars", "foundries", "voyages", "stars"]
const SKILLS := ["supply", "attack", "defense"]
const BASE_RESEARCH := 2
const SURPLUS_UNIT := 8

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
static func research(g, f: int) -> Dictionary:
	var towns := maxi(0, g._network(f).towns.size() - 1)
	var urban := floori(sqrt(towns))
	var academies: int = g.Works.count(g, f, g.Works.ACADEMY)
	var cards: int = g.perk(f, "science")
	var surplus := floori(sqrt(float(g.s.f[f].civic) / SURPLUS_UNIT))
	var steady := BASE_RESEARCH + urban + academies + cards
	return {
		"towns": towns, "target": (urban + 1) * (urban + 1),
		"urban": urban, "academies": academies, "cards": cards,
		"surplus": surplus, "steady": steady, "gain": steady + surplus
	}


static func rate(g, f: int) -> int:
	return research(g, f).gain


static func forecast(g, f: int) -> Dictionary:
	var p: Dictionary = g.s.f[f]
	var info := research(g, f)
	# The first collection consumes the known surplus once. Estimate later
	# collections at today's steady rate, without inventing future deliveries.
	var remaining := maxi(0, threshold(p.era) - p.tech - info.gain)
	var later := int((remaining + info.steady - 1) / info.steady)
	info.next_in = g.INCOME - g.s.t % g.INCOME
	info.eta = info.next_in + later * g.INCOME
	return info


static func advance(g, f: int):
	var p: Dictionary = g.s.f[f]
	p.tech += rate(g, f)
	p.civic %= SURPLUS_UNIT
	while p.tech >= threshold(p.era):
		p.tech -= threshold(p.era)
		p.era += 1


static func cost(p: Dictionary, branch: int) -> int:
	var level: int = p.skills[branch]
	return 6 + 5 * level + level * level + int((p.skills[0] + p.skills[1] + p.skills[2]) / 3)


## Compare the same army before and after training. A fixed land party
## keeps naval support, siege equipment and automatic squad counts out of
## the example. Orders already under way keep their original strength.
static func training(g, f: int, branch: int) -> Dictionary:
	var p: Dictionary = g.s.f[f]
	var price := cost(p, branch)
	var after := {"skills": p.skills.duplicate(), "era": p.era}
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
	if branch < 0 or branch >= SKILLS.size() or g.s.winner >= 0 or not g.alive(f):
		return false
	var p: Dictionary = g.s.f[f]
	var price := cost(p, branch)
	if p.gold < price:
		return false
	p.gold -= price
	p.skills[branch] += 1
	return true


static func perk(p: Dictionary, key: String) -> int:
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
