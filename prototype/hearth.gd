extends RefCounted
const L = preload("res://i18n/catalog.gd")
## The same small simulation drives the server and every visible journey.
## Residents are stable numbered people, with individual work clocks and deliveries.
const GIVEN = [
	"names.yaromir",
	"names.vasilisa",
	"names.miron",
	"names.darya",
	"names.gleb",
	"names.marya",
	"names.ilya",
	"names.arina",
	"names.lev",
	"names.varvara",
	"names.savva",
	"names.lada",
	"names.timofey",
	"names.zlata",
	"names.danila",
	"names.vera",
	"names.luka",
	"names.mila",
	"names.foma",
	"names.yasna",
	"names.mark",
	"names.rada",
	"names.dobrynya",
	"names.nika",
	"names.vlas",
	"names.marta",
	"names.bogdan",
	"names.anna",
	"names.veles",
	"names.agata",
	"names.semyon",
	"names.lyuba",
	"names.ignat",
	"names.kira",
	"names.fedot",
	"names.zhdana",
	"names.matvey",
	"names.ulyana",
	"names.pavel",
	"names.varya",
	"names.gordey",
	"names.sofya",
	"names.ruslan",
	"names.lidia"
]
const JOB = ["jobs.farmer", "jobs.woodcutter", "jobs.artisan", "jobs.trader", "jobs.child", "jobs.beekeeper"]
const CYCLE = [15, 18, 13, 21, 11, 16]
const GO = [
	"people.heading_to_the_fields",
	"people.fetching_firewood",
	"people.heading_to_the_workshop",
	"people.going_to_market",
	"people.running_off_to_play",
	"people.heading_to_the_hives"
]
const BUSY = [
	"people.harvesting_crops",
	"people.chopping_firewood",
	"people.repairing_a_cart",
	"people.sorting_goods",
	"people.playing_in_the_meadow",
	"people.collecting_honey"
]
const BACK = [
	"people.hauling_the_harvest",
	"people.carrying_logs",
	"people.heading_home",
	"people.carrying_a_basket",
	"people.running_to_the_campfire",
	"people.carrying_honey"
]


static func setup(s, beacon):
	s.villages = []
	# Keep site and household indices aligned across the beacon at index 20.
	for i in s.who.size():
		s.villages.append({} if i == beacon else town(i, s.who[i] >= 0, 0))


static func town(i, capital, tick):
	return {
		"origin": i,
		"born": tick,
		"n": 13 if capital else 5,
		"work": [0, 0],
		"gifts": [0, 0],
		"alert": -1,
		"lost": -1,
		"safe": -1,
		"last": tick,
		"paused": 0,
		"idle": 0,
		"prosper": 0,
		"saved": 0
	}


static func name_for(v, h):
	var j = (v.origin * 13 + h * 7 + v.born * 3) % GIVEN.size()
	if h % 6 == 3:
		j = j | 1
	if h % 6 in [0, 1, 2, 5]:
		j = j & ~1
	return L.t(GIVEN[j])


static func role(v, h):
	if h > 4 and h == v.n - 1 and v.prosper > 0:
		return 4
	if h % 6 == 4 and v.prosper > 1 and h == 4:
		return v.origin % 2
	return h % 6


static func offset(h):
	return 4 + h * 37


static func phase(v, h, t):
	var k = role(v, h)
	return fposmod(t - v.born - v.paused + offset(h), CYCLE[k]) / float(CYCLE[k])


static func task(v, h, t):
	if v.alert >= 0:
		return L.t("people.seeking_shelter") if t - v.alert < 2 else L.t("people.waiting_out_the_attack")
	var k = role(v, h)
	var prog = phase(v, h, t)
	if prog < .32:
		return L.t(GO[k])
	if prog < .57:
		return L.t(BUSY[k])
	if prog < .94:
		return L.t(BACK[k])
	return L.t("people.at_home")


static func deliveries(v, h, t):
	var k = role(v, h)
	return maxi(
		0, floori((t - v.born - v.paused + offset(h)) / CYCLE[k]) - floori(float(offset(h)) / CYCLE[k])
	)


static func tick(game):
	var s = game.s
	for i in s.who.size():
		var f = s.who[i]
		if f < 0 or i == game.BEACON:
			continue
		var v = s.villages[i]
		var j = game.job_at(i)
		if j and j.kind == game.ATTACK:
			if v.alert == -1:
				v.alert = s.t
			v.paused += 1
			continue
		if v.alert != -1:
			v.alert = -1
			v.safe = s.t
		var dt = s.t - v.born - v.paused
		if dt <= 0:
			continue
		# Four completed trips fill one parcel. It needs an open route to the capital.
		for h in v.n:
			var k = role(v, h)
			if (dt + offset(h)) % CYCLE[k]:
				continue
			if k in [0, 1, 5]:
				var res = int(k == 1)
				v.work[res] += 1
				if v.work[res] >= 4:
					v.work[res] -= 4
					v.gifts[res] += 1
		if dt % 15 != 0:
			continue
		if i not in game.connected(f):
			v.idle += 15
			continue
		var p = s.f[f]
		for k in 2:
			var delivered = mini(2, v.gifts[k])
			v.gifts[k] -= delivered
			v.saved += delivered
			if k == 0:
				p.g += delivered
			else:
				p.w += delivered
		if dt % 30 == 0 and v.n < (22 if i == 5 * f else 13) and p.g > 4:
			p.g -= 1
			v.n += 1
			v.prosper += 1
			v.last = s.t
