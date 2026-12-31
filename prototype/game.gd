extends RefCounted
const L = preload("res://i18n/catalog.gd")
const Places = preload("res://i18n/places.gd")
## Authoritative match state. No scene references, graphics, or wall clock.
const World = preload("res://maps/world.gd")
var map_data
var seats: int
const Deck = preload("res://deck.gd")
const Chronicle = preload("res://chronicle.gd")
const TRAIN := 10
const NAVAL := 11
const MUSTER := 12
const RELIEF := 13
const Relief = preload("res://relief.gd")
const Muster = preload("res://muster.gd")
var _perks := {}
var _outcomes := {}
var _resolving := []
const Economy = preload("res://economy.gd")
const Hearth = preload("res://hearth.gd")
const Plots = preload("res://plots.gd")
const Works = preload("res://works.gd")
var fleet = preload("res://fleet.gd").new()
var nomads = preload("res://nomads.gd").new()
var land_planner = preload("res://bot_land.gd").new()
# The map in the atlas is a reusable template. The positions in play belong to this match.
var positions: Array
var new_roads: Array = []
var new_ferries := {}
var plot_revision := 0
var frontier = preload("res://frontier.gd").new()
var front_access = preload("res://front_access.gd").new()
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
const FIRST = 45
const Rules = preload("res://match_rules.gd")
const INTERVAL := Rules.DEFAULT_INTERVAL
var draw_interval := INTERVAL
var peace_until := Rules.DEFAULT_PEACE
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
const CARDS = Deck.CARDS
const FAMILIES = Deck.FAMILIES
const BONUSES = Deck.BONUSES
const KINDS = ["", "rules.mill", "rules.storehouse", "rules.outpost"]
const CROPS = World.Rules.CROPS
const BOT_DELAY = 14
const INCOME = 15
const START_GOLD := 8
const RECOVERY_TIME := 90
const AFTERMATH_TIME := 10
const CLASH_SECONDS := 6
const HOLD_GROUND := 30
const RETURN_DELAY := 6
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
		"aftermath": [],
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
	preload("res://heraldry.gd").apply(self, PackedInt32Array(), [])
	Hearth.setup(s, BEACON)
	for e in map_data.edges:
		adj[e[0]].append(e[1])
		adj[e[1]].append(e[0])
	for f in seats:
		var cards := []
		cards.resize(CARDS.size())
		cards.fill(0)
		s.f.append(
			{
				"gold": START_GOLD,
				"carry": [0, 0, 0],
				"civic": 0,
				"w": 9,
				"g": 9,
				"u": 3,
				"cards": cards,
				"choices": 0,
				"era": 0,
				"tech": 0,
				"skills": [0, 0, 0],
				"charters": PackedByteArray(),
				"naval": 0,
				"production": Muster.create(),
				"artillery": 0,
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
	fleet.setup(self)
	nomads.setup(self)
	treaties.setup(self)


func claim(f, points: PackedVector2Array, terms := PackedInt64Array()):
	if not alive(f):
		return false
	return frontier.order(self, f, points, terms)


func capital(f: int) -> int:
	return map_data.capitals[f] if f >= 0 and f < seats else -1


func alive(f):
	var home := capital(f)
	return home >= 0 and s.who[home] == f


# Match settings are fixed before placement. A later draw changes only the
# deadline of the following hand. The first offer always arrives at 00:45.
func configure_match(interval: int, peace: int, easy: bool) -> bool:
	if s.t != 0 or not Rules.valid_timing(interval, peace):
		return false
	draw_interval = interval
	peace_until = peace
	planner.gentle = easy
	return true


func peace_notice() -> String:
	return L.t("rules.peace_until") % [peace_until / 60, peace_until % 60]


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
	if map_data.classic and i <= BEACON and not s.plots.has(i):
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
		var nation = event[1] in ["event.war", "event.alliance", "event.alliance_end", "event.truce", "event.bot", "event.beacon_taken", "event.fallen"]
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
	var via := PackedInt32Array()
	via.resize(adj.size())
	via.fill(-1)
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
				via[i] = found[j]
				found.append(i)
		j += 1
	_networks[f] = {"towns": found, "nearby": nearby, "linked": linked, "via": via}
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


func path_index(k: int) -> int:
	return Deck.path(k)


func perk(f: int, key: String) -> int:
	var p: Dictionary = s.f[f]
	# Choices increase for repeats too. Network snapshots replace p in full.
	if not _perks.has(f) or _perks[f].choices != p.choices:
		_perks[f] = {"choices": p.choices, "value": Deck.effects(p.cards)}
	return _perks[f].value.get(key, 0) + Chronicle.perk(p, key)


func biome(i: int) -> int:
	var pos: Vector2 = positions[i] / (3. * map_data.scale)
	var x := clampi(int(pos.x), 0, 279)
	var y := clampi(int(pos.y), 0, 159)
	var polar := absf(y - 80.) + 5. * sin(x * .095 + map_data.seed)
	var heights := 0
	var trees := 0
	var sand := 0
	var water := 0
	if not map_data.classic:
		for dy in range(-4, 5, 2):
			for dx in range(-4, 5, 2):
				var tile: int = map_data.tiles[clampi(x + dx, 0, 279) + 280 * clampi(y + dy, 0, 159)]
				heights += int(tile == 3)
				trees += int(tile == 2 or tile == 5)
				sand += int(tile == 4)
				water += int(tile == 0)
		if heights >= 3:
			return 2
		if polar > 62:
			return 5
		if sand > 4 and water < 9:
			return 3
		if trees > 3 and water > 3:
			return 4
		if trees >= 4:
			return 1
		return 0
	return 2 if i in [6, 11, 14] else 4 if i == 13 else int(not is_crop(i))


func family(f, k):
	var c = s.f[f].cards
	return mini(c[k * 3], mini(c[k * 3 + 1], c[k * 3 + 2]))


func desc(id, n):
	if id >= 9:
		return Deck.desc(id, n)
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
	match k:
		0: return L.t("rules.free_crossings_and_strength_on_water") % n
		1: return L.t("rules.every_village_yields_food_and_wood") % [n, n * 100]
		2: return L.t("rules.all_attacks_gain_strength") % n
	return Deck.bonus(k, n)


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
	Deck.draw(self, f)


func pick(f, id):
	var p = s.f[f]
	if id not in p.hand:
		return false
	var mobilize: bool = id in [6, 7, 8] and upgrade(f, id)
	if not p.cards[id]:
		p.last = id
	p.cards[id] += 1
	p.choices += 1
	Deck.on_pick(self, f, id)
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
	var v := material_output(f, s.t)
	var limits := Economy.capacity(self, f)
	return [Economy.amount(s.f[f], 0, v[0], limits.x), Economy.amount(s.f[f], 1, v[1], limits.y)]


func material_output(f: int, at: int) -> Array:
	var p = s.f[f]
	var granaries := Works.count(self, f, Works.GRANARY, at)
	var v = [2 + perk(f, "food") + (4 + perk(f, "grain")) * granaries, 2 + perk(f, "wood")]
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
	Works.production(self, f, v, at)
	return Economy.upkeep(self, f, v)


func gold_income(f: int) -> int:
	return Economy.amount(s.f[f], 2, gold_output(f, s.t, s.f[f]), Economy.capacity(self, f).z)


func gold_output(f: int, at: int, p: Dictionary) -> int:
	var gross := 1 + _collection_perk(f, p, "gold")
	var mines := perk(f, "mine")
	var markets := perk(f, "exchange")
	for b in s.works:
		if b.f != f or b.kind not in [Works.MINE, Works.MARKET] or not Works.operational(self, b, at):
			continue
		gross += 2 + markets if b.kind == Works.MARKET else 3 + mines + (2 if biome(b.home) == 2 else 0)
	return gross


# The collection itself may unlock a new era before tax and recruitment.
func _collection_perk(f: int, p: Dictionary, key: String) -> int:
	var bonus := perk(f, key)
	if p and p.era != s.f[f].era:
		bonus += Chronicle.perk(p, key) - Chronicle.perk(s.f[f], key)
	return bonus


func cap(f, at: int = -1, p: Dictionary = {}):
	var bunks := 2 + perk(f, "bunks")
	return 5 + _network(f).towns.size() + _collection_perk(f, p, "supply") + bunks * Works.count(self, f, Works.BARRACKS, at)


func recruits(f: int, at: int = -1) -> int:
	return s.f[f].cards[6] + perk(f, "recruit") + Works.count(self, f, Works.BARRACKS, at)


func free_recruits(f: int, p: Dictionary, at: int) -> int:
	if at % 30:
		return 0
	var room: int = cap(f, at, p) - p.u
	return mini(room, recruits(f, at)) if room > 0 else 0


func _defence(i: int, fort: int, militia: bool) -> int:
	var extra := 2 if militia else 0
	if i == BEACON:
		return 3 + extra
	var f = s.who[i]
	if f < 0:
		return 0
	var v = 4 + treaties.support(self, f) if i == capital(f) else 1
	if _network(f).linked[i]:
		v += 1
	if s.build[i] == 3:
		v += 2
	v += fort + (perk(f, "fort") if fort > 0 else 0)
	v += perk(f, "defense")
	if Works.active(self, i, Works.BATTERY):
		v += 2 + perk(f, "redoubt")
	if not is_crop(i) and i != capital(f):
		v += s.f[f].cards[5]
	return v + extra


func occupation(i: int, when: int) -> int:
	var town: Dictionary = s.villages[i]
	return town.get("watch", 0) if town.get("watch_until", 0) > when and town.get("watch_owner", -1) == s.who[i] else 0


func _guards(i: int, job: Dictionary, when: int) -> int:
	if i == BEACON or s.who[i] < 0:
		return 0
	return occupation(i, when) + Relief.present(job, when) - Relief.lent(self, i, when)


func defence(i: int) -> int:
	var job: Dictionary = job_at(i)
	return _defence(i, Works.fort_bonus(self, i), job.get("militia", false)) + _guards(i, job, s.t)


## Public preview and final resolution. Only count reinforcements already
## ordered. The opponent's reserve and standing order are private in PvP.
func forecast(i: int, power: int, end_at: int) -> Dictionary:
	var job: Dictionary = job_at(i)
	var raised: bool = job.get("militia", false)
	var fort := Works.fort_bonus(self, i, end_at)
	var resistance := _defence(i, fort, raised) + _guards(i, job, end_at)
	if job.has("counter") and s.t < job.counter.arrival and job.counter.arrival <= end_at and march_supplied(job):
		power += job.counter.strength
	var gap := power - resistance
	return {
		"defence": resistance,
		"power": power,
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


func blocked_route(f: int, i: int, source: int = -1) -> String:
	var linked: PackedByteArray = _network(f).linked
	var blocked := false
	for a in adj[i]:
		if not linked[a] or (source >= 0 and a != source):
			continue
		if front_access.allows(self, f, a, i):
			return ""
		blocked = true
		var town: int = front_access.blocked_by(self, f, a, i)
		if town >= 0 and s.who[town] == s.who[i]:
			return L.t("war.front_first") % title(town)
	return L.t("plot.blocked" if blocked else "rules.no_route_to_the_capital")


func route(f, i):
	var best = -1
	var bestscore = -999
	var linked: PackedByteArray = _network(f).linked
	for a in adj[i]:
		if not linked[a] or not front_access.allows(self, f, a, i):
			continue
		var score = 10 if not cross(a, i) else 5 if iced(a, i) else 0
		if score > bestscore:
			best = a
			bestscore = score
	return best


func peace(f, o):
	return allied(f, o) or treaties.alliance(self, f, o) or s.truce.get(edge(f, o), 0) > s.t


# Neutral countries may trade, but neither has permission to attack.
# Old protocol-7 hosts carry no wars. Their truce rules still govern their game.
func at_war(f: int, other: int) -> bool:
	if not alive(f) or not alive(other) or peace(f, other):
		return false
	return not s.has("wars") or s.wars.has(edge(f, other))


func can_declare(f: int, other: int) -> bool:
	return (
		s.t >= peace_until and s.winner < 0 and alive(f) and alive(other) and s.has("wars")
		and not peace(f, other) and not s.wars.has(edge(f, other))
	)


func can_march(f: int, target: int) -> bool:
	var defender: int = s.who[target]
	return (target == BEACON and defender < 0 and s.beacon) or at_war(f, defender)


func march_supplied(job: Dictionary) -> bool:
	return _network(job.f).linked[job.a] and front_access.allows(self, job.f, job.a, job.b)


func rate(f, i, kind, opt = 0, source := -1):
	var a: int = -1
	if source >= 0 and kind == ATTACK:
		if source in adj[i] and s.who[source] == f and _network(f).linked[source] and front_access.allows(self, f, source, i):
			a = source
	elif kind in [SETTLE, ATTACK]:
		a = route(f, i)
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
		else:
			res.err = Plots.site_error(self, f, i)
			if not res.err and not front_access.allows(self, f, opt, i):
				res.err = L.t("plot.blocked")
	elif a == -1:
		res.err = blocked_route(f, i, source)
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
		if i != BEACON and s.t < peace_until:
			res.err = peace_notice()
		var extra: int = perk(f, "attack") + family(f, 2)
		if cross(a, i):
			extra += p.cards[2] + family(f, 0)
			if not iced(a, i):
				extra += fleet.strength(self, f, i, a)
		res.extra = extra
		res.guns = perk(f, "siege") + (2 if Works.active(self, a, Works.BATTERY) else 0)
		# A mobile battery is committed only to a deliberately selected siege.
		if opt == SIEGE and p.get("artillery", 0) > 0:
			res.mobile = 1
			res.guns += Muster.SUPPORT
		var resistance = defence(i)
		res.u = maxi(1, resistance + 1 - extra)
		res.power = res.u + extra
		res.siege = 0
		if opt == SIEGE:
			# A timber siege can still be chosen when another squad joins the
			# ranks. Keep surplus squads at home and show the entire surcharge.
			if (res.u < 4 and not res.guns) or p.u < 3:
				res.err = L.t("rules.unavailable")
			else:
				var crew := mini(maxi(3, res.u - 1), p.u)
				res.siege = maxi(3, res.u + 2 - crew)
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
		elif res.u > maxi(cap(f), p.u) and p.u >= 3:
			# A long siege consumes timber and leaves time to reinforce.
			# High defence stacks must not make the last capital invulnerable.
			var siege = resistance + 1 - (p.u + extra)
			res.u = p.u
			res.siege = siege
			res.power = resistance + 1
			res.w += 3 * siege
			res.time += mini(25, 3 * siege)
		elif res.u > maxi(cap(f), p.u):
			res.err = L.t("rules.siege_or_troops_needed")
		if res.siege:
			res.power += res.guns
			res.siege += res.guns
		else:
			res.guns = 0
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
	if kind == ATTACK and res.time > 0:
		res.time = maxi(7, ceili(res.time * 100. / (100. + perk(f, "speed"))))
		if occupation(i, s.t):
			res.time += RETURN_DELAY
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
func suggest_attack(f: int, i: int, reserve := 2, deadline := -1, source := -1) -> int:
	if i < 0 or i >= s.who.size() or s.who[i] == f or (i != BEACON and s.who[i] < 0) or job_at(i):
		return 0
	var best := 0
	var score := -1
	for opt in [0, 1, 2, SIEGE]:
		var offer: Dictionary = rate(f, i, ATTACK, opt, source)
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
		i, s.who[i], offer.a, offer.u, offer.power, offer.g, offer.w, offer.time, battle.defence,
		offer.get("mobile", 0)
	])


# A client may specify its starting town, never the cost, bonuses or duration.
func checked_march(f: int, i: int, opt: int, terms: PackedInt64Array) -> Dictionary:
	if not can_march(f, i):
		return {}
	var source := -1
	if not terms.is_empty():
		if terms.size() != 10 or terms[2] < 0 or terms[2] >= s.who.size():
			return {}
		source = terms[2]
	var offer: Dictionary = rate(f, i, ATTACK, opt, source)
	if offer.err or (not terms.is_empty() and terms != march_terms(i, offer)):
		return {}
	return offer


func act(f, kind, i, opt = 0, terms := PackedInt64Array()):
	if not alive(f) or s.winner >= 0:
		return false
	var p = s.f[f]
	if kind == RELIEF:
		return opt == 0 and Relief.send(self, f, i, terms)
	if kind == MUSTER:
		return Muster.order(self, f, i, opt)
	if kind == TRAIN:
		return Chronicle.upgrade(self, f, i)
	if kind == NAVAL:
		if i < 0 or i > 2 or p.naval == i:
			return false
		p.naval = i
		return true
	if kind == GUARD:
		if opt not in [0, 1]:
			return false
		p.guard = bool(opt)
		return true
	if kind == PICK:
		return opt == p.draft and pick(f, i)
	if kind == PIN:
		if i < 0 or i >= CARDS.size() or not p.cards[i]:
			return false
		p.pin = i if p.pin != i else -1
		return true
	if kind == TREATY:
		return treaties.act(self, f, i, opt)
	if i < 0 or i >= s.who.size() or kind not in [SETTLE, BUILD, ATTACK, MOVE, MILITIA]:
		return false
	var offer = checked_march(f, i, opt, terms) if kind == ATTACK else rate(f, i, kind, opt)
	if not offer or offer.err:
		return false
	if kind == MOVE:
		p.move -= 1
	p.g -= offer.g
	p.w -= offer.w
	p.u -= offer.u
	if offer.get("mobile", 0):
		p.artillery -= 1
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
			"clash": s.t + offer.time - CLASH_SECONDS if kind == ATTACK else -1,
			"units": offer.u,
			"power": offer.power,
			"siege": offer.get("siege", 0),
			"guns": offer.get("guns", 0),
			"extra": offer.get("extra", 0),
			"drawn": drawn
		}
	)
	if kind == SETTLE:
		# An open crossing or a completed shipyard may change the price in transit.
		s.jobs.back().paid = Vector2i(offer.g, offer.w)
	if kind == ATTACK:
		# Compare against the forecast the player actually approved, including
		# fortifications that were already due before this march ended.
		s.jobs.back().initial_defence = forecast(i, offer.power, s.t + offer.time).defence


