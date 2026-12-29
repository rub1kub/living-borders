extends RefCounted
const L = preload("res://i18n/catalog.gd")
## Authoritative match state. No scene references, graphics, or wall clock.
const World = preload("res://maps/world.gd")
var map_data
const Hearth = preload("res://hearth.gd")
var frontier = preload("res://frontier.gd").new()
const SETTLE = 0
const BUILD = 1
const ATTACK = 2
const PICK = 3
const PIN = 4
const TREATY = 9
const MOVE = 6
const FIELD_BONUS = 1
const MILITIA = 8
const BEACON = 20
const OPEN = 210
const HOLD = 60
const CUMULATIVE = OPEN + 120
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
const CROPS = [2, 4, 7, 9, 12, 14, 17, 19]
const BOT_DELAY = 14
const INCOME = 15
var s: Dictionary
var rng = RandomNumberGenerator.new()
var adj = []
var timers = [0, 0, 0, 0]
var planner = preload("res://bots.gd").new()
var treaties = preload("res://treaties.gd").new()


func _init(seed_value = 0, world = null):
	map_data = world if world != null else World.new()
	if seed_value:
		rng.seed = seed_value
	else:
		rng.randomize()
	s = {
		"t": 0,
		"who": [],
		"build": [],
		"f": [],
		"jobs": [],
		"bridges": [],
		"winner": -1,
		"reason": "",
		"next": FIRST,
		"deal": 0,
		"held": 0,
		"totals": [0, 0, 0, 0],
		"truce": {},
		"offers": {},
		"log": []
	}
	for i in map_data.sites.size():
		adj.append([])
		s.who.append(int(i / 5) if i in [0, 5, 10, 15] else -1)
		s.build.append(0)
	Hearth.setup(s, BEACON)
	for e in map_data.edges:
		adj[e[0]].append(e[1])
		adj[e[1]].append(e[0])
	for f in 4:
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
				"draft": 0
			}
		)
		s.f[f].harvest = [0, 0]
		timers[f] = rng.randi_range(6, 12)
	frontier.setup(self)
	treaties.setup(self)


func claim(f, points: PackedVector2Array):
	if f < 0 or f >= 4:
		return false
	return frontier.order(self, f, points)


func alive(f):
	return f >= 0 and f < 4 and s.who[f * 5] == f


func title(i):
	return L.t(NAMES[i])


func is_crop(i: int) -> bool:
	if i <= BEACON:
		return i in CROPS
	# New villages produce the same resource as the ground at their centre.
	return frontier.yields[frontier.grid.index_of(map_data.sites[i])] == 0


func count(f):
	return s.who.count(f) - int(s.who[BEACON] == f)


func countries():
	var n = 0
	for f in 4:
		n += int(alive(f))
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
		args[str(i)] = title(event[2][i])
	return template.format(args)


func edge(a, b):
	return mini(a, b) * 64 + maxi(a, b)


func connected(f):
	var found = []
	if alive(f):
		found.append(f * 5)
	var j = 0
	while j < found.size():
		for i in adj[found[j]]:
			if s.who[i] == f and i not in found and i != BEACON:
				found.append(i)
		j += 1
	return found


func cross(a, b):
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
	if not p.cards[id]:
		p.last = id
	p.cards[id] += 1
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
	for i in connected(f):
		if i != f * 5:
			if is_crop(i):
				v[0] += 2 + FIELD_BONUS * p.cards[3]
			else:
				v[1] += 2 + p.cards[4]
			for j in 2:
				v[j] += family(f, 1)
		if s.build[i]:
			for j in 2:
				v[j] += p.cards[8]
		if s.build[i] == 1:
			v[0] += 3
		if s.build[i] == 2:
			v[1] += 3
	return v


func cap(f):
	return 5 + connected(f).size()


func defence(i):
	var extra = 2 if job_at(i).get("militia", false) else 0
	if i == BEACON:
		return 3 + extra
	var f = s.who[i]
	if f < 0:
		return 0
	var v = 4 if i == f * 5 else 1
	if i in connected(f):
		v += 1
	if s.build[i] == 3:
		v += 2
	if not is_crop(i) and i != f * 5:
		v += s.f[f].cards[5]
	return v + extra


func job_at(i):
	for job in s.jobs:
		if job.b == i or (job.kind == MOVE and job.a == i):
			return job
	return {}


func route(f, i):
	var best = -1
	var bestscore = -999
	var net = connected(f)
	for a in adj[i]:
		if a not in net:
			continue
		var score = 10 if not cross(a, i) else 5 if iced(a, i) else 0
		if score > bestscore:
			best = a
			bestscore = score
	return best


func peace(f, o):
	return s.truce.get(edge(f, o), 0) > s.t


