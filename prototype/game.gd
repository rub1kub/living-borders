extends RefCounted
const L = preload("res://i18n/catalog.gd")
const Places = preload("res://i18n/places.gd")
## Authoritative match state. No scene references, graphics, or wall clock.
const World = preload("res://maps/world.gd")
var map_data
var seats: int
const Hearth = preload("res://hearth.gd")
const Plots = preload("res://plots.gd")
const Works = preload("res://works.gd")
var land_planner = preload("res://bot_land.gd").new()
# The map in the atlas is a reusable template. The positions in play belong to this match.
var positions: Array
var new_roads: Array = []
var new_ferries := {}
var plot_revision := 0
var frontier = preload("res://frontier.gd").new()
const FREE_FOR_ALL := 0
const TWO_TEAMS := 1
const COOP := 2
const SETTLE = 0
const BUILD = 1
const ATTACK = 2
const SIEGE := 3  # Attack option alongside the three ordinary march sizes.
const PICK = 3
const PIN = 4
const TREATY = 9
const GUARD = 5
const MOVE = 6
const FIELD_BONUS = 1
const MILITIA = 8
const BEACON = 20
const OPEN = 210
const HOLD = 60
const CUMULATIVE = OPEN + 120
var open_at: int
var cumulative_at: int
const FIRST = 15
const INTERVAL = 35
const NAMES = [
	"places.linden_bay",
	"places.spruce_point",
	"places.springfield",
	"places.sandspit",
	"places.willowbank",
	"places.windwood",
	"places.north_hollow",
	"places.high_noon",
	"places.mossy_shore",
	"places.clover_meadow",
	"places.crimson_hill",
	"places.lowlands",
	"places.woodlands",
	"places.storm_petrel",
	"places.granary",
	"places.quiet_haven",
	"places.whitewood",
	"places.golden_fields",
	"places.swiftwater",
	"places.foxfield",
	"hud.beacon",
	"places.alderford",
	"places.bear_creek",
	"places.brightwater",
	"places.old_ferry",
	"places.pine_ridge",
	"places.silver_springs",
	"places.ravenscar",
	"places.red_clay",
	"places.heathland",
	"places.eastmarch",
	"places.ashgrove",
	"places.sunmeadow",
	"places.blackwater",
	"places.eagle_peak",
	"places.rowanvale",
	"places.springbrook",
	"places.flaxfield",
	"places.heronford",
	"places.narrow_pass",
	"places.amber_vale",
	"places.oakheart",
	"places.blue_lake",
	"places.westgate",
	"places.white_cliffs",
	"places.hearthstone",
	"places.clearwater",
	"places.willowmere",
	"places.brookside",
	"places.iron_hill",
	"places.reedbank",
	"places.stag_hollow",
	"places.fairwind",
	"places.old_mill",
	"places.birchwood",
	"places.hillcrest",
	"places.evening_star",
	"places.maplewood",
	"places.seven_hills",
	"places.cranefield",
	"places.dawnwatch"
]
const CARDS = [
	"cards.white_trail",
	"cards.shore_ice",
	"cards.ice_drift",
	"cards.sacks_of_seed",
	"cards.forest_post",
	"cards.dense_thicket",
	"cards.assembly_bell",
	"cards.wandering_city",
	"cards.golden_roofs"
]
const FAMILIES = ["suits.winter", "suits.groves", "suits.assembly"]
const BONUSES = ["rules.winter_road", "rules.the_forest_wakes", "rules.call_to_arms"]
const KINDS = ["", "rules.mill", "rules.storehouse", "rules.outpost"]
const CROPS = World.Rules.CROPS
const BOT_DELAY = 14
const INCOME = 15
var s: Dictionary
var rng = RandomNumberGenerator.new()
var adj = []
var timers = []
var _owners := []
var _networks := {}
var planner = preload("res://bots.gd").new()
var treaties = preload("res://treaties.gd").new()


static func opening_time(size_scale: int) -> int:
	return OPEN + (240 if size_scale > 6 else 120 if size_scale > 3 else 0)


static func cumulative_time(size_scale: int) -> int:
	return opening_time(size_scale) + (CUMULATIVE - OPEN)


