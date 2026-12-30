extends RefCounted
## The host plans one road at a time. A snapshot carries only the current leg
## or stop, never the village stores used to settle a transaction.
const L = preload("res://i18n/catalog.gd")
const Economy = preload("res://economy.gd")
const FIRST := 9
const STAY := 13
const COOLDOWN := 75
const RETRY := 8
const MAX_TRAVEL := 42
const LIMIT := 4
const FIELDS = ["a", "b", "start", "end", "host", "item", "paid"]

var _legs := []
var _visits := {}
var _last := {}


func setup(g):
	g.s.nomads = []
	_legs.clear()
	_visits.clear()
	_last.clear()


func _safe(g, i: int) -> bool:
	if i == g.BEACON:
		return false
	var f: int = g.s.who[i]
	if f < 0 or not g.alive(f) or not g._network(f).linked[i]:
		return false
	return g.job_at(i).get("kind", -1) not in [g.MOVE, g.ATTACK]


# Find reachable trading partners on the current road graph. Prefer short
# journeys but give countries skipped by several caravans a turn.
func _plan(g, leg: Dictionary, start: int) -> bool:
	var parent := PackedInt32Array()
	parent.resize(g.adj.size())
	parent.fill(-1)
	parent[start] = start
	var distance := PackedInt32Array()
	distance.resize(g.adj.size())
	var queue := [start]
	var head := 0
	var best := 0x7fffffff
	var target := -1
	var booked := {}
	for other in _legs:
		if not is_same(other, leg) and other.goal >= 0:
			booked[other.goal] = true
	while head < queue.size():
		var i: int = queue[head]
		head += 1
		for j in g.adj[i]:
			if parent[j] != -1:
				continue
			parent[j] = i
			distance[j] = distance[i] + 1
			queue.append(j)
			var owner: int = g.s.who[j]
			if owner < 0 or owner == leg.source or not _safe(g, j):
				continue
			var score: int = distance[j] + 8 * _visits.get(owner, 0)
			if _last.get(owner, -COOLDOWN) + COOLDOWN > g.s.t:
				score += 16
			if booked.has(owner):
				score += 32
			if score < best:
				best = score
				target = j
	leg.route.clear()
	leg.goal = -1
	if target < 0:
		return false
	leg.goal = g.s.who[target]
	while target != start:
		leg.route.append(target)
		target = parent[target]
	return true


func _depart(g, row: Dictionary, leg: Dictionary):
	var at: int = row.b
	row.a = at
	row.start = g.s.t
	row.host = -1
	row.paid = 0
	if leg.route.is_empty() or leg.route.back() not in g.adj[at]:
		if not _plan(g, leg, at):
			row.end = g.s.t + RETRY
			return
	row.b = leg.route.pop_back()
	var length: float = g.positions[at].distance_to(g.positions[row.b])
	var speed: float = 11. + g.map_data.scale
	row.end = g.s.t + clampi(ceili(length / speed), 6, MAX_TRAVEL)


func _send(g, n: int):
	var f: int = posmod(g.map_data.seed + n * 4, g.seats)
	for step in g.seats:
		if g.alive(f):
			break
		f = (f + 1) % g.seats
	var home: int = g.capital(f)
	var row := {
		"a": home, "b": home, "start": g.s.t, "end": g.s.t, "host": -1,
		"item": int(not g.is_crop(home)), "paid": 0
	}
	var leg := {"source": f, "goal": -1, "route": []}
	g.s.nomads.append(row)
	_legs.append(leg)
	_depart(g, row, leg)


# A night's lodging earns one parcel. A trading bonus or an excess bundle
# at the local mill can fund a second. Never spend the player's reserves or
# the two parcels needed for the household's next delivery.
func _exchange(g, site: int, item: int) -> int:
	var f: int = g.s.who[site]
	var p: Dictionary = g.s.f[f]
	var village: Dictionary = g.s.villages[site]
	var limits := Economy.capacity(g, f)
	var other := 1 - item
	var gross := 1
	if g.perk(f, "trade") > 0:
		gross = 2
	elif (
		village.gifts[other] > 2 and Economy.stock(p, other) > limits[other]
		and Economy.stock(p, item) < limits[item]
	):
		village.gifts[other] -= 1
		gross = 2
	var paid := Economy.amount(p, item, gross, limits[item], true)
	if item == 0:
		p.g += paid
	else:
		p.w += paid
	# Like household deliveries, the public city counters record the cargo
	# unloaded locally. Only the owner receives the net treasury credit.
	village.received[item] += gross
	village.saved += gross
	return paid


