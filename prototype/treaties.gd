extends RefCounted
## Treaty commands and prices are shared by the host, the offer sheet and the bots.

const PEACE = 0
const FOOD = 1
const WOOD = 2
const GIFT = 3
const ACCEPT = 4
const DECLINE = 5
const ALLIANCE = 6
const DISSOLVE = 7
const BUY_FOOD = 8
const BUY_WOOD = 9
const SELL_FOOD = 10
const SELL_WOOD = 11
const TRIBUTE = 12
const GOLD_GIFT = 13
const WAR = 14
const LAST = WAR
const TTL = 16
const NOTICE = 12
const DURATION = {PEACE: 60, ALLIANCE: 180, TRIBUTE: 90}
# The sender pays positive amounts and receives negative amounts (food, wood, gold).
const COST = {
	PEACE: Vector3i.ZERO,
	FOOD: Vector3i(4, -4, 0),
	WOOD: Vector3i(-4, 4, 0),
	GIFT: Vector3i(3, 0, 0),
	ALLIANCE: Vector3i.ZERO,
	BUY_FOOD: Vector3i(-5, 0, 3),
	BUY_WOOD: Vector3i(0, -5, 3),
	SELL_FOOD: Vector3i(5, 0, -3),
	SELL_WOOD: Vector3i(0, 5, -3),
	TRIBUTE: Vector3i(0, 0, 4),
	GOLD_GIFT: Vector3i(0, 0, 3)
}

# Bot initiative is host-local. These limits never prevent a player's offer.
var _rng := RandomNumberGenerator.new()
var _next_check := 0
var _contact_after := {}
var _pair_after := {}
var _after_battle := []


func setup(g):
	_after_battle.clear()
	g.s.relations = {}
	g.s.alliances = {}
	g.s.wars = {}
	for a in g.seats:
		for b in range(a + 1, g.seats):
			g.s.relations[g.edge(a, b)] = 0


func _trust(s, id, change):
	s.relations[id] = clampi(s.relations[id] + change, -100, 100)


# A reply is bound to the offer the client saw, including its direction and deadline.
func terms(g, f: int, i: int, opt: int) -> PackedInt64Array:
	if opt in [ACCEPT, DECLINE]:
		return PackedInt64Array(g.s.offers.get(g.edge(f, i), []))
	return PackedInt64Array()


static func duration(g, opt: int) -> int:
	var seconds: int = DURATION[opt]
	return clampi(g.open_at - g.s.t, 0, seconds) if g.s.beacon else seconds


static func affordable(p: Dictionary, cost: Vector3i) -> bool:
	return p.g >= cost.x and p.w >= cost.y and p.gold >= cost.z


# An alliance is a bilateral pact. It never changes victory, chat or team membership.
func alliance(g, f: int, i: int) -> bool:
	if g.s.alliances.is_empty() or g.s.teams:
		return false
	var pact: Array = g.s.alliances.get(g.edge(f, i), [])
	return (
		not pact.is_empty() and pact[2] > g.s.t and g.alive(f) and g.alive(i)
		and g.countries() >= 3 and g.s.winner < 0
	)


func support(g, f: int) -> int:
	for pact in g.s.alliances.values():
		if (pact[0] == f or pact[1] == f) and alliance(g, pact[0], pact[1]):
			return 1
	return 0


func notice(g, id: int) -> int:
	var deadline: int = mini(g.s.alliances[id][2], g.s.t + NOTICE)
	# Ending a pact must not shorten a previously signed truce.
	return maxi(deadline, g.s.truce.get(id, 0)) - g.s.t


func _dissolve(g, f: int, i: int, id: int) -> bool:
	if not alliance(g, f, i):
		return false
	g.s.truce[id] = g.s.t + notice(g, id)
	g.s.alliances.erase(id)
	g.s.offers.erase(id)
	_trust(g.s, id, -25)
	g.note("event.alliance_end", [g.capital(f), g.capital(i)])
	return true


func _pact(g, f: int, i: int, id: int, opt: int):
	g.s.wars.erase(id)
	var deadline = g.s.t + duration(g, opt)
	if opt == ALLIANCE:
		g.s.alliances[id] = [f, i, deadline]
	else:
		g.s.truce[id] = deadline
	for j in g.s.jobs.duplicate():
		var target = g.s.who[j.b]
		if j.kind == g.ATTACK and target >= 0 and g.edge(j.f, target) == id:
			g.cancel(j, true)
	g.note("event.alliance" if opt == ALLIANCE else "event.truce", [g.capital(f), g.capital(i)])