func _init(seed_value = 0, world = null):
	map_data = world if world != null else World.new()
	seats = map_data.capitals.size()
	positions = map_data.sites.duplicate()
	# Larger layouts need more road links before armies can reach the centre.
	open_at = opening_time(map_data.scale)
	cumulative_at = cumulative_time(map_data.scale)
	if seed_value:
		rng.seed = seed_value
	else:
		rng.randomize()
	s = {
		"t": 0,
		"who": [],
		"plots": {},
		"works": [],
		"beacon": true,
		"teams": false,
		"team_mode": FREE_FOR_ALL,
		"sides": range(seats),
		"names": [],
		"defeats": {},
		"build": [],
		"f": [],
		"jobs": [],
		"bridges": [],
		"winner": -1,
		"reason": "",
		"next": FIRST,
		"deal": 0,
		"held": 0,
		"totals": [],
		"truce": {},
		"offers": {},
		"log": []
	}
	for i in map_data.sites.size():
		adj.append([])
		s.who.append(-1)
		s.build.append(0)
	for f in seats:
		s.names.append("")
		s.who[capital(f)] = f
		s.totals.append(0)
	Hearth.setup(s, BEACON)
	for e in map_data.edges:
		adj[e[0]].append(e[1])
		adj[e[1]].append(e[0])
	for f in seats:
		s.f.append(
			{
				"w": 9,
				"g": 9,
				"u": 3,
				"cards": [0, 0, 0, 0, 0, 0, 0, 0, 0],
				"hand": [],
				"pin": -1,
				"auto": -1,
				"last": -1,
				"move": 0,
				"guard": true,
				"reports": [],
				"settled": false,
				"draft": 0
			}
		)
		s.f[f].harvest = [0, 0]
		timers.append(rng.randi_range(6, 12))
	frontier.setup(self)
	treaties.setup(self)


func claim(f, points: PackedVector2Array):
	if not alive(f):
		return false
	return frontier.order(self, f, points)


func capital(f: int) -> int:
	return map_data.capitals[f] if f >= 0 and f < seats else -1


func alive(f):
	var home := capital(f)
	return home >= 0 and s.who[home] == f


func set_teams(mode: int, players: int) -> bool:
	if s.t > 0 or mode < FREE_FOR_ALL or mode > COOP or players < 1 or players > seats:
		return false
	if mode == COOP and (players >= seats or players < 2):
		return false
	s.teams = mode != FREE_FOR_ALL
	s.team_mode = mode
	for f in seats:
		s.sides[f] = (f % 2 if mode == TWO_TEAMS else int(f >= players)) if s.teams else f
	return true


func allied(f: int, o: int) -> bool:
	return f >= 0 and o >= 0 and f < seats and o < seats and s.sides[f] == s.sides[o]


func won(f: int) -> bool:
	return s.winner >= 0 and allied(f, s.winner)


func side_alive(f: int) -> int:
	var count := 0
	for seat in seats:
		if allied(f, seat) and alive(seat):
			count += 1
	return count


func surviving_side() -> int:
	var survivor := -1
	for f in seats:
		if not alive(f):
			continue
		if survivor < 0:
			survivor = f
		elif not allied(survivor, f):
			return -1
	return survivor


func title(i):
	return L.t(NAMES[i]) if i < NAMES.size() else Places.title(i)


static func clean_name(value: String) -> String:
	var clean := ""
	for index in mini(value.length(), 128):
		var ch := value.unicode_at(index)
		if ch < 32 or (ch >= 127 and ch <= 159) or ch in [0xad, 0x61c, 0xfeff]:
			continue
		if (ch >= 0x200b and ch <= 0x200f) or (ch >= 0x2028 and ch <= 0x202e) or (ch >= 0x2060 and ch <= 0x206f):
			continue
		clean += value[index]
	return clean.strip_edges().left(16).strip_edges()


func set_nick(f: int, value: String):
	if f >= 0 and f < seats:
		s.names[f] = clean_name(value)


func country(f: int) -> String:
	if f < 0 or f >= seats:
		return ""
	if s.names[f] == "":
		return title(capital(f))
	if s.names.count(s.names[f]) > 1:
		return s.names[f] + " #" + str(f + 1)
	return s.names[f]


