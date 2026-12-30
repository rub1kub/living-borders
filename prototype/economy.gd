extends RefCounted
## City upkeep is paid out of production. Reserves already earned are never
## confiscated. Surplus beyond the local storage target funds civic research.
const UNIT := 1000000

static func capacity(g, f: int, at: int = -1) -> Vector3i:
	var connected: Array = g._network(f).towns
	var base := 22 + 2 * connected.size()
	var limits := Vector3i(base, base, base + 10)
	for b in g.s.works:
		if b.f == f and b.end <= (g.s.t if at < 0 else at) and b.home >= 0 and g._network(f).linked[b.home]:
			match b.kind:
				2: limits += Vector3i(6, 12, 0)
				6: limits.z += 12
				11: limits.x += 12
	return limits


static func stock(p: Dictionary, k: int) -> int:
	return p.g if k == 0 else p.w if k == 1 else p.gold


static func amount(p: Dictionary, k: int, gross: int, limit: int, commit := false) -> int:
	if gross <= 0:
		return 0
	# Fast-forward full-value units, then group exactly enough units for
	# each credit before recalculating storage pressure. This is equivalent
	# to sending gross packets of one, including the fixed-point remainder.
	var initial := stock(p, k)
	var credited := clampi(limit + 1 - initial, 0, gross)
	var remaining := gross - credited
	var carry: int = p.carry[k]
	while remaining > 0:
		var surplus := initial + credited - limit
		var scale := 1. + surplus / 19.
		var part := maxi(1, roundi(UNIT / (scale * scale)))
		var batch := mini(remaining, (UNIT - carry + part - 1) / part)
		remaining -= batch
		carry += part * batch
		if carry >= UNIT:
			carry -= UNIT
			credited += 1
	if commit:
		p.carry[k] = carry
		p.civic += gross - credited
	return credited


static func receive(g, f: int, food: int, timber: int):
	if food + timber == 0:
		return
	deposit(g.s.f[f], capacity(g, f), food, timber)


static func deposit(p: Dictionary, limits: Vector3i, food: int, timber: int):
	p.g += amount(p, 0, food, limits.x, true)
	p.w += amount(p, 1, timber, limits.y, true)


static func upkeep(g, f: int, v: Array) -> Array:
	var towns: int = g._network(f).towns.size()
	var food_due := maxi(0, (towns - 1) / 2)
	var timber_due := maxi(0, (towns - 1) / 3)
	# A small capital can always recover from an empty store.
	return [maxi(2, v[0] - food_due), maxi(2, v[1] - timber_due)]


# A paid squad takes its slot on completion. Two queued orders can finish
# before the next harvest. An overdue order can resume on the next tick.
static func _ready_squads(g, f: int, p: Dictionary, at: int) -> int:
	var line: Dictionary = p.production[g.Muster.SQUAD]
	if not line.quantity or line.end > at or not g.Works.count(g, f, g.Works.BARRACKS, at):
		return 0
	var first := maxi(line.end, g.s.t + int(at > g.s.t))
	return mini(line.quantity, 1 + (at - first) / g.Muster.SECONDS[g.Muster.SQUAD])


# Quote and settle the same collection in the same order. A preview owns
# its inventory, fractional carry and timers. It never advances the world,
# presumes a future capture, or counts a caravan that has not arrived.
static func collect(g, f: int, preview := false) -> Dictionary:
	var at: int = g.s.t
	var p: Dictionary = g.s.f[f]
	var before := Vector3i.ZERO
	var info := {}
	if preview:
		at += g.INCOME - at % g.INCOME
		p = p.duplicate()
		for field in ["harvest", "carry", "production"]:
			p[field] = p[field].duplicate(true)
		before = Vector3i(p.g, p.w, p.gold)
		info.science = g.Chronicle.research(g, f, at).surplus
	var limits := capacity(g, f, at)
	var trades: int = g.Chronicle.collect(g, f, p, at, limits)
	var gold: int = g.gold_output(f, at, p)
	var crops: Array = g.material_output(f, at)
	if preview:
		info.barter = trades
		info.exchange = Vector3i(p.g, p.w, p.gold) - before
		info.limits = limits
		info.gross = Vector3i(crops[0], crops[1], gold)
	p.gold += amount(p, 2, gold, limits.z, true)
	deposit(p, limits, crops[0], crops[1])
	for k in 2:
		p.harvest[k] = (p.harvest[k] + g.s.area[f][k]) % g.frontier.harvest_threshold
	# Muster.tick delivers prepaid orders. Leave the slots they need,
	# apply free recruits, then buy a squad only if there is still room.
	var cap: int = g.cap(f, at, p)
	var room := maxi(0, cap - p.u)
	var ready := mini(room, _ready_squads(g, f, p, at))
	p.u += mini(room - ready, g.free_recruits(f, p, at))
	var recruit: bool = p.u + ready < cap and p.g >= 4
	if recruit:
		p.g -= 2
		p.u += 1
	if preview:
		info.hire = 2 if recruit else 0
		info.net = Vector3i(p.g, p.w, p.gold) - before
		info.kept = info.net - info.exchange + Vector3i(info.hire, 0, 0)
		info.after = Vector3i(p.g, p.w, p.gold)
		info.queued = ready
		info.free = p.u - g.s.f[f].u - int(recruit)
		info.after_units = p.u + ready
		info.cap = cap
		info.full = info.after_units >= cap
	return info
