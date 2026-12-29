extends RefCounted
## Match-local council. Decisions only use the bot's hand, its economy,
## public territory and orders. Every action goes through player rules.
enum { PIONEER, STEWARD, WARDEN, PILOT }
const Works = preload("res://works.gd")
const WORK_DELAY := [96, 73, 86, 79]
const WOOD_RESERVE := 10
const RAID_FROM := [82, 140, 128, 105]
const SIEGE_FROM := [135, 175, 160, 150]


# Private to the match host. An order can be in flight across multiple turns.
class Memory:
	var ready := 0
	var next_work := 0
	var projects := 0
	var draft := -1
	var pick_at := 0
	var objective := -1
	var closest := 0
	var rethink := 0
	var flank_until := 0
	var front := -1
	var holder := -2
	var respond_at := 0
	var raids := {}
	var failures := {}
	var aggressors := {}
	var rival := -1
	var press_until := 0
	var siege_until := 0


var styles = []
var _memory := []
var _rng := RandomNumberGenerator.new()
var _routes := {}
var _route_revision := -1


func _setup(g):
	# Planning a different number of candidate actions must not shuffle the deck.
	_rng.seed = g.rng.seed ^ 0x51a77
	# Deal all four styles once before allowing a repeat in a larger lobby.
	var bag = []
	for f in g.seats:
		if bag.is_empty():
			bag = [PIONEER, STEWARD, WARDEN, PILOT]
		styles.append(bag.pop_at(_rng.randi_range(0, bag.size() - 1)))
		_memory.append(Memory.new())


func _distances(g, destination: int) -> PackedInt32Array:
	# Share the reverse searches between seats. Founding or moving a town
	# can change the road network without changing the site count.
	if _route_revision != g.plot_revision:
		_routes.clear()
		_route_revision = g.plot_revision
	if _routes.has(destination):
		return _routes[destination]
	var hops := PackedInt32Array()
	hops.resize(g.adj.size())
	hops.fill(g.adj.size())
	hops[destination] = 0
	var queue := [destination]
	var cursor = 0
	while cursor < queue.size():
		var via = queue[cursor]
		cursor += 1
		for site in g.adj[via]:
			# The Beacon never connects towns, even when it is enabled.
			if site != g.BEACON and hops[site] == g.adj.size():
				hops[site] = hops[via] + 1
				queue.append(site)
	_routes[destination] = hops
	return hops


func _nearest(net: Array, hops: PackedInt32Array) -> int:
	var remaining := hops.size()
	for i in net:
		remaining = mini(remaining, hops[i])
	return remaining


func _objective(g, f, m: Memory, net: Array, leader: int) -> int:
	# Measure from the connected frontier, not between the two capitals.
	# Keep advancing on the chosen front until another offers a clear advantage.
	var best := -INF
	var target := -1
	for enemy in g.seats:
		if enemy == f or not g.alive(enemy) or g.peace(f, enemy):
			continue
		var city: int = g.capital(enemy)
		var distance := _nearest(net, _distances(g, city))
		var score: int = -12 * distance - 2 * g.defence(city)
		if enemy == m.objective:
			score += 18
		if enemy == leader:
			score += 14
		if m.aggressors.get(enemy, {}).get("until", 0) > g.s.t:
			score += 24
		elif g.s.relations[g.edge(f, enemy)] >= 20:
			score -= 22
		if score > best:
			best = score
			target = enemy
	if m.objective != target:
		m.objective = target
		m.closest = 0
		m.flank_until = 0
	return target


func _flank(g, m: Memory, style, net: Array, hops: PackedInt32Array, distance: int) -> bool:
	# On an archipelago, endlessly retaking one bridge can be worse than
	# opening a new road. Commit for a while instead of rerolling every order.
	var t: int = g.s.t
	if distance <= 1:
		m.flank_until = 0
		m.closest = 0
		return false
	if t < m.flank_until:
		return true
	if not m.closest or distance < m.closest:
		m.closest = distance
		m.rethink = t + [95, 58, 78, 110][style] + _rng.randi_range(0, 20)
	if t < m.rethink:
		return false
	for town in net:
		if hops[town] == distance:
			m.front = town
			break
	# A distant front needs a sustained detour, not just time for one crossing.
	m.flank_until = t + _rng.randi_range(36, 64) + mini(150, distance * 7)
	m.closest = 0
	return true