func plot(f: int, point: Vector2, from: int = -1) -> Dictionary:
	return Plots.quote(self, f, point, from)


func found(f: int, point: Vector2, from: int = -1) -> bool:
	return Plots.commit(self, f, point, from)


func work(f: int, kind: int, point: Vector2) -> bool:
	return Works.commit(self, f, kind, point)


func apply_plots():
	Plots.rebuild(self)
	for bridge in s.bridges.duplicate():
		if bridge.b not in adj[bridge.a]:
			s.bridges.erase(bridge)
	plot_revision += 1
	_networks.clear()


func is_crop(i: int) -> bool:
	if s.plots.has(i):
		return frontier.yields[frontier.grid.index_of(positions[i])] == 0
	if i <= BEACON:
		return i in CROPS
	# New villages produce the same resource as the ground at their centre.
	return frontier.yields[frontier.grid.index_of(positions[i])] == 0


func count(f):
	return s.who.count(f) - int(s.who[BEACON] == f)


func countries():
	var n = 0
	for f in seats:
		n += int(s.who[map_data.capitals[f]] == f)
	return n


func note(key, sites = []):
	s.log.push_front([s.t, key, sites])
	if s.log.size() > 8:
		s.log.pop_back()


func event_text(event):
	var template = L.t(event[1])
	if event[2].is_empty():
		return template
	var args = {}
	for i in event[2].size():
		var site = event[2][i]
		var f = map_data.capitals.find(site)
		var nation = event[1] in ["event.truce", "event.bot", "event.beacon_taken", "event.fallen"]
		args[str(i)] = country(f) if f >= 0 and (nation or (event[1] == "event.captured" and i == 1)) else title(site)
	return template.format(args)


func edge(a, b):
	return World.edge(a, b)


# Neither a network snapshot nor a direct edit of s.who necessarily advances
# the clock. Compare values to a private copy, even within the same tick.
func _network(f):
	if _owners != s.who:
		_owners = s.who.duplicate()
		_networks.clear()
	if _networks.has(f):
		return _networks[f]
	var found = []
	var nearby = []
	var linked := PackedByteArray()
	var seen := PackedByteArray()
	linked.resize(adj.size())
	seen.resize(adj.size())
	if alive(f):
		var home := capital(f)
		found.append(home)
		linked[home] = 1
	var j = 0
	while j < found.size():
		for i in adj[found[j]]:
			if not seen[i]:
				seen[i] = 1
				nearby.append(i)
			if _owners[i] == f and not linked[i] and i != BEACON:
				linked[i] = 1
				found.append(i)
		j += 1
	_networks[f] = {"towns": found, "nearby": nearby, "linked": linked}
	return _networks[f]


func connected(f):
	return _network(f).towns.duplicate()


func reach(f):
	return _network(f).nearby.duplicate()


func cross(a, b):
	if not s.plots.is_empty() and (s.plots.has(a) or s.plots.has(b)):
		return new_ferries.has(edge(a, b))
	if not map_data.classic:
		return map_data.waterways.has(edge(a, b))
	return int(a / 5) != int(b / 5)


func iced(a, b):
	for h in s.bridges:
		if edge(h.a, h.b) == edge(a, b):
			return true
	return false


func family(f, k):
	var c = s.f[f].cards
	return mini(c[k * 3], mini(c[k * 3 + 1], c[k * 3 + 2]))


func desc(id, n):
	match id:
		0:
			return L.t("rules.after_you_cross_the_ice_road") % (15 * (n + 1))
		1:
			return L.t("rules.new_villages_freeze_nearby_straits_for") % (20 * n)
		2:
			return L.t("rules.strength_when_attacking_across_a_strait") % n
		3:
			return L.t("rules.each_village_in_the_fields_yields") % (FIELD_BONUS * n)
		4:
			return L.t("rules.each_forest_village_yields_wood_every") % n
		5:
			return L.t("rules.forest_villages_gain_defense") % n
		6:
			return L.t("rules.free_squads_every_30_s") % n
		7:
			return L.t("rules.move_villages_to_adjacent_vacant_land") % n
		8:
			return L.t("rules.each_special_building_yields_food_and") % n
	return ""