func _arrive(g, row: Dictionary, leg: Dictionary):
	var at: int = row.b
	if row.a != row.b and leg.route.is_empty() and _safe(g, at) and g.s.who[at] == leg.goal:
		var f: int = leg.goal
		row.a = at
		row.start = g.s.t
		row.end = g.s.t + STAY
		row.host = f
		if _last.get(f, -COOLDOWN) + COOLDOWN <= g.s.t:
			row.paid = _exchange(g, at, row.item)
			_last[f] = g.s.t
			_visits[f] = _visits.get(f, 0) + 1
		leg.source = f
		leg.goal = -1
		return
	if row.host >= 0:
		row.item = int(not g.is_crop(at))
	_depart(g, row, leg)


func tick(g):
	var s = g.s
	if s.t < FIRST or s.winner >= 0:
		return
	var living: int = g.countries()
	if living < 2:
		return
	var desired := mini(LIMIT, ceili(living / 4.))
	for i in range(s.nomads.size() - 1, -1, -1):
		var row: Dictionary = s.nomads[i]
		if row.a != row.b and row.b not in g.adj[row.a]:
			# A relocated settlement can remove the road under a caravan.
			row.b = row.a
			_legs[i].route.clear()
			_depart(g, row, _legs[i])
		elif row.host >= 0 and (s.who[row.b] != row.host or not _safe(g, row.b)):
			_depart(g, row, _legs[i])
		elif s.t >= row.end:
			if i >= desired and row.a == row.b:
				s.nomads.remove_at(i)
				_legs.remove_at(i)
			else:
				_arrive(g, row, _legs[i])
	if s.nomads.size() < desired and s.t >= FIRST + s.nomads.size() * 9:
		_send(g, s.nomads.size())


func arrival(g, me: int) -> String:
	for row in g.s.nomads:
		if row.start == g.s.t and row.host == me and row.paid > 0 and g.s.who[row.b] == me:
			var key := "nomads.food" if row.item == 0 else "nomads.wood"
			return L.t(key) % [g.title(row.b), row.paid]
	return ""


# Plot positions are restored after the public state. Check ranges here;
# the renderer ignores roads no longer present in the local geometry.
func valid(data: Variant, g) -> bool:
	if not data is Array or data.size() > LIMIT:
		return false
	for row in data:
		if not row is Dictionary or row.size() != FIELDS.size():
			return false
		for key in FIELDS:
			if not row.get(key) is int:
				return false
		if (
			row.a < 0 or row.a >= g.positions.size() or row.b < 0 or row.b >= g.positions.size()
			or row.host < -1 or row.host >= g.seats or row.item not in [0, 1]
			or row.paid < 0 or row.paid > 2 or row.start < 0 or row.end <= row.start
			or row.end - row.start > MAX_TRAVEL or (row.host < 0 and row.paid != 0)
			or (row.host >= 0 and (row.a != row.b or row.b == g.BEACON))
		):
			return false
	return true


# A round felt tent, a woven teal belt and a wooden door. The same coloured
# cloth marks the wagon roof and the small pennant on ferry crossings.
const TENT = [
	"........oooo........",
	".......oaaaoo.......",
	"......oluufbao......",
	"....olluufbbbaoo....",
	"..olluufuffffbbaoo..",
	".oluufufffffbbbbaao.",
	"olllffffffbbbbbbbaao",
	"otttttttttdddddddddo",
	"ofbffbfboooobbbabaab",
	"olffffffoaaobbbbbabo",
	"obffffffornobbbbbbao",
	"obfbbfbfornobbaabbao",
	"otttttttornodddddddo",
	"oaaaaaaaoooobbbbaaao",
	".oooooooooooooooooo."
]
const DYES = {
	"o": Color("46372e"), "a": Color("936641"), "u": Color("fff1bd"),
	"l": Color("f8d899"), "f": Color("eac188"), "b": Color("ce9865"),
	"t": Color("497f76"), "d": Color("37645c"), "r": Color("995336"), "n": Color("643829")
}
var _tent: Texture2D
var _camp_sites := {}


func _felt() -> Texture2D:
	if _tent == null:
		var image := Image.create(20, TENT.size(), false, Image.FORMAT_RGBA8)
		for y in TENT.size():
			for x in TENT[y].length():
				var dye = TENT[y][x]
				if dye in DYES:
					image.set_pixel(x, y, DYES[dye])
		_tent = ImageTexture.create_from_image(image)
	return _tent