func turn(g, f):
	if not g.alive(f) or g.s.winner >= 0:
		return
	if styles.is_empty():
		_setup(g)
	var style = styles[f]
	var s = g.s
	var m: Memory = _memory[f]
	if m.ready == 0:
		# Also allow time to take over a disconnected player's seat.
		m.ready = s.t + _rng.randi_range(2, 4)
		m.next_work = maxi(m.ready + 4, 4 * g.INCOME + (7 * f) % 23)
	if s.t < m.ready:
		return
	if s.f[f].hand and m.draft != s.f[f].draft:
		m.draft = s.f[f].draft
		m.pick_at = s.t + _rng.randi_range(2, 7)
	if _defend(g, f, style, m):
		return
	if s.f[f].hand and s.t >= m.pick_at:
		_draft(g, f, style)
		return
	if s.beacon and s.t >= g.open_at and m.holder != s.who[g.BEACON]:
		m.holder = s.who[g.BEACON]
		# React to a change of control, with a head start for pilots at a landing.
		m.respond_at = s.t + _rng.randi_range(2, 4 if style == PILOT else 7)
		if g.BEACON in g._network(f).nearby:
			g.timers[f] = m.respond_at
	if s.t < g.timers[f]:
		# Stagger local projects without delaying a defence, draft or campaign.
		if s.t >= m.next_work and m.projects < (2 if g.map_data.scale == 1 else 4):
			m.next_work = s.t + 23
			if _commission(g, f, style):
				m.next_work = s.t + WORK_DELAY[style]
				m.projects += 1
		return
	_recall(g, f, m)
	g.timers[f] = s.t + g.BOT_DELAY + _rng.randi_range(-3, 5)
	_plan(g, f, style, m)


func _commission(g, f: int, style: int) -> bool:
	var s = g.s
	var p = s.f[f]
	# Keep enough for a ferry settlement, recruitment and the next orders.
	if p.g < 8 or p.w < WOOD_RESERVE + Works.COST[Works.MILL]:
		return false
	var capital: int = g.capital(f)
	var towns: Array = g._network(f).towns
	if towns.size() < 2 or g.job_at(capital).get("kind", -1) == g.ATTACK:
		return false
	var built := {}
	var count := 0
	var forts := 0
	for b in s.works:
		if b.f != f:
			continue
		count += 1
		forts += int(b.kind == Works.FORT)
		if b.end > s.t or count >= mini(4, 1 + towns.size() / 5):
			return false
		built[b.home] = true
	var options := []
	var winter: bool = g.family(f, 0) > 0
	var income: Array = g.income(f)
	var gap: int = income[0] - income[1]
	var industry := Works.MILL if gap < 0 else Works.STORE
	for i in towns:
		if built.has(i) or g.job_at(i).get("kind", -1) == g.ATTACK:
			continue
		var port: bool = s.beacon and g.BEACON in g.adj[i]
		var border := false
		var crossings := 0
		for n in g.adj[i]:
			if n == g.BEACON:
				if not s.beacon:
					continue
			elif g.allied(f, s.who[n]):
				continue
			elif s.who[n] >= 0 and not g.peace(f, s.who[n]):
				border = true
			# Only this town's outgoing ferries benefit from the shipyard.
			if not winter and g.cross(i, n) and not g.iced(i, n) and g.route(f, n) == i:
				crossings += 1
		if crossings:
			var priority: int = [35, 22, 20, 56][style] + 5 * crossings + 10 * int(port)
			options.append([priority, i, Works.SHIPYARD])
		var exposed: bool = border or port or (i == capital and style == WARDEN)
		if forts < (1 if towns.size() < 10 else 2) and exposed:
			var defence: int = g.defence(i)
			if defence < 7 and not Works.assigned(g, f, i, Works.FORT):
				var priority: int = [31, 30, 55, 27][style] + 12 * int(border) + 8 * int(port)
				options.append([priority - defence, i, Works.FORT])
		if i == capital and (style == STEWARD or absi(gap) >= 5):
			options.append([49 if style == STEWARD else 17, i, industry])
	options.sort_custom(func(a, b): return a[0] > b[0])
	for k in mini(4, options.size()):
		var option = options[k]
		if p.w >= WOOD_RESERVE + Works.COST[option[2]] and _place_work(g, f, option[1], option[2]):
			return true
	return false