func bonus(k, n):
	return (
		[
			L.t("rules.free_crossings_and_strength_on_water"),
			L.t("rules.every_village_yields_food_and_wood"),
			L.t("rules.all_attacks_gain_strength")
		][k]
		% n
	)


func upgrade(f, id):
	var card = s.f[f].cards
	var k = int(id / 3)
	var m = family(f, k)
	for j in range(k * 3, k * 3 + 3):
		if j != id and card[j] <= m:
			return false
	return card[id] == m


func rand_from(a):
	return a[rng.randi_range(0, a.size() - 1)]


func draw(f):
	var p = s.f[f]
	var hand = []
	var taken = []
	var fresh = []
	for i in 9:
		if p.cards[i] > 0:
			taken.append(i)
		else:
			fresh.append(i)
	if taken.is_empty():
		for k in 3:
			hand.append(k * 3 + rng.randi_range(0, 2))
	else:
		hand.append(p.pin if p.pin >= 0 and p.pin in taken else rand_from(taken))
		var best = -1
		var rank = 0
		for i in fresh:
			var k = int(i / 3)
			var value = 0
			for j in range(k * 3, k * 3 + 3):
				value += int(j in taken) * 2
			if p.last >= 0 and int(p.last / 3) == k:
				value += 1
			if value > rank:
				rank = value
				best = i
		if best >= 0 and s.deal % 2 == 0:
			hand.append(best)
			fresh.erase(best)
		while hand.size() < 3:
			var opts = []
			for j in fresh if fresh.size() > 0 else taken:
				if j not in hand:
					opts.append(j)
			var choice = rand_from(opts)
			if hand.size() == 2 and fresh.size() > 0:
				var others = []
				for j in opts:
					if int(j / 3) != int(hand[1] / 3):
						others.append(j)
				if others:
					choice = rand_from(others)
			if fresh.is_empty():
				for j in opts:
					if upgrade(f, j):
						choice = j
						break
			hand.append(choice)
			fresh.erase(choice)
	p.hand = hand
	p.auto = hand[0]
	for j in hand:
		if p.cards[j] == 0:
			p.auto = j
			break
	if s.deal % 2 == 0:
		p.auto = hand[1]
	for j in hand:
		if upgrade(f, j):
			p.auto = j
			break
	p.draft = s.deal


func pick(f, id):
	var p = s.f[f]
	if id not in p.hand:
		return false
	var mobilize: bool = id >= 6 and upgrade(f, id)
	if not p.cards[id]:
		p.last = id
	p.cards[id] += 1
	if mobilize:
		# Completing another whole set is another call to arms. Never
		# reduce a reserve made temporarily oversized by loss of supply.
		p.u = maxi(p.u, cap(f))
	if id == 7:
		p.move += 1
	p.hand = []
	p.auto = -1
	return true


func income(f):
	var p = s.f[f]
	var v = [2, 2]
	for k in 2:
		v[k] += floori(float(p.harvest[k] + s.area[f][k]) / frontier.harvest_threshold)
	for i in _network(f).towns:
		if i != capital(f):
			if is_crop(i):
				v[0] += 2 + FIELD_BONUS * p.cards[3]
			else:
				v[1] += 2 + p.cards[4]
			for j in 2:
				v[j] += family(f, 1)
		if s.build[i]:
			for j in 2:
				v[j] += p.cards[8]
		if s.build[i] in [Works.MILL, Works.STORE]:
			v[s.build[i] - 1] += 1 if s.villages[i].get("auto_build", 0) else 3
	Works.production(self, f, v)
	return v


func cap(f):
	return 5 + _network(f).towns.size()


func _defence(i: int, fort: int, militia: bool) -> int:
	var extra := 2 if militia else 0
	if i == BEACON:
		return 3 + extra
	var f = s.who[i]
	if f < 0:
		return 0
	var v = 4 if i == capital(f) else 1
	if _network(f).linked[i]:
		v += 1
	if s.build[i] == 3:
		v += 2
	v += fort
	if not is_crop(i) and i != capital(f):
		v += s.f[f].cards[5]
	return v + extra


func defence(i: int) -> int:
	return _defence(i, Works.fort_bonus(self, i), job_at(i).get("militia", false))