func act(g, f, i, opt):
	var s = g.s
	if opt < PEACE or opt > LAST or f == i or not g.alive(f) or not g.alive(i):
		return false
	if opt == WAR:
		if not g.can_declare(f, i):
			return false
		var pair: int = g.edge(f, i)
		s.offers.erase(pair)
		s.wars[pair] = [f, i, s.t]
		_trust(s, pair, -30)
		g.note("event.war", [g.capital(f), g.capital(i)])
		return true
	if s.winner >= 0 or g.countries() < 3:
		return false
	var id = g.edge(f, i)
	if opt == DISSOLVE:
		return _dissolve(g, f, i, id)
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
	if opt in DURATION:
		if duration(g, opt) == 0:
			return false
		if opt == ALLIANCE:
			if s.teams or alliance(g, f, i):
				return false
		elif g.peace(f, i):
			return false
	var sender = s.f[i if accepting else f]
	var recipient = s.f[f if accepting else i]
	var cost: Vector3i = COST[opt]
	# No escrow. Check both balances atomically when accepting.
	if not affordable(sender, cost):
		return false
	if not accepting:
		s.offers[id] = [f, i, s.t + TTL, opt]
		return true
	if not affordable(recipient, -cost):
		return false
	s.offers.erase(id)
	sender.g -= cost.x
	sender.w -= cost.y
	sender.gold -= cost.z
	recipient.g += cost.x
	recipient.w += cost.y
	recipient.gold += cost.z
	if opt in DURATION:
		_pact(g, f, i, id, opt)
	_trust(s, id, 25 if opt in [GIFT, GOLD_GIFT] else 12 if opt in DURATION else 15)
	return true


# A clear lead on the map or control over the approaches to the Beacon.
# There is no designated enemy when the leading countries are neck and neck.
func leader(g) -> int:
	if g.s.beacon and g.s.t >= g.open_at:
		return g.s.who[g.BEACON]
	if g.s.t < g.peace_until:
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
	var sender = offer[0]
	var bot = offer[1]
	var kind = offer[3]
	var p = g.s.f[bot]
	match kind:
		GIFT, GOLD_GIFT:
			return true
		PEACE, ALLIANCE, TRIBUTE:
			var rival := leader(g)
			# Do not throw away an imminent capture for a routine request.
			var siege = g.job_at(g.capital(sender))
			if siege.get("kind", -1) == g.ATTACK and siege.f == bot:
				return false
			if rival == sender:
				return false
			var common = rival >= 0 and rival != bot
			if kind == ALLIANCE:
				return trust >= 20 or (common and trust >= 0)
			if kind == TRIBUTE:
				return trust > -50 or g.count(sender) >= g.count(bot) + 2
			if common and trust > -50:
				return true
			var pressure = g.count(sender) - g.count(bot)
			return trust >= 20 or (trust > -20 and pressure >= -1) or pressure > 2
		FOOD, WOOD:
			var surplus = p.w - p.g if kind == FOOD else p.g - p.w
			return surplus >= (8 if trust <= -20 else -1 if trust >= 20 else 3)
		BUY_FOOD, BUY_WOOD:
			# The other country is buying from us. Keep reserves for construction.
			var stock = p.g if kind == BUY_FOOD else p.w
			return stock >= (14 if trust <= -20 else 9 if trust >= 20 else 11)
		SELL_FOOD, SELL_WOOD:
			var stock = p.g if kind == SELL_FOOD else p.w
			return stock < (3 if trust <= -20 else 9 if trust >= 20 else 6) and p.gold >= 5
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
			elif (
				not s.teams and not alliance(g, f, i) and duration(g, ALLIANCE) > TTL
				and (trust >= 20 or (common and trust >= 0 and i in neighbors))
			):
				plan = ALLIANCE
				score = 75
			elif common and can_pause and trust > -50:
				# Give both sides a chance to stop a runaway neighbour.
				plan = PEACE
				score = 70
			elif trust <= -20:
				continue
			elif can_pause and p.gold >= 7 and attacked.get(f, -1) == i:
				plan = TRIBUTE
				score = 60
			elif p.gold >= 7 and mini(p.g, p.w) < 4:
				plan = BUY_FOOD if p.g < p.w else BUY_WOOD
				score = 30
			elif p.gold < 4 and maxi(p.g, p.w) >= 12:
				plan = SELL_FOOD if p.g > p.w else SELL_WOOD
				score = 30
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