# Mechanics get every result in the tick, independent of the UI history size.
func outcomes(f: int) -> Array:
	return _outcomes.get(f, [])


# Private, bounded history. Each side keeps its own view even if multiple
# battles end on the same tick or the public event log rolls over.
func _remember(f: int, report: Dictionary):
	if not _outcomes.has(f):
		_outcomes[f] = []
	_outcomes[f].push_front(report)
	var history: Array = s.f[f].reports
	history.push_front(report)
	if history.size() > 6:
		history.pop_back()


func committed_units(j: Dictionary) -> int:
	var units: int = j.units
	if j.has("counter") and not j.counter.get("joined", false):
		units += j.counter.strength
	return units


func _return_squads(f: int, amount: int):
	var p: Dictionary = s.f[f]
	p.u = maxi(p.u, mini(cap(f), p.u + amount))


func cancel(j, truce := false):
	if j.kind == ATTACK and alive(j.f):
		var cause := "truce" if truce else "source" if s.who[j.a] != j.f else "target"
		var record := {"time": s.t, "target": j.b, "source": j.a, "cause": cause}
		if cause == "target" and s.who[j.b] != j.f and (j.b == BEACON or s.who[j.b] >= 0) and not march_supplied(j):
			record.blocked = true
		_remember(j.f, record)
		if cause == "source":
			note("event.lost_origin", [j.b, j.a])
	_return_squads(j.f, committed_units(j))
	if j.kind == MOVE:
		s.f[j.f].move += 1
	s.jobs.erase(j)
	if j.kind in [SETTLE, MOVE] and s.who[j.b] < 0 and s.plots.erase(j.b):
		apply_plots()