## Public preview and final resolution. Only count reinforcements already
## ordered. The opponent's reserve and standing order are private in PvP.
func forecast(i: int, power: int, end_at: int) -> Dictionary:
	var raised: bool = job_at(i).get("militia", false)
	var fort := Works.fort_bonus(self, i, end_at)
	var resistance := _defence(i, fort, raised)
	var gap := power - resistance
	return {
		"defence": resistance,
		"gap": gap,
		"wins": gap > 0,
		"militia": s.who[i] >= 0 and not raised and gap > 0 and gap <= 2,
		"fort_due": fort > 0 and end_at > s.t and fort > Works.fort_bonus(self, i)
	}


func job_at(i):
	for job in s.jobs:
		if job.b == i or (job.kind == MOVE and job.a == i):
			return job
	return {}


func route(f, i):
	var best = -1
	var bestscore = -999
	var linked: PackedByteArray = _network(f).linked
	for a in adj[i]:
		if not linked[a]:
			continue
		var score = 10 if not cross(a, i) else 5 if iced(a, i) else 0
		if score > bestscore:
			best = a
			bestscore = score
	return best


func peace(f, o):
	return allied(f, o) or s.truce.get(edge(f, o), 0) > s.t


func rate(f, i, kind, opt = 0):
	var a = route(f, i) if kind in [SETTLE, ATTACK] else -1
	var p = s.f[f]
	var owner = s.who[i]
	var res = {"a": a, "time": 0, "g": 0, "w": 0, "u": 0, "err": "", "power": 0}
	if i == BEACON and not s.beacon:
		res.err = L.t("rules.unavailable")
		return res
	if kind == MILITIA:
		var job = job_at(i)
		res.a = i
		res.u = 2
		if owner != f or job.get("kind", -1) != ATTACK or job.f == f:
			res.err = L.t("rules.no_attack_in_progress")
		elif job.get("militia", false):
			res.err = L.t("rules.militia_already_raised")
		elif p.u < 2:
			res.err = L.t("rules.need_2_free_squads")
		else:
			# Validate again on the host. A fort order or lost supply line
			# may have changed the outcome since the client pressed Rally.
			var battle := forecast(i, job.power, job.end)
			if not battle.wins:
				res.err = L.t("battle.holding")
			elif not battle.militia:
				res.err = L.t("battle.short") % [job.power, battle.defence + 2]
		return res
	if kind == BUILD:
		res.a = i
		res.time = 9
		res.w = 6
		if (
			owner != f or i == BEACON or opt not in [1, 2, 3]
			or (s.build[i] == opt and opt == Works.FORT)
			or (s.build[i] and not s.villages[i].get("auto_build", 0))
		):
			res.err = L.t("rules.site_occupied")
	elif kind == MOVE:
		res.a = opt
		res.time = 12
		if (
			opt < 0
			or opt >= s.who.size()
			or opt == BEACON
			or i == BEACON
			or s.who[opt] != f
			or opt == capital(f)
			or opt not in adj[i]
			or owner != -1
			or p.move < 1
			or job_at(opt)
		):
			res.err = L.t("rules.can_t_relocate")
	elif a == -1:
		res.err = L.t("rules.no_route_to_the_capital")
	elif kind == SETTLE and owner == -1 and i != BEACON:
		# AI uses suggested sites, but no capital or colony may appear on
		# a neighbour's claimed plot or displace a manually placed town.
		res.err = Plots.site_error(self, f, i)
		res.w = 4
		res.g = 4
		res.time = 12
	elif kind == ATTACK and (i == BEACON or owner >= 0) and owner != f:
		res.time = 25 if owner >= 0 and i == capital(owner) else 9 if i == BEACON else 15
		if i == BEACON and s.t < open_at:
			res.err = L.t("rules.beacon_still_closed")
		if owner >= 0 and peace(f, owner):
			res.err = L.t("teams.ally") if allied(f, owner) else L.t("rules.truce_in_effect")
		if i != BEACON and s.t < 50:
			res.err = L.t("rules.peace_until_00_50")
		var extra = family(f, 2) + (p.cards[2] + family(f, 0) if cross(a, i) else 0)
		var resistance = defence(i)
		res.u = maxi(1, resistance + 1 - extra)
		res.power = res.u + extra
		res.siege = 0
		if opt == SIEGE:
			# A timber siege can still be chosen when another squad joins the
			# ranks. Keep surplus squads at home and show the entire surcharge.
			if res.u < 4 or p.u < 3:
				res.err = L.t("rules.unavailable")
			else:
				var crew := mini(res.u - 1, p.u)
				res.siege = res.u + 2 - crew
				res.u = crew
				res.g = 2
				res.power = crew + extra + res.siege
				res.w = 5 + 3 * (res.siege - 3)
				res.time += 6 + mini(25, 3 * (res.siege - 3))
		elif res.u > p.u and p.u >= 3 and p.u + extra + 3 > resistance:
			res.u = p.u
			res.w += 5
			res.time += 6
			res.siege = 3
			res.power = res.u + extra + res.siege
		elif res.u > cap(f) and p.u >= 3:
			# A long siege consumes timber and leaves time to reinforce.
			# High defence stacks must not make the last capital invulnerable.
			var siege = resistance + 1 - (p.u + extra)
			res.u = p.u
			res.siege = siege
			res.power = resistance + 1
			res.w += 3 * siege
			res.time += mini(25, 3 * siege)
		elif res.u > cap(f):
			res.err = L.t("rules.siege_or_troops_needed")
		if opt < 0 or opt > SIEGE:
			res.err = L.t("rules.unavailable")
		elif opt != SIEGE:
			# A heavier expedition can overcome militia. It costs rations
			# and spends longer on the road, giving the defender time to build.
			res.u += opt
			res.power += opt
			res.g = 2 + opt
			res.time += 2 * opt
	else:
		res.err = L.t("rules.unavailable")
	if (
		res.a >= 0
		and kind in [SETTLE, ATTACK]
		and cross(res.a, i)
		and not iced(res.a, i)
		and not family(f, 0)
		and not Works.active(self, res.a, Works.SHIPYARD)
	):
		res.w += 2
		res.time += 3
	if job_at(i):
		res.err = L.t("rules.order_in_progress")
	if res.err == "":
		if res.g > p.g:
			res.err = L.t("rules.food_shortfall") % (res.g - p.g)
		elif res.w > p.w:
			res.err = L.t("rules.wood_shortfall") % (res.w - p.w)
		elif res.u > p.u:
			res.err = L.t("rules.squads_needed") % res.u
	return res