func _close_talks(g) -> bool:
	var s = g.s
	var broken := false
	if s.winner < 0 and (s.truce or s.alliances):
		var survivors := []
		for f in g.seats:
			if g.alive(f):
				survivors.append(f)
		if survivors.size() == 2 and not g.allied(survivors[0], survivors[1]):
			var pair: int = g.edge(survivors[0], survivors[1])
			var pact: Array = s.alliances.get(pair, [])
			broken = s.truce.get(pair, 0) > s.t or (not pact.is_empty() and pact[2] > s.t)
	s.offers.clear()
	s.truce.clear()
	s.alliances.clear()
	if broken:
		g.note("event.duel_peace")
	return broken


func _answer(g, offer: Array):
	var id: int = g.edge(offer[0], offer[1])
	if not _wants(g, offer, g.s.relations[id]) or not g.act(offer[1], g.TREATY, offer[0], ACCEPT):
		g.act(offer[1], g.TREATY, offer[0], DECLINE)


func _stops_siege(g, offer: Array) -> bool:
	if offer[3] not in DURATION:
		return false
	for side in 2:
		var battle: Dictionary = g.job_at(g.capital(offer[side]))
		if battle.get("kind", -1) == g.ATTACK and battle.f == offer[1 - side] and battle.end <= g.s.t:
			return true
	return false


# Resolve just the offers held during this tick. A last capital falling
# cancels them before anyone pays, even if an AI reply was due right now.
func after_battles(g, fallen: bool) -> bool:
	if fallen and g.countries() < 3:
		_after_battle.clear()
		return _close_talks(g)
	for offer in _after_battle:
		if g.alive(offer[0]) and g.alive(offer[1]) and g.s.offers.get(g.edge(offer[0], offer[1])) == offer:
			_answer(g, offer)
	_after_battle.clear()
	return false


func tick(g, bots):
	var s = g.s
	_after_battle.clear()
	var countries: int = g.countries()
	if countries < 3 or s.winner >= 0:
		if s.offers or s.truce or s.alliances:
			_close_talks(g)
		return
	for id in s.alliances.keys():
		var pact = s.alliances[id]
		if not alliance(g, pact[0], pact[1]):
			s.alliances.erase(id)
			g.note("event.alliance_end", [g.capital(pact[0]), g.capital(pact[1])])
	for id in s.truce.keys():
		if s.truce[id] <= s.t:
			s.truce.erase(id)
	var capitals_due := 0
	for j in s.jobs:
		if j.kind != g.ATTACK:
			continue
		var owner = s.who[j.b]
		if owner >= 0 and j.end <= s.t and j.b == g.capital(owner):
			capitals_due += 1
		if j.start == s.t - 1 and owner >= 0 and owner != j.f:
			_trust(s, g.edge(j.f, owner), -30)
	for id in s.offers.keys():
		var o = s.offers[id]
		if o[2] <= s.t or not g.alive(o[0]) or not g.alive(o[1]) or (o[3] in DURATION and duration(g, o[3]) == 0):
			s.offers.erase(id)
		elif o[1] in bots:
			var simple = o[3] in [GIFT, GOLD_GIFT] or s.relations[id] <= -20
			var delay := 2 + hash([id, o[2], o[3]]) % (2 if simple else 6)
			if s.t < o[2] - TTL + delay:
				continue
			# A truce between belligerents can still stop their own battle.
			if countries - capitals_due < 3 and not _stops_siege(g, o):
				_after_battle.append(o)
			else:
				_answer(g, o)
	if bots.is_empty():
		return
	if not _next_check:
		_rng.seed = g.rng.seed ^ 0x741ce
		_next_check = s.t + _rng.randi_range(26, 33)
	if s.t >= _next_check:
		_next_check = s.t + _rng.randi_range(10, 17)
		_initiative(g, bots)