func freeze(a, b, dur):
	for h in s.bridges:
		if edge(h.a, h.b) == edge(a, b):
			h.end = maxi(h.end, s.t + dur)
			return
	s.bridges.append({"a": a, "b": b, "end": s.t + dur})


# Only finished battles change hands. A captured city can yield part of the
# enemy's surplus once per recovery period, even if it is moved or recaptured.
func _settle_battle(report: Dictionary):
	var town: int = report.target
	var old: int = report.defender
	if old < 0 or town == BEACON:
		return
	var home: Dictionary = s.villages[town]
	var coins := 0
	if report.won and town != capital(old) and s.t >= home.get("recover_at", 0):
		coins = clampi(s.f[old].gold - START_GOLD, 0, 2)
		if coins:
			s.f[old].gold -= coins
			s.f[report.attacker].gold += coins
			home.recover_at = s.t + RECOVERY_TIME
			report.loot = coins
	# A spectator sees the departing load. Its value belongs to private reports.
	s.aftermath.append({
		"time": s.t, "target": town, "source": report.source,
		"attacker": report.attacker, "defender": old, "won": report.won,
		"loot": int(coins > 0)
	})


func finish(j):
	var f = j.f
	var p = s.f[f]
	var i = j.b
	var old = s.who[i]
	if s.who[j.a] != f or not alive(f) or (j.kind == ATTACK and (old == f or (i != BEACON and old < 0))):
		cancel(j)
		return
	# A district or a supply corridor can reach a reserved site before the
	# builders arrive. Recheck before moving residents or painting its centre.
	if j.kind in [SETTLE, MOVE]:
		var cell: int = frontier.grid.index_of(positions[i])
		if (old >= 0 or s.land[cell] not in [0, f + 1] or (not s.land[cell] and frontier.guarded(self, f, cell))
			or not front_access.allows(self, f, j.a, i)):
			if j.kind == SETTLE:
				p.g += j.paid.x
				p.w += j.paid.y
			p.plot_return = {"at": s.t, "moved": j.kind == MOVE}
			cancel(j)
			return
	if j.kind == ATTACK and not march_supplied(j):
		cancel(j)
		return
	if j.kind == ATTACK and old >= 0 and not at_war(f, old):
		cancel(j, true)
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
			"initial_defence": j.get("initial_defence", outcome.defence),
			"relief": Relief.present(j, s.t), "counter": j.get("counter", {}).get("strength", 0),
			"militia": j.get("militia", false), "extra": j.get("extra", 0),
			"guns": j.get("guns", 0), "units": j.units, "siege": j.get("siege", 0)
		}
		_settle_battle(report)
		_remember(f, report)
		if old >= 0:
			_remember(old, report)
		if not outcome.wins:
			_return_squads(f, maxi(j.units - 2, 0))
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
			# A newly occupied town has a temporary watch. Its bonus
			# expires on the match clock, including during a counterattack.
			s.villages[i].watch = mini(j.units, 2)
			s.villages[i].watch_owner = f
			s.villages[i].watch_until = s.t + HOLD_GROUND
			note("event.captured", [i, capital(f)])
	s.who[i] = f
	frontier.settled(self, j, old)
	if j.kind == ATTACK:
		# The newly linked town can house the returning survivors.
		_return_squads(f, maxi(j.units - 2, 0))
	# White Trail follows the crossing actually used. Releasing a custom
	# plot can put the same site ID on a different shore in the atlas.
	var trail_from: Vector2 = positions[j.a]
	var crossed: bool = p.cards[0] > 0 and cross(j.a, i)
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
	if crossed and positions[j.a] == trail_from and i in adj[j.a] and cross(j.a, i):
		freeze(j.a, i, 15 * (p.cards[0] + 1))
	if j.kind == SETTLE and p.cards[1]:
		for b in adj[i]:
			if cross(i, b):
				freeze(i, b, 20 * p.cards[1])


