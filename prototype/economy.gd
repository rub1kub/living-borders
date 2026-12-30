extends RefCounted
## City upkeep is paid out of production. Reserves already earned are never
## confiscated. Surplus beyond the local storage target funds civic research.
const UNIT := 1000000

static func capacity(g, f: int) -> Vector3i:
	var connected: Array = g._network(f).towns
	var base := 22 + 2 * connected.size()
	var limits := Vector3i(base, base, base + 10)
	for b in g.s.works:
		if b.f == f and b.end <= g.s.t and b.home >= 0 and g._network(f).linked[b.home]:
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
	var p: Dictionary = g.s.f[f]
	var limits := capacity(g, f)
	p.g += amount(p, 0, food, limits.x, true)
	p.w += amount(p, 1, timber, limits.y, true)


static func production(g, f: int, v: Array, commit: bool) -> Array:
	var p: Dictionary = g.s.f[f]
	var limits := capacity(g, f)
	var towns: int = g._network(f).towns.size()
	var food_due := maxi(0, (towns - 1) / 2)
	var timber_due := maxi(0, (towns - 1) / 3)
	# A small capital can always recover from an empty store.
	return [
		amount(p, 0, maxi(2, v[0] - food_due), limits.x, commit),
		amount(p, 1, maxi(2, v[1] - timber_due), limits.y, commit)
	]