func rate(f, i, kind, opt = 0):
	var a = route(f, i)
	var p = s.f[f]
	var owner = s.who[i]
	var res = {"a": a, "time": 0, "g": 0, "w": 0, "u": 0, "err": "", "power": 0}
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
		return res
	if kind == BUILD:
		res.a = i
		res.time = 9
		res.w = 6
		if owner != f or i == BEACON or s.build[i] or opt not in [1, 2, 3]:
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
			or opt == f * 5
			or opt not in adj[i]
			or owner != -1
			or p.move < 1
			or job_at(opt)
		):
			res.err = L.t("rules.can_t_relocate")
	elif a == -1:
		res.err = L.t("rules.no_route_to_the_capital")
	elif kind == SETTLE and owner == -1 and i != BEACON:
		res.w = 4
		res.g = 4
		res.time = 12
	elif kind == ATTACK and (i == BEACON or owner >= 0) and owner != f:
		res.time = 14 if owner >= 0 and i == owner * 5 else 9
		if i == BEACON and s.t < OPEN:
			res.err = L.t("rules.beacon_still_closed")
		if owner >= 0 and peace(f, owner):
			res.err = L.t("rules.truce_in_effect")
		if i != BEACON and s.t < 50:
			res.err = L.t("rules.peace_until_00_50")
		var extra = family(f, 2) + (p.cards[2] + family(f, 0) if cross(a, i) else 0)
		res.u = maxi(1, defence(i) + 1 - extra)
		res.power = res.u + extra
		if res.u > p.u and p.u >= 3 and p.u + extra + 3 > defence(i):
			res.u = p.u
			res.w += 5
			res.time += 6
			res.power = res.u + extra + 3
		elif res.u > cap(f):
			res.err = L.t("rules.siege_or_troops_needed")
		res.g = 2
	else:
		res.err = L.t("rules.unavailable")
	if (
		res.a >= 0
		and kind in [SETTLE, ATTACK]
		and cross(res.a, i)
		and not iced(res.a, i)
		and not family(f, 0)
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


func act(f, kind, i, opt = 0):
	if not alive(f) or s.winner >= 0:
		return false
	var p = s.f[f]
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
			"units": offer.u,
			"power": offer.power,
			"drawn": drawn
		}
	)


func cancel(j):
	var p = s.f[j.f]
	p.u = mini(cap(j.f), p.u + j.units)
	if j.kind == MOVE:
		p.move += 1
	s.jobs.erase(j)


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
	var blocked = j.kind == ATTACK and j.power <= defence(i)
	s.jobs.erase(j)
	if j.kind == BUILD:
		s.build[i] = j.opt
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
		p.u = mini(cap(f), p.u + maxi(j.units - 2, 0))
		if blocked:
			note("event.repelled", [i])
			return
		if i == BEACON:
			s.held = s.totals[f] if s.t >= CUMULATIVE else 0
			note("event.beacon_taken", [f * 5])
		elif i == old * 5:
			frontier.fallen(s, old)
			for b in s.who.size():
				if s.who[b] == old:
					s.who[b] = -1
					s.build[b] = 0
			note("event.fallen", [i])
			s.f[old].hand = []
		else:
			note("event.captured", [i, f * 5])
	s.who[i] = f
	frontier.settled(self, j)
	if cross(j.a, i) and p.cards[0] > 0:
		freeze(j.a, i, 15 * (p.cards[0] + 1))
	if j.kind == SETTLE and p.cards[1]:
		for b in adj[i]:
			if cross(i, b):
				freeze(i, b, 20 * p.cards[1])


func tick(bots):
	if s.winner >= 0:
		return
	var previous_holder = s.who[BEACON]
	s.t += 1
	for h in s.bridges.duplicate():
		if h.end <= s.t:
			s.bridges.erase(h)
	treaties.tick(self, bots)
	for j in s.jobs.duplicate():
		if j.end <= s.t:
			finish(j)
	for j in s.jobs.duplicate():
		if not alive(j.f) or s.who[j.a] != j.f:
			cancel(j)
	if s.claims:
		frontier.step(self)
	if countries() == 1:
		for f in 4:
			if alive(f):
				s.winner = f
				s.reason = "event.last_capital"
		return
	if s.t == OPEN:
		note("event.beacon_open")
	if s.t == CUMULATIVE:
		note("event.cumulative")
	var holder = s.who[BEACON]
	if holder < 0 or BEACON not in reach(holder):
		s.who[BEACON] = -1
		s.held = 0
	elif holder == previous_holder:
		s.held += 1
		if s.t >= CUMULATIVE:
			s.totals[holder] = s.held
		if s.held >= HOLD:
			s.winner = holder
			s.reason = "event.beacon_held"
			return
	Hearth.tick(self)
	if s.t == s.next:
		s.deal += 1
		s.next += INTERVAL
		for f in 4:
			if not alive(f):
				continue
			if s.f[f].hand:
				pick(f, s.f[f].auto)
			draw(f)
	for f in 4:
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


func reach(f):
	var res = []
	for i in connected(f):
		for j in adj[i]:
			if j not in res:
				res.append(j)
	return res
