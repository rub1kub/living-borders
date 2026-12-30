extends RefCounted
## Optional production. Units in a manual queue are paid for immediately.
## Only the owner receives the order book. Completed ships enter the public fleet.
const Works = preload("res://works.gd")
enum { SQUAD, ARTILLERY, SHIP }
enum { ADD, CANCEL, AUTO_ON, AUTO_OFF }
enum { OPEN, AT_LIMIT, BOOKED, QUEUE_FULL }
const PLANTS := [Works.BARRACKS, Works.BATTERY, Works.SHIPYARD]
const SECONDS := [8, 18, 24]
const GOLD := [1, 3, 4]
const FOOD := [2, 0, 0]
const WOOD := [0, 4, 6]
const MAX_QUEUE := 3
const SUPPORT := 2


static func create() -> Array:
	var lines := []
	for i in PLANTS.size():
		lines.append({"quantity": 0, "end": 0, "repeat": false})
	return lines


static func valid(lines: Variant) -> bool:
	if not lines is Array or lines.size() != PLANTS.size():
		return false
	for line in lines:
		if not line is Dictionary or not line.has_all(["quantity", "end", "repeat"]):
			return false
		if not (line.quantity is int and line.end is int and line.repeat is bool):
			return false
		if line.has("finished") and (not line.finished is int or line.finished < 0):
			return false
		if line.quantity < 0 or line.quantity > MAX_QUEUE or line.end < 0 or (line.end == 0) != (line.quantity == 0):
			return false
	return true


static func ready(g, f: int, kind: int) -> int:
	match kind:
		SQUAD: return g.s.f[f].u
		ARTILLERY: return g.s.f[f].artillery
		_: return g.fleet.extra_count(g, f)


static func limit_of(g, f: int, kind: int, facilities: int) -> int:
	if kind == SQUAD:
		return g.cap(f)
	return facilities * 2 if kind == ARTILLERY else facilities


# The queue and the army reserve are different limits. Paid orders
# already reserve the remaining spaces, even before their timer expires.
static func blocker(quantity: int, amount: int, cap: int) -> int:
	if amount >= cap:
		return AT_LIMIT
	if quantity >= cap - amount:
		return BOOKED
	return QUEUE_FULL if quantity >= MAX_QUEUE else OPEN


static func affordable(p: Dictionary, kind: int, automatic := false) -> bool:
	# Automatic orders leave funds for food, expansion and defence.
	return (
		p.gold >= GOLD[kind] + (2 if automatic else 0)
		and (not FOOD[kind] or p.g >= FOOD[kind] + (4 if automatic else 0))
		and (not WOOD[kind] or p.w >= WOOD[kind] + (4 if automatic else 0))
	)


static func _pay(p: Dictionary, kind: int, amount: int):
	p.gold -= GOLD[kind] * amount
	p.g -= FOOD[kind] * amount
	p.w -= WOOD[kind] * amount


static func order(g, f: int, kind: int, op: int) -> bool:
	if kind < 0 or kind >= PLANTS.size() or op not in [ADD, CANCEL, AUTO_ON, AUTO_OFF]:
		return false
	var p: Dictionary = g.s.f[f]
	var line: Dictionary = p.production[kind]
	if op == CANCEL:
		if not line.quantity:
			return false
		_pay(p, kind, -1)
		line.quantity -= 1
		if not line.quantity:
			line.end = 0
		line.repeat = false
		return true
	if op == AUTO_OFF:
		if not line.repeat:
			return false
		line.repeat = false
		return true
	var facilities := Works.count(g, f, PLANTS[kind])
	if not facilities:
		return false
	if op == AUTO_ON:
		if line.repeat:
			return false
		line.repeat = true
		return true
	var limit := limit_of(g, f, kind, facilities)
	if blocker(line.quantity, ready(g, f, kind), limit) != OPEN or not affordable(p, kind):
		return false
	_pay(p, kind, 1)
	if not line.quantity:
		line.end = g.s.t + SECONDS[kind]
	line.quantity += 1
	return true


static func tick(g, f: int):
	var p: Dictionary = g.s.f[f]
	for kind in PLANTS.size():
		var line: Dictionary = p.production[kind]
		if not line.repeat and not line.quantity:
			continue
		var facilities := Works.count(g, f, PLANTS[kind])
		if not facilities:
			# No silent spending after a capture, even if the town is reclaimed.
			_pay(p, kind, -line.quantity)
			line.quantity = 0
			line.end = 0
			line.repeat = false
			continue
		if line.quantity and line.end <= g.s.t:
			# Regular recruitment may have filled the reserve in the meantime.
			# Keep the paid order until a berth becomes free or the player cancels.
			if ready(g, f, kind) >= limit_of(g, f, kind, facilities):
				continue
			match kind:
				SQUAD:
					p.u += 1
				ARTILLERY:
					p.artillery += 1
				SHIP:
					if not g.fleet.launch_extra(g, f):
						continue
			line.finished = g.s.t
			line.quantity -= 1
			line.end = g.s.t + SECONDS[kind] if line.quantity else 0
		if not line.quantity and line.repeat and affordable(p, kind, true):
			order(g, f, kind, ADD)
