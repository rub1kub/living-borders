extends RefCounted

const PEACE = 0
const FOOD = 1
const WOOD = 2
const GIFT = 3
const ACCEPT = 4
const DECLINE = 5
const TTL = 16
# Net cost to the sender. The recipient pays the opposite amount.
const COST = [Vector2i.ZERO, Vector2i(4, -4), Vector2i(-4, 4), Vector2i(3, 0)]


func setup(g):
	g.s.relations = {}
	for a in g.seats:
		for b in range(a + 1, g.seats):
			g.s.relations[g.edge(a, b)] = 0


func _trust(s, id, change):
	s.relations[id] = clampi(s.relations[id] + change, -100, 100)


func act(g, f, i, opt):
	var s = g.s
	if opt < PEACE or opt > DECLINE or f == i or not g.alive(f) or not g.alive(i):
		return false
	if s.winner >= 0 or g.countries() < 3:
		return false
	var id = g.edge(f, i)
	var offer = s.offers.get(id, [])
	if opt == DECLINE:
		if not offer or offer[2] <= s.t:
			return false
		if offer[1] == f:
			_trust(s, id, -4)
		s.offers.erase(id)
		return true
	var accepting = opt == ACCEPT
	if accepting:
		if not offer or offer[1] != f or offer[2] <= s.t:
			return false
		opt = offer[3]
	elif offer:
		return false
	if opt == PEACE and (s.t >= g.open_at or g.peace(f, i)):
		return false
	var sender = s.f[i if accepting else f]
	var recipient = s.f[f if accepting else i]
	var cost = COST[opt]
	# No escrow. Check both balances atomically when accepting.
	if sender.g < cost.x or sender.w < cost.y:
		return false
	if not accepting:
		s.offers[id] = [f, i, s.t + TTL, opt]
		return true
	if recipient.g < -cost.x or recipient.w < -cost.y:
		return false
	s.offers.erase(id)
	if opt == PEACE:
		s.truce[id] = mini(s.t + 60, g.open_at)
		for j in s.jobs.duplicate():
			var target = s.who[j.b]
			if j.kind == g.ATTACK and target >= 0 and g.edge(j.f, target) == id:
				g.cancel(j)
		g.note("event.truce", [g.capital(f), g.capital(i)])
	else:
		sender.g -= cost.x
		sender.w -= cost.y
		recipient.g += cost.x
		recipient.w += cost.y
	_trust(s, id, 25 if opt == GIFT else 12 if opt == PEACE else 15)
	return true


func _wants(g, offer, trust):
	var p = g.s.f[offer[1]]
	match offer[3]:
		GIFT:
			return true
		PEACE:
			var pressure = g.count(offer[0]) - g.count(offer[1])
			return trust >= 20 or (trust > -20 and pressure >= -1) or pressure > 2
		FOOD, WOOD:
			var surplus = p.w - p.g if offer[3] == FOOD else p.g - p.w
			return surplus >= (8 if trust <= -20 else -1 if trust >= 20 else 3)
	return false


func _initiative(g, bots):
	var s = g.s
	var choices = []
	var best = -1000
	for f in bots:
		if not g.alive(f):
			continue
		var p = s.f[f]
		for i in g.seats:
			if f == i or not g.alive(i) or g.edge(f, i) in s.offers:
				continue
			var trust = s.relations[g.edge(f, i)]
			if trust <= -20:
				continue
			var plan = PEACE
			if p.g >= 8 and p.g >= p.w + 4:
				plan = FOOD
			elif p.w >= 8 and p.w >= p.g + 4:
				plan = WOOD
			elif trust >= 20 and p.g >= 10 and g.count(i) < g.count(f):
				plan = GIFT
			elif s.t >= g.open_at - 10 or g.peace(f, i):
				continue
			var score = trust + (0 if i in bots else 50) + (0 if plan == PEACE else 10)
			if score > best:
				best = score
				choices.clear()
			if score == best:
				choices.append([f, i, plan])
	if choices:
		var pick = g.rand_from(choices)
		act(g, pick[0], pick[1], pick[2])


func tick(g, bots):
	var s = g.s
	if g.countries() < 3 or s.winner >= 0:
		s.offers.clear()
		s.truce.clear()
		return
	for id in s.truce.keys():
		if s.truce[id] <= s.t:
			s.truce.erase(id)
	for j in s.jobs:
		if j.kind != g.ATTACK or j.start != s.t - 1:
			continue
		var owner = s.who[j.b]
		if owner >= 0 and owner != j.f:
			_trust(s, g.edge(j.f, owner), -30)
	for id in s.offers.keys():
		var o = s.offers[id]
		if o[2] <= s.t or not g.alive(o[0]) or not g.alive(o[1]) or (o[3] == PEACE and s.t >= g.open_at):
			s.offers.erase(id)
		elif o[1] in bots and o[2] - s.t <= TTL - 3:
			if not _wants(g, o, s.relations[id]) or not act(g, o[1], o[0], ACCEPT):
				act(g, o[1], o[0], DECLINE)
	if s.t % 57 == 34:
		_initiative(g, bots)