# Compare every route at its own arrival time. New fortifications can be
# completed during a longer march. Never inspect the opponent's private orders.
func suggest_attack(f: int, i: int, reserve := 2, deadline := -1) -> int:
	if i < 0 or i >= s.who.size() or s.who[i] == f or (i != BEACON and s.who[i] < 0) or job_at(i):
		return 0
	var best := 0
	var score := -1
	for opt in [0, 1, 2, SIEGE]:
		var offer: Dictionary = rate(f, i, ATTACK, opt)
		if offer.err or (deadline >= 0 and offer.time > deadline):
			continue
		var result := forecast(i, offer.power, s.t + offer.time)
		if not result.wins:
			continue
		var safe: bool = s.f[f].u - offer.u >= reserve
		var value := (2 if not result.militia else 0) + (1 if safe else 0)
		if value > score:
			best = opt
			score = value
		if score == 3:
			break
	return best


# The offer on the screen stays binding through a press, release and network
# transit. Recheck what the player would spend, where it leaves from, who
# owns the target and which defence was shown. Time advancing alone is fine.
func march_terms(i: int, offer: Dictionary) -> PackedInt64Array:
	if offer.err:
		return PackedInt64Array()
	var battle := forecast(i, offer.power, s.t + offer.time)
	return PackedInt64Array([
		i, s.who[i], offer.a, offer.u, offer.power, offer.g, offer.w, offer.time, battle.defence
	])


