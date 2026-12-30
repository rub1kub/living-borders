extends RefCounted
## Advancement is counted in a continuously growing sequence of eras. No
## era removes access to a previous technology or changes the player's deck.
const L = preload("res://i18n/catalog.gd")
const NAMES := ["clans", "guilds", "towers", "sails", "scholars", "foundries", "voyages", "stars"]
const SKILLS := ["supply", "attack", "defense"]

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


static func rate(g, f: int) -> int:
	var p: Dictionary = g.s.f[f]
	var towns: int = g._network(f).towns.size()
	# No fixed cap on science. Cities share discoveries, with diminishing
	# returns so a four-city nation can compete with a larger empire.
	var urban := floori(sqrt(maxi(0, towns - 1)))
	return 2 + urban + g.Works.count(g, f, 9) + g.perk(f, "science") + floori(sqrt(p.civic / 8.))


static func advance(g, f: int):
	var p: Dictionary = g.s.f[f]
	p.tech += rate(g, f)
	p.civic %= 8
	while p.tech >= threshold(p.era):
		p.tech -= threshold(p.era)
		p.era += 1


static func cost(p: Dictionary, branch: int) -> int:
	var level: int = p.skills[branch]
	return 6 + 5 * level + level * level + int((p.skills[0] + p.skills[1] + p.skills[2]) / 3)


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