func _place_work(g, f: int, town: int, kind: int) -> bool:
	# Sample the district and adjoining fields, never the whole ownership grid.
	# Each full quote also checks other towns, jobs and the exact shoreline.
	var grid = g.frontier.grid
	var origin: Vector2 = g.positions[town]
	var phase := float((g.s.t + town) % 31) * .17
	var attempts := 0
	for radius in [36.5, 46., 69.]:
		for n in 16:
			var dir := Vector2.from_angle(phase + n * TAU / 16.)
			var idx: int = grid.index_of(origin + dir * radius)
			if idx < 0 or g.s.land[idx] != f + 1:
				continue
			var point: Vector2 = grid.center(idx)
			# A fallen city's district may become vacant while its works
			# remain. Leave room to resettle it, especially on a sole ferry.
			if point.distance_squared_to(origin) < 36. * 36.:
				continue
			if kind == Works.SHIPYARD:
				var shore := false
				for side in [dir, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
					var water: int = grid.index_of(point + side * 30.)
					if water >= 0 and grid.site(water) < 0:
						shore = true
						break
				if not shore:
					continue
			var q = Works.quote(g, f, kind, point)
			if not q.err and q.a == town and g.s.f[f].w - q.w >= WOOD_RESERVE:
				# A nearby free slot need not have a direct road to this town.
				var blocks := false
				for site in g.positions.size():
					if site != g.BEACON and point.distance_squared_to(g.positions[site]) < 36. * 36.:
						blocks = true
						break
				if not blocks:
					return g.work(f, kind, point)
			attempts += 1
			if attempts >= 3:
				return false
	return false


func _recall(g, f, m: Memory):
	for site in m.raids.keys():
		var raid = m.raids[site]
		if g.s.t < raid.end:
			continue
		m.raids.erase(site)
		var owner = g.s.who[site]
		if owner == f:
			m.failures.erase(site)
			# Follow a breakthrough while the same front is still open.
			m.rival = raid.enemy
			m.press_until = g.s.t + 38
		elif owner >= 0 and owner == raid.enemy and not g.peace(f, owner):
			var delay := _rng.randi_range(20, 33)
			var previous = m.failures.get(site, {})
			if previous.get("origin", -1) == raid.origin and previous.enemy == owner:
				delay += 24
			if not g.s.beacon and site == g.capital(owner):
				m.siege_until = g.s.t + 150
			m.failures[site] = {"enemy": owner, "origin": raid.origin, "retry": g.s.t + delay}
	for site in m.failures.keys():
		var loss = m.failures[site]
		if g.s.who[site] != loss.enemy or g.s.t > loss.retry + 60:
			m.failures.erase(site)


func _plan(g, f, style, m: Memory):
	var s = g.s
	var wide = g.map_data.scale >= 6
	var capital = g.capital(f)
	var network = g._network(f)
	var net: Array = network.towns
	var nearby = g.reach(f)
	var ports = g.adj[g.BEACON] if s.beacon else []
	var holder = s.who[g.BEACON] if s.beacon else -1
	var holding = holder == f
	var duel = g.countries() == 2
	var leader = holder if duel else g.treaties.leader(g)
	var target := -1 if s.beacon else _objective(g, f, m, net, leader)
	var destination: int = g.BEACON if s.beacon else g.capital(target)
	var hops := _distances(g, destination) if destination >= 0 else PackedInt32Array()
	var remaining := _nearest(net, hops) if destination >= 0 else 0
	var advantage = wide and target >= 0 and net.size() >= 20 and net.size() * 4 > g.count(target) * 5
	var flanking = target >= 0 and not advantage and _flank(g, m, style, net, hops, remaining)
	var landing = s.beacon and remaining == 1
	# A contested road needs time for at least one detour or second attempt.
	var urgent = target >= 0 and s.t >= 60
	if s.beacon:
		urgent = s.t + remaining * g.BOT_DELAY >= g.open_at - (65 if wide else 30)
	var inc = g.income(f)
	var action = []
	var best = 0.0
	var threat = g.job_at(capital)
	var under_attack = threat.get("kind", -1) == g.ATTACK and s.t >= threat.start + 2
	var supply = []
	if holder >= 0 and not holding:
		var enemy_net = g.connected(holder)
		for i in ports:
			if i in enemy_net:
				supply.append(i)
	var reserve = 2 if holding or under_attack or style == WARDEN or (landing and urgent) else 0
	# Reconnect stranded settlements first. Towns cut off by an attack cannot
	# pay income or support a landing, but they still belong to the country.
	var reconnect = {}
	if wide and net.size() < g.count(f):
		var linked = network.linked
		for village in s.who.size():
			if s.who[village] != f or linked[village] or village == g.BEACON:
				continue
			for via in g.adj[village]:
				if s.who[via] != f and via != g.BEACON:
					var weight = 56 if destination >= 0 and hops[village] < remaining else 17
					reconnect[via] = maxi(reconnect.get(via, 0), weight)
	# In a network with an edge each town is already its neighbour's target.
	if net.size() == 1:
		nearby.append(capital)
	for i in nearby:
		if g.job_at(i):
			continue
		var owner = s.who[i]
		var opt = 0
		var kind = g.ATTACK
		var value = 0.0
		var port = i in ports
		var critical = false
		if i == g.BEACON:
			if not s.beacon or holding or s.t < g.open_at or s.t < m.respond_at:
				continue
			critical = s.held >= 28
			value = 118 if critical else 76 if style == PILOT else 40 if duel else 50
		elif owner == f:
			if not network.linked[i] or s.build[i] == 3:
				continue
			if s.build[i] and (i != capital and not port or not s.villages[i].get("auto_build", 0)):
				continue
			kind = g.BUILD
			var build := _building(g, f, i, style, inc, net.size(), port)
			if not build.x or (s.build[i] and build.x != 3):
				continue
			opt = build.x
			value = build.y
		elif owner < 0:
			kind = g.SETTLE
			value = _settlement(g, i, style, inc, net.size())
			if port and not landing and (style == PILOT or s.t > 120):
				value += 23
		else:
			var home = i in g.adj[capital]
			var enemy_capital = g.capital(owner)
			var raid = m.aggressors.get(owner, {})
			var retaliate = raid.get("until", 0) > s.t
			if not home and not retaliate and s.t < RAID_FROM[style]:
				continue
			if i == enemy_capital:
				if s.t < SIEGE_FROM[style] and not retaliate:
					continue
				value = 56 + maxi(0, 7 - g.defence(i)) * 8
				if duel or owner == holder:
					value += 35
				critical = owner == holder or (s.beacon and duel and s.held >= 30)
			else:
				value = 16 + int(style == PIONEER) * 5
				if home:
					value += 18
				if port and not landing:
					value += 27
				if i in supply:
					value += 77 if supply.size() == 1 else 31
					critical = supply.size() == 1 and s.held >= 24
				elif owner == holder and _severs_supply(g, owner, i):
					value += 84
					critical = s.held >= 24
				if port and style == PILOT:
					value += 8
				if enemy_capital in g.adj[i] and enemy_capital not in nearby:
					value += 32 if duel or style == PIONEER else 14
			if (under_attack and threat.a == i
					and (s.beacon or g.forecast(capital, threat.power, threat.end).wins)):
				value += 90
				critical = true
			if owner == leader:
				value += 18
			elif not duel and s.relations[g.edge(f, owner)] >= 20 and not retaliate:
				value -= 22
			if retaliate:
				value += 18 if style == WARDEN else 8
				if i == raid.site:
					value += 21
			if m.rival == owner and m.press_until > s.t:
				value += 12
		# A route can be cut midway. Re-evaluate the nearest *connected* town
		# on every decision, rather than continuing from a stranded colony.
		if flanking and owner < 0 and i != g.BEACON:
			var away: float = g.positions[m.front].distance_to(g.positions[i])
			value += 140 - mini(115, hops[i] * 5) + minf(32, away / (5 * g.map_data.scale))
		elif flanking and owner >= 0 and owner != f and i != g.capital(owner) and i not in g.adj[capital]:
			if not critical and hops[i] <= remaining + 1:
				continue
		elif not s.beacon and target >= 0 and owner != f:
			# A remote border skirmish must not draw both armies away from
			# their goals. Broaden the approach while the leading unit travels.
			if i == destination:
				value += 90
			elif hops[i] < remaining:
				value += 86 if urgent else 12
			elif urgent and not critical and i != g.capital(owner):
				var lag := hops[i] - remaining
				value += 38 - mini(96, lag * 16)
				if owner < 0 and lag <= 2:
					value += 23
			if owner == target:
				value += 12
		elif s.beacon and owner != f and not landing and hops[i] > 0:
			if hops[i] < remaining:
				value += 50 if urgent else 26 if style == PILOT else 2
			elif wide and urgent and owner < 0 and hops[i] == remaining:
				# Open a second approach instead of waiting at a blocked crossing.
				value += 22
		if owner != f and port and landing and style == PILOT:
			value += 16
		if wide and i != g.BEACON:
			value += reconnect.get(i, 0)
			if owner != f and port and landing:
				# An extra port can keep the Beacon supplied after a raid.
				value += 24 if holding else 10
			elif owner == f and opt == 3 and destination >= 0 and hops[i] <= 2:
				value += 18 if holding else 9
		var price = g.rate(f, i, kind, opt)
		if price.err:
			continue
		# Commit to a defended objective or a second attempt without peeking
		# at the enemy's budget. Do not turn the last chance into a late arrival.
		var setback = m.failures.get(i)
		if kind == g.ATTACK and owner >= 0 and not under_attack and (
			setback or i == g.capital(owner) or i == g.BEACON
		):
			var deadline: int = g.HOLD - s.held if holder >= 0 and not holding else -1
			var extra: int = g.suggest_attack(f, i, 2, deadline)
			if extra:
				var heavier = g.rate(f, i, kind, extra)
				if s.f[f].u >= heavier.u + 2 and s.f[f].g >= heavier.g + 4 and s.f[f].w >= heavier.w:
					opt = extra
					price = heavier
		if not s.beacon and style == PILOT and owner != f and g.cross(price.a, i):
			value += 12
		if not s.beacon and kind in [g.ATTACK, g.SETTLE]:
			# A longer order is cancelled if its staging town falls first.
			# Try another road until the town is secure or its militia arrives.
			var incoming = g.job_at(price.a)
			if (incoming.get("kind", -1) == g.ATTACK and incoming.end <= s.t + price.time
					and g.forecast(price.a, incoming.power, incoming.end).wins):
				continue
		if kind == g.ATTACK:
			var prediction = g.forecast(i, price.power, s.t + price.time)
			if not prediction.wins:
				continue
			# Resolve arrivals before the victory check, including a last-second capture.
			if not holding and holder >= 0 and s.held + price.time > g.HOLD:
				continue
			if setback and setback.retry > s.t and setback.origin == price.a:
				# An improved crossing may now beat even a raised militia.
				if prediction.militia:
					if not critical:
						continue
					# Prefer the other route, but never rule out a last chance.
					value -= 46
			if not critical and i != g.BEACON and s.f[f].u - price.u < reserve:
				if under_attack or holding:
					continue
				value -= 17
			if not critical and holder >= 0 and not holding and owner != holder and s.held >= 20:
				value -= 34
		# Continuous tie breaking prevents systematic preference for low site indices.
		value += _rng.randf_range(0, 7)
		if value > best:
			best = value
			action = [f, kind, i, opt]
	if action and g.act.callv(action):
		if action[1] == g.ATTACK:
			var site = action[2]
			var job = g.job_at(site)
			m.raids[site] = {"enemy": s.who[site], "end": job.end, "origin": job.a}
			# A second force can open another front while the first order is in flight.
			if holder >= 0 and not holding and landing and s.f[f].u >= 3:
				g.timers[f] = s.t + _rng.randi_range(6, 10)
			elif advantage and s.f[f].u >= 10:
				# A larger connected economy can sustain several parallel fronts.
				g.timers[f] = s.t + _rng.randi_range(4, 7)
			elif not s.beacon and s.f[f].u >= 5:
				var fast = style == PIONEER or (style == PILOT and g.cross(job.a, site))
				g.timers[f] = s.t + _rng.randi_range(5, 9) if fast else s.t + _rng.randi_range(8, 12)
		elif wide:
			# Run independent civilian orders concurrently once two villages
			# can pay for them. Military orders keep their normal cadence.
			if net.size() >= 3 and mini(s.f[f].g, s.f[f].w) >= 4:
				g.timers[f] = s.t + _rng.randi_range(5, 9)
	elif wide or urgent:
		g.timers[f] = s.t + _rng.randi_range(4, 8)


func _settlement(g, i, style, inc, towns) -> int:
	var value := 21 if style == PIONEER else 14
	if style == PIONEER:
		# Favour new branches over isolated sites. Food sustains the next settlers.
		for n in g.adj[i]:
			if n != g.BEACON and g.s.who[n] < 0:
				value += 2
		if towns <= 2 and g.is_crop(i):
			value += 12
	if towns <= 2:
		value += 9
	if g.is_crop(i) == (inc[0] < inc[1]):
		value += 9 if style == STEWARD else 4
	return value


func _building(g, f, i, style, inc, towns, port) -> Vector2i:
	var capital = i == g.capital(f)
	var danger = (port and g.s.t >= g.open_at - 50) or (capital and style == WARDEN)
	for n in g.adj[i]:
		if g.s.who[n] >= 0 and g.s.who[n] != f:
			danger = true
			break
	if danger:
		var priority := 26 if port or capital else 15
		return Vector2i(3, priority + (12 if style == WARDEN else 0))
	# Most households will choose for themselves. A steward invests early in
	# the capital. Others intervene only for a real production bottleneck.
	var gap := absi(inc[0] - inc[1])
	if style != STEWARD and (towns < 2 or gap < 5):
		return Vector2i.ZERO
	var priority := 41 if capital and style == STEWARD else 10 + mini(9, gap)
	return Vector2i(1 if inc[0] < inc[1] else 2, priority)


func _draft(g, f, style):
	var p = g.s.f[f]
	var wanted = [2, 1, 1, 0][style]
	var best = -1.0
	var next_card = p.auto
	for id in p.hand:
		var k = int(id / 3)
		var score = _rng.randf_range(0, 4)
		if k == wanted:
			score += 3
		if g.upgrade(f, id):
			score += 15
		elif not p.cards[id]:
			for other in range(3 * k, 3 * k + 3):
				score += 2 * int(p.cards[other] > 0)
		elif not g.s.beacon:
			# A lone stack loses priority as its family falls behind.
			score -= mini(7, p.cards[id] - g.family(f, k))
		if id == 6 and p.u < 4:
			score += 6
		if id == 2 and (g.s.t >= g.open_at - 45 if g.s.beacon else style == PILOT):
			score += 6
		if not g.s.beacon and k == 2 and g.s.t >= 100:
			score += 4
			if _memory[f].siege_until > g.s.t and p.cards[id] == g.family(f, k):
				score += 12
		if id == 5 and style == WARDEN:
			score += 3
		if id == 8 and style == STEWARD:
			score += 4
		if score > best:
			best = score
			next_card = id
	g.act(f, g.PICK, next_card, p.draft)


# An attack on the only supply route warrants reserving militia. Test the
# actual connected component, including alternative roads to a second port.
func _severs_supply(g, f, target):
	if g.BEACON not in g._network(f).nearby:
		return false
	var search := [g.capital(f)]
	var seen := PackedByteArray()
	seen.resize(g.adj.size())
	seen[target] = 1
	seen[search[0]] = 1
	var next := 0
	while next < search.size():
		var here = search[next]
		next += 1
		for site in g.adj[here]:
			if site == g.BEACON:
				return false
			if not seen[site] and g.s.who[site] == f:
				seen[site] = 1
				search.append(site)
	return true


func _upgrade_in_time(g, f: int, m: Memory, job: Dictionary, battle: Dictionary) -> bool:
	var s = g.s
	var p = s.f[f]
	if (
		s.works.is_empty() or not battle.wins or job.b == g.BEACON
		or s.t < m.next_work or job.end < s.t + Works.UPGRADE_TIME
		or p.w < WOOD_RESERVE + Works.UPGRADE_COST or p.g < 8
		or m.projects >= (2 if g.map_data.scale == 1 else 4)
	):
		return false
	# Save timber for the capital. Away from home, prefer a cheaper call-up
	# whenever the available squads suffice. Never stack overlapping forts.
	var home: int = g.capital(f)
	if job.b != home and (
		(p.u >= 2 and battle.militia) or g.job_at(home).get("kind", -1) == g.ATTACK
	):
		return false
	if battle.gap > 3 - Works.fort_bonus(g, job.b, job.end):
		return false
	for index in s.works.size():
		var b = s.works[index]
		if b.kind != Works.FORT or b.f != f or not Works.covers(g, b.pos, job.b, 2):
			continue
		if Works.upgrade(g, f, index):
			m.next_work = s.t + WORK_DELAY[styles[f]]
			m.projects += 1
			return true
	return false


func _defend(g, f, style, m: Memory):
	var choice := -1
	var priority := 0
	for j in g.s.jobs:
		if j.kind != g.ATTACK or g.s.who[j.b] != f or j.get("militia", false):
			continue
		# One reaction time and one willingness roll per raid. A shortage of
		# squads may resolve before arrival, but waiting never rerolls the choice.
		var draw := hash([_rng.seed, j.f, j.b, j.start])
		var delay := 2 + draw % (3 if style == WARDEN else 6)
		if g.s.t - j.start < delay:
			continue
		if j.b != g.BEACON:
			m.aggressors[j.f] = {"site": j.b, "until": j.start + (100 if style == WARDEN else 67)}
		var battle = g.forecast(j.b, j.power, j.end)
		if _upgrade_in_time(g, f, m, j, battle):
			return true
		if g.s.f[f].u < 2 or not battle.militia:
			continue
		var rank := 1
		var chance := 28 if g.s.beacon and j.b in g.adj[g.BEACON] else 12
		if j.b == g.capital(f):
			rank = 4
			chance = 74 if g.defence(j.b) > 5 else 57
		elif g.s.beacon and j.b == g.BEACON:
			rank = 3
			chance = 65 if g.s.held < 35 else 84
		elif g.s.beacon and _severs_supply(g, f, j.b):
			rank = 2
			chance = 100 if g.s.who[g.BEACON] == f else 50
		else:
			for site in m.raids:
				var raid = m.raids[site]
				if raid.origin == j.b and raid.end >= j.end:
					rank = 2
					chance = 95 if site == g.capital(raid.enemy) else 70
					break
			if rank == 1 and g.s.f[f].u < 4:
				continue
		if style == WARDEN:
			chance += 14
		if rank > priority and (draw >> 8) % 100 < chance:
			choice = j.b
			priority = rank
	return choice >= 0 and g.act(f, g.MILITIA, choice)