func guard_plan(bots, forecast_for := -1) -> Dictionary:
	# Only the host spends reserves. AI seats make their own decisions in
	# planner.turn(). Use arrival time and then issue order to break ties.
	var threats: Array[Vector3i] = []
	var reserved := {}
	for n in s.jobs.size():
		var job = s.jobs[n]
		if job.kind != ATTACK or job.get("militia", false):
			continue
		var f: int = s.who[job.b]
		if forecast_for >= 0 and f != forecast_for:
			continue
		if f < 0 or f in bots or not s.f[f].guard or s.f[f].u < 2:
			continue
		if not forecast(job.b, job.power, job.end).militia:
			continue
		var home: bool = job.b == capital(f)
		if forecast_for < 0 and s.t < job.start + 2:
			# A village raid one tick earlier must not drain the last two
			# squads while the capital's own response is still pending.
			if home:
				reserved[f] = 2
			continue
		threats.append(Vector3i(0 if home else 1 if job.b == BEACON else 2, job.end, n))
	threats.sort()
	var plan := {}
	for threat in threats:
		var town: int = s.jobs[threat.z].b
		var f: int = s.who[town]
		if s.f[f].u >= 2 + reserved.get(f, 0):
			reserved[f] = reserved.get(f, 0) + 2
			plan[town] = f
	return plan


