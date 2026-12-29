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

# Bot initiative is host-local. These limits never prevent a player's offer.
var _rng := RandomNumberGenerator.new()
var _next_check := 0
var _contact_after := {}
var _pair_after := {}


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
	if opt == PEACE and ((s.beacon and s.t >= g.open_at) or g.peace(f, i)):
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
		s.truce[id] = mini(s.t + 60, g.open_at) if s.beacon else s.t + 60
		for j in s.jobs.duplicate():
			var target = s.who[j.b]
			if j.kind == g.ATTACK and target >= 0 and g.edge(j.f, target) == id:
				g.cancel(j, true)
		g.note("event.truce", [g.capital(f), g.capital(i)])
	else:
		sender.g -= cost.x
		sender.w -= cost.y
		recipient.g += cost.x
		recipient.w += cost.y
	_trust(s, id, 25 if opt == GIFT else 12 if opt == PEACE else 15)
	return true


# A clear lead on the map or control over the approaches to the Beacon.
# There is no designated enemy when the leading countries are neck and neck.
func leader(g) -> int:
	if g.s.beacon and g.s.t >= g.open_at:
		return g.s.who[g.BEACON]
	if g.s.t < 50:
		return -1
	if g.s.beacon and g.s.t >= g.open_at - 90:
		var ports := {}
		for i in g.adj[g.BEACON]:
			var owner = g.s.who[i]
			if owner >= 0 and g._network(owner).linked[i]:
				ports[owner] = ports.get(owner, 0) + 1
		if ports.size() == 1:
			return ports.keys()[0]
		for f in ports:
			if ports[f] * 2 > g.adj[g.BEACON].size():
				return f
	var first := -1
	var largest := 0
	var second := 0
	for f in g.seats:
		var towns: int = g.count(f)
		if towns > largest:
			second = largest
			largest = towns
			first = f
		else:
			second = maxi(second, towns)
	return first if largest >= 5 and largest >= second + 2 and 3 * largest >= 4 * second else -1


func _wants(g, offer, trust):
	var p = g.s.f[offer[1]]
	match offer[3]:
		GIFT:
			return true
		PEACE:
			var rival := leader(g)
			if rival == offer[0]:
				return false
			if rival >= 0 and rival != offer[1] and trust > -50:
				return true
			# Do not throw away an imminent capture for a routine request.
			var siege = g.job_at(g.capital(offer[0]))
			if siege.get("kind", -1) == g.ATTACK and siege.f == offer[1]:
				return false
			var pressure = g.count(offer[0]) - g.count(offer[1])
			return trust >= 20 or (trust > -20 and pressure >= -1) or pressure > 2
		FOOD, WOOD:
			var surplus = p.w - p.g if offer[3] == FOOD else p.g - p.w
			return surplus >= (8 if trust <= -20 else -1 if trust >= 20 else 3)
	return false


func _initiative(g, bots):
	var s = g.s
	var rival := leader(g)
	# Keep the solo introduction. All later invitations follow the board,
	# with no preference for a human or an AI opponent.
	var introduce = s.t < 45 and _contact_after.is_empty() and bots.size() == g.seats - 1
	var attacked := {}
	for j in s.jobs:
		if j.kind == g.ATTACK and s.t >= j.start + 2:
			attacked[s.who[j.b]] = j.f
	var choices := []
	var best := -1
	for f in bots:
		if not g.alive(f) or _contact_after.get(f, 0) > s.t:
			continue
		var p = s.f[f]
		var neighbors := {}
		for site in g.reach(f):
			if site != g.BEACON:
				neighbors[s.who[site]] = true
		for i in g.seats:
			if f == i or i == rival or not g.alive(i) or _contact_after.get(i, 0) > s.t:
				continue
			if introduce and i in bots:
				continue
			var id = g.edge(f, i)
			if id in s.offers or _pair_after.get(id, 0) > s.t:
				continue
			var trust = s.relations[id]
			var common = rival >= 0 and rival != f
			var can_pause = (not s.beacon or s.t + TTL < g.open_at) and not g.peace(f, i)
			var plan := -1
			var score := 0
			if p.g >= 11 and attacked.has(i) and attacked[i] != f and trust > -20 and (
				trust >= 12 or (common and attacked[i] == rival)
			):
				plan = GIFT
				score = 90
			elif common and can_pause and trust > -50:
				# Give both sides a chance to stop a runaway neighbour.
				plan = PEACE
				score = 70
			elif trust <= -20:
				continue
			elif p.g >= 8 and p.g >= p.w + 5:
				plan = FOOD
				score = 25
			elif p.w >= 8 and p.w >= p.g + 5:
				plan = WOOD
				score = 25
			elif trust >= 20 and p.g >= 12 and g.count(i) + 2 <= g.count(f):
				plan = GIFT
				score = 35
			elif can_pause and (s.t < 45 or i in neighbors or f in attacked):
				plan = PEACE
				score = 10
			if plan < 0:
				continue
			score += clampi(trust, -10, 15) + (12 if i in neighbors else 0)
			if common and rival in neighbors:
				score += 15
			if score > best:
				best = score
				choices.clear()
			if score == best:
				choices.append([f, i, plan])
	if choices:
		var pick = choices[_rng.randi_range(0, choices.size() - 1)]
		if g.act(pick[0], g.TREATY, pick[1], pick[2]):
			# Budget messages per recipient as well as per sender in a 16-seat room.
			for seat in [pick[0], pick[1]]:
				_contact_after[seat] = s.t + _rng.randi_range(60, 86)
			_pair_after[g.edge(pick[0], pick[1])] = s.t + _rng.randi_range(130, 175)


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
		if o[2] <= s.t or not g.alive(o[0]) or not g.alive(o[1]) or (s.beacon and o[3] == PEACE and s.t >= g.open_at):
			s.offers.erase(id)
		elif o[1] in bots:
			var simple = o[3] == GIFT or s.relations[id] <= -20
			var delay := 2 + hash([id, o[2], o[3]]) % (2 if simple else 6)
			if s.t < o[2] - TTL + delay:
				continue
			if not _wants(g, o, s.relations[id]) or not g.act(o[1], g.TREATY, o[0], ACCEPT):
				g.act(o[1], g.TREATY, o[0], DECLINE)
	if bots.is_empty():
		return
	if not _next_check:
		_rng.seed = g.rng.seed ^ 0x741ce
		_next_check = s.t + _rng.randi_range(26, 33)
	if s.t >= _next_check:
		_next_check = s.t + _rng.randi_range(10, 17)
		_initiative(g, bots)