func act(f, kind, i, opt = 0, terms := PackedInt64Array()):
	if not alive(f) or s.winner >= 0:
		return false
	var p = s.f[f]
	if kind == GUARD:
		if opt not in [0, 1]:
			return false
		p.guard = bool(opt)
		return true
	if kind == PICK:
		return opt == p.draft and pick(f, i)
	if kind == PIN:
		if i < 0 or i > 8 or not p.cards[i]:
			return false
		p.pin = i if p.pin != i else -1
		return true
	if kind == TREATY:
		return treaties.act(self, f, i, opt)
	if i < 0 or i >= s.who.size() or kind not in [SETTLE, BUILD, ATTACK, MOVE, MILITIA]:
		return false
	var offer = rate(f, i, kind, opt)
	if offer.err != "":
		return false
	if kind == ATTACK and not terms.is_empty() and terms != march_terms(i, offer):
		return false
	if kind == MOVE:
		p.move -= 1
	p.g -= offer.g
	p.w -= offer.w
	p.u -= offer.u
	if kind == MILITIA:
		job_at(i).militia = true
		note("event.militia", [i])
		return true
	start_job(f, kind, i, opt, offer)
	return true


func start_job(f, kind, i, opt, offer, drawn = false):
	s.jobs.append(
		{
			"a": offer.a,
			"b": i,
			"opt": opt,
			"f": f,
			"kind": kind,
			"start": s.t,
			"end": s.t + offer.time,
			"clash": s.t + offer.time - 6 if kind == ATTACK else -1,
			"units": offer.u,
			"power": offer.power,
			"siege": offer.get("siege", 0),
			"drawn": drawn
		}
	)


# Private, bounded history. Each side keeps its own view even if multiple
# battles end on the same tick or the public event log rolls over.
func _remember(f: int, report: Dictionary):
	var history: Array = s.f[f].reports
	history.push_front(report)
	if history.size() > 6:
		history.pop_back()


func cancel(j, truce := false):
	if j.kind == ATTACK and alive(j.f):
		var cause := "truce" if truce else "source" if s.who[j.a] != j.f else "target"
		_remember(j.f, {"time": s.t, "target": j.b, "source": j.a, "cause": cause})
		if cause == "source":
			note("event.lost_origin", [j.b, j.a])
	var p = s.f[j.f]
	p.u = mini(cap(j.f), p.u + j.units)
	if j.kind == MOVE:
		p.move += 1
	s.jobs.erase(j)
	if j.kind in [SETTLE, MOVE] and s.plots.erase(j.b):
		apply_plots()


func freeze(a, b, dur):
	for h in s.bridges:
		if edge(h.a, h.b) == edge(a, b):
			h.end = maxi(h.end, s.t + dur)
			return
	s.bridges.append({"a": a, "b": b, "end": s.t + dur})


func finish(j):
	var f = j.f
	var p = s.f[f]
	var i = j.b
	var old = s.who[i]
	if s.who[j.a] != f or not alive(f) or (j.kind == ATTACK and (old == f or (i != BEACON and old < 0))):
		cancel(j)
		return
	# Read the defender's militia before removing the job to which it belongs.
	var outcome := forecast(i, j.power, j.end) if j.kind == ATTACK else {}
	s.jobs.erase(j)
	if j.kind == BUILD:
		s.build[i] = j.opt
		s.villages[i].auto_build = 0
		return
	if j.kind == MOVE:
		s.who[j.a] = -1
		s.build[i] = s.build[j.a]
		s.build[j.a] = 0
		s.villages[i] = s.villages[j.a]
		s.villages[j.a] = Hearth.town(j.a, false, s.t)
	if j.kind == SETTLE:
		s.villages[i] = Hearth.town(i, false, s.t)
	if j.kind == ATTACK:
		var report := {
			"time": s.t, "target": i, "source": j.a, "attacker": f, "defender": old,
			"won": outcome.wins, "power": j.power, "defence": outcome.defence,
			"militia": j.get("militia", false)
		}
		_remember(f, report)
		if old >= 0:
			_remember(old, report)
		p.u = mini(cap(f), p.u + maxi(j.units - 2, 0))
		if not outcome.wins:
			note("event.repelled", [i])
			return
		if i == BEACON:
			s.held = s.totals[f] if s.t >= cumulative_at else 0
			note("event.beacon_taken", [capital(f)])
		elif i == capital(old):
			s.defeats[old] = {"f": f, "at": s.t, "from": j.a, "power": j.power, "defence": outcome.defence}
			frontier.fallen(s, old)
			for b in s.who.size():
				if s.who[b] == old:
					s.who[b] = -1
					s.build[b] = 0
			note("event.fallen", [i])
			s.f[old].hand = []
		else:
			note("event.captured", [i, capital(f)])
	s.who[i] = f
	frontier.settled(self, j, old)
	if j.kind == MOVE and s.plots.erase(j.a):
		apply_plots()
	if j.kind == ATTACK and old >= 0 and i == capital(old):
		var changed = false
		for id in s.plots.keys():
			if s.who[id] < 0 and not job_at(id):
				s.plots.erase(id)
				changed = true
		if changed:
			apply_plots()
	if cross(j.a, i) and p.cards[0] > 0:
		freeze(j.a, i, 15 * (p.cards[0] + 1))
	if j.kind == SETTLE and p.cards[1]:
		for b in adj[i]:
			if cross(i, b):
				freeze(i, b, 20 * p.cards[1])