func _reinforce(bots):
	var plan := guard_plan(bots)
	for town in plan:
		act(plan[town], MILITIA, town)


func tick(bots):
	if s.winner >= 0:
		return
	_outcomes.clear()
	var previous_holder = s.who[BEACON]
	s.t += 1
	while s.aftermath and s.aftermath[0].time + AFTERMATH_TIME <= s.t:
		s.aftermath.pop_front()
	for h in s.bridges.duplicate():
		if h.end <= s.t:
			s.bridges.erase(h)
	treaties.tick(self, bots)
	if s.jobs:
		for job in s.jobs:
			if job.kind == ATTACK:
				Relief.advance(self, job)
		_reinforce(bots)
	# Keep departing guards committed through every simultaneous battle.
	var defeats_before: int = s.defeats.size()
	_resolving = s.jobs.duplicate()
	for j in _resolving:
		if j.end <= s.t:
			finish(j)
	_resolving.clear()
	var pact_ended: bool = treaties.after_battles(self, s.defeats.size() != defeats_before)
	for j in s.jobs.duplicate():
		if not alive(j.f) or s.who[j.a] != j.f:
			cancel(j)
	if s.claims:
		frontier.step(self)
	if s.works:
		Works.refresh(self)
	fleet.tick(self)
	nomads.tick(self)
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
		s.next += draw_interval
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
		var previous_era: int = p.era
		if s.t % INCOME == 0:
			Economy.collect(self, f)
		if s.t % 90 == 0:
			p.move += p.cards[7]
		if p.choices:
			Deck.on_tick(self, f, p.era - previous_era)
		Muster.tick(self, f)
		if f in bots:
			if Chronicle.pending(p):
				Chronicle.auto_charter(self, f)
			# Let both players see the new neutral status before an AI march.
			if not pact_ended:
				planner.turn(self, f)
			land_planner.turn(self, f)