func _pitch(sea, site: int) -> Vector2:
	var home: Vector2 = sea.sites[site]
	var plan = sea.parish.spots[site]
	var houses: int = maxi(0, plan.target) if plan else 0
	var works: Array = sea.model.s.works
	var old: Array = _camp_sites.get(site, [])
	if old and old[0] == home and is_same(old[1], plan) and old[2] == houses and old[3] == works.size():
		return old[4]
	var blocked := [Rect2(home - Vector2(42, 43), Vector2(86, 51))]
	if plan:
		for marker in plan.marks:
			if marker.is_finite():
				blocked.append(Rect2(marker - Vector2(10, 14), Vector2(20, 19)))
		for i in houses:
			blocked.append(Rect2(plan.homes[i] - Vector2(7, 12), Vector2(14, 14)))
	for work in works:
		if work.pos.distance_squared_to(home) < 110. * 110.:
			blocked.append(Rect2(work.pos - Vector2(14, 26), Vector2(28, 29)))
	var borders: Array = sea.parish._borders(sea, site, home)
	var place := Vector2.INF
	for radius in [38., 48., 58., 68.]:
		for step in 20:
			var dir := Vector2.from_angle(PI * .5 + step * TAU / 20.)
			var p: Vector2 = (home + dir * radius).round()
			var footprint := Rect2(p - Vector2(11, 15), Vector2(23, 20))
			if blocked.any(func(obstacle): return obstacle.intersects(footprint)):
				continue
			if not sea.parish._room(p - Vector2(0, 5), Vector2(11, 10), borders):
				continue
			if not sea.parish._dry(sea, p, Vector2i(11, 5)):
				continue
			place = p
			break
		if place.is_finite():
			break
	if _camp_sites.size() >= 12:
		_camp_sites.clear()
	_camp_sites[site] = [home, plan, houses, works.size(), place]
	return place


func _camp(sea, site: int):
	var p := _pitch(sea, site)
	if not p.is_finite():
		# On a tiny island the traders stay at the gate.
		sea.sprite("cart", sea.sites[site] + Vector2(4, 3), DYES.u)
		return
	sea.shade(p, 11)
	sea.draw_texture(_felt(), p - Vector2(10, 15))
	if sea.detail < .8 or not sea.app.options.life:
		return
	var fire := p + Vector2(8, 4)
	sea.line(fire - Vector2(3, 0), fire + Vector2(3, 0), DYES.o, 2)
	sea.line(fire - Vector2(0, 1), fire - Vector2(0, 4), Color("dd6d39"), 3)
	sea.line(fire - Vector2(0, 1), fire - Vector2(0, 3 + sin(sea.clock * 7.)), Color("ffdb72"))
	sea.smoke(fire - Vector2(0, 4))
	sea.sprite("person0", p + Vector2(-5, 3), DYES.u, false)


func _road(sea, row: Dictionary):
	var road = sea.paths.get(sea.path_id(row.a, row.b))
	if not road or not sea.visible_world.intersects(road.bounds):
		return
	var u := clampf((sea.app.now() - row.start) / float(row.end - row.start), 0., 1.)
	var vehicle: int = sea.Freight.transfer(sea, road, row.a, u, -1, DYES.u)
	if vehicle == sea.Freight.RELAY:
		return
	var p: Vector2 = sea.point_on(road, row.a, u)
	if not sea.visible_world.has_point(p):
		return
	var left: bool = sea._faces_left(road, row.a, u)
	var facing := -1 if left else 1
	if vehicle == sea.Freight.SEA:
		sea.sprite("boat", p + Vector2.DOWN, DYES.u, left)
		var mast := p + Vector2(1 if left else -2, -19)
		sea.line(mast, mast - Vector2(4 * facing, 0), DYES.d)
		sea.line(mast + Vector2.DOWN, mast + Vector2(-6 * facing, 1), DYES.t)
		sea.line(mast + Vector2(-2 * facing, 2), mast + Vector2(-4 * facing, 2), DYES.u)
		return
	sea.shade(p, 7)
	sea.sprite("cart", p, Color.WHITE, left)
	var top := p - Vector2(4 * facing, 6)
	sea.line(top - Vector2(2, 0), top + Vector2(2, 0), DYES.d, 2)
	sea.line(top - Vector2(2, 1), top + Vector2(2, -1), DYES.t)
	sea.line(top - Vector2(1, 2), top + Vector2(1, -2), DYES.u)
	if sea.detail >= .8 and sea.app.options.life:
		var behind := maxf(0., u - 11. / road.steps)
		var q: Vector2 = sea.point_on(road, row.a, behind)
		if p.distance_squared_to(q) > 55 and not sea._water(Vector2i(q)):
			var frame := int(sea.clock * 4.) % 2
			sea.sprite("person" + str(frame), q, DYES.u, sea._faces_left(road, row.a, behind))


func draw(sea):
	if sea.overview or sea.detail < .55:
		return
	for row in sea.model.s.nomads:
		if row.a != row.b:
			_road(sea, row)
		elif row.host >= 0 and sea.visible_world.has_point(sea.sites[row.b]):
			_camp(sea, row.b)