func _reinforce(bots):
	# Only the host spends reserves. AI seats make their own decisions in
	# planner.turn(). Use arrival time and then issue order to break ties.
	var threats: Array[Vector3i] = []
	var reserved := {}
	for n in s.jobs.size():
		var job = s.jobs[n]
		if job.kind != ATTACK or job.get("militia", false):
			continue
		var f: int = s.who[job.b]
		if f < 0 or f in bots or not s.f[f].guard or s.f[f].u < 2:
			continue
		if not forecast(job.b, job.power, job.end).militia:
			continue
		var home: bool = job.b == capital(f)
		if s.t < job.start + 2:
			# A village raid one tick earlier must not drain the last two
			# squads while the capital's own response is still pending.
			if home:
				reserved[f] = 2
			continue
		threats.append(Vector3i(0 if home else 1 if job.b == BEACON else 2, job.end, n))
	threats.sort()
	for threat in threats:
		var town: int = s.jobs[threat.z].b
		var f: int = s.who[town]
		if s.f[f].u >= 2 + reserved.get(f, 0):
			act(f, MILITIA, town)


func tick(bots):
	if s.winner >= 0:
		return
	var previous_holder = s.who[BEACON]
	s.t += 1
	for h in s.bridges.duplicate():
		if h.end <= s.t:
			s.bridges.erase(h)
	treaties.tick(self, bots)
	if s.jobs:
		_reinforce(bots)
	for j in s.jobs.duplicate():
		if j.end <= s.t:
			finish(j)
	for j in s.jobs.duplicate():
		if not alive(j.f) or s.who[j.a] != j.f:
			cancel(j)
	if s.claims:
		frontier.step(self)
	if s.works:
		Works.refresh(self)
	var survivor = surviving_side()
	if survivor >= 0:
		s.winner = survivor
		s.reason = "event.last_team" if s.teams else "event.last_capital"
		return
	if s.beacon and s.t == open_at:
		note("event.beacon_open")
	if s.beacon and s.t == cumulative_at:
		note("event.cumulative")
	var holder = s.who[BEACON]
	if not s.beacon or holder < 0 or BEACON not in _network(holder).nearby:
		s.who[BEACON] = -1
		s.held = 0
	elif holder == previous_holder:
		s.held += 1
		if s.t >= cumulative_at:
			s.totals[holder] = s.held
		if s.held >= HOLD:
			s.winner = holder
			s.reason = "event.beacon_held"
			return
	Hearth.tick(self)
	if s.t == s.next:
		s.deal += 1
		s.next += INTERVAL
		for f in seats:
			if not alive(f):
				continue
			if s.f[f].hand:
				pick(f, s.f[f].auto)
			draw(f)
	for f in seats:
		if not alive(f):
			continue
		var p = s.f[f]
		if s.t % INCOME == 0:
			var inc = income(f)
			for k in 2:
				p.harvest[k] = (p.harvest[k] + s.area[f][k]) % frontier.harvest_threshold
			p.g += inc[0]
			p.w += inc[1]
			if p.u < cap(f) and p.g >= 4:
				p.g -= 2
				p.u += 1
		if s.t % 30 == 0 and p.cards[6]:
			p.u = mini(cap(f), p.u + p.cards[6])
		if s.t % 90 == 0:
			p.move += p.cards[7]
		if f in bots:
			planner.turn(self, f)
			land_planner.turn(self, f)
