extends RefCounted
## Match-local council. Decisions only use the bot's hand, its economy,
## public territory and orders. Every action goes through player rules.
enum { PIONEER, STEWARD, WARDEN, PILOT }
var styles = []
var survey_after = []
var hops := PackedInt32Array()


func _setup(g):
	# Deal all four styles once before allowing a repeat in a larger lobby.
	var bag = []
	for f in g.seats:
		if bag.is_empty():
			bag = [PIONEER, STEWARD, WARDEN, PILOT]
		styles.append(bag.pop_at(g.rng.randi_range(0, bag.size() - 1)))
		survey_after.append(0)
	# The road network is immutable for the match. A single reverse search
	# gives every country the shortest number of steps to a landing.
	hops.resize(g.adj.size())
	hops.fill(-1)
	hops[g.BEACON] = 0
	var queue = [g.BEACON]
	var cursor = 0
	while cursor < queue.size():
		var via = queue[cursor]
		cursor += 1
		for site in g.adj[via]:
			if hops[site] < 0:
				hops[site] = hops[via] + 1
				queue.append(site)


func turn(g, f):
	if not g.alive(f) or g.s.winner >= 0:
		return
	if styles.is_empty():
		_setup(g)
	var style = styles[f]
	var s = g.s
	if s.f[f].hand:
		_draft(g, f, style)
	if _defend(g, f, style):
		return
	if s.t < g.timers[f]:
		return
	g.timers[f] = s.t + g.BOT_DELAY + g.rng.randi_range(-3, 5)
	var wide = g.map_data.scale >= 6
	var capital = g.capital(f)
	var net = g.connected(f)
	var nearby = g.reach(f)
	var ports = g.adj[g.BEACON]
	var remaining = g.adj.size()
	for i in net:
		if hops[i] > 0:
			remaining = mini(remaining, hops[i])
	var landing = remaining == 1
	var urgent = s.t + remaining * g.BOT_DELAY >= g.open_at - 30
	var inc = g.income(f)
	var action = []
	var best = 0.0
	var holder = s.who[g.BEACON]
	var holding = holder == f
	var duel = g.countries() == 2
	var threat = g.job_at(capital)
	var supply = []
	if holder >= 0 and not holding:
		var enemy_net = g.connected(holder)
		for i in ports:
			if i in enemy_net:
				supply.append(i)
	var reserve = 2 if holding or style == WARDEN or (wide and landing) else 0
	# Reconnect stranded settlements first. Towns cut off by an attack cannot
	# pay income or support a landing, but they still belong to the country.
	var reconnect = {}
	if wide and net.size() < g.count(f):
		var linked = g._network(f).linked
		for village in s.who.size():
			if s.who[village] != f or linked[village] or village == g.BEACON:
				continue
			for via in g.adj[village]:
				if s.who[via] != f and via != g.BEACON:
					var weight = 56 if hops[village] < remaining else 17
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
		if i == g.BEACON:
			if holding or s.t < g.open_at:
				continue
			value = 93 if s.held > 36 else 63 if style == PILOT else 33 if duel else 42
		elif owner == f:
			if s.build[i] or i not in net:
				continue
			kind = g.BUILD
			var near_enemy = false
			for n in g.adj[i]:
				if s.who[n] >= 0 and s.who[n] != f:
					near_enemy = true
			if near_enemy or (port and s.t >= g.open_at - 50) or (i == capital and style == WARDEN):
				opt = 3
				value = 24 if port or i == capital else 16
				if style == WARDEN:
					value += 6
			else:
				opt = 1 if inc[0] < inc[1] else 2
				value = 7 + min(6, abs(inc[0] - inc[1]))
				if style == STEWARD:
					value += 8
		elif owner < 0:
			kind = g.SETTLE
			value = 19 if style == PIONEER else 14
			if net.size() <= 2:
				value += 9
			if g.is_crop(i) == (inc[0] < inc[1]):
				value += 4
			if port and not landing:
				value += 23 if style == PILOT or s.t > 120 else 7
		else:
			var home = i in g.adj[capital]
			var enemy_capital = g.capital(owner)
			if s.t < 110 and not home:
				continue
			if i == enemy_capital:
				if s.t < 145:
					continue
				value = 56 + maxi(0, 7 - g.defence(i)) * 8
				if duel or owner == holder:
					value += 35
			else:
				value = 16 + int(style == PIONEER) * 5
				if home:
					value += 18
				if port and not landing:
					value += 27
				if i in supply:
					value += 77 if supply.size() == 1 else 31
				if port and style == PILOT:
					value += 8
				if enemy_capital in g.adj[i] and enemy_capital not in nearby:
					value += 32 if duel or style == PIONEER else 14
				if threat.get("kind", -1) == g.ATTACK and threat.a == i:
					value += 90
		# A route can be cut midway. Re-evaluate the nearest *connected* town
		# on every decision, rather than continuing from a stranded colony.
		if owner != f and not landing and hops[i] > 0 and hops[i] < remaining:
			value += 32 if urgent else 12 if style == PILOT else 6
		if wide and i != g.BEACON:
			value += reconnect.get(i, 0)
			if owner != f and port and landing:
				# An extra port can keep the Beacon supplied after a raid.
				value += 24 if holding else 10
			elif owner == f and opt == 3 and hops[i] <= 2:
				value += 18 if holding else 9
		var price = g.rate(f, i, kind, opt)
		if price.err:
			continue
		if kind == g.ATTACK and s.held + price.time >= g.HOLD and not holding and holder >= 0:
			value -= 70
		if kind == g.ATTACK and i != g.BEACON and s.f[f].u - price.u < reserve:
			value -= 13
			if holding and s.held >= 30:
				continue
		# Continuous tie breaking prevents systematic preference for low site indices.
		value += g.rng.randf_range(0, 7)
		if value > best:
			best = value
			action = [f, kind, i, opt]
	if s.t >= survey_after[f] and s.t >= 45 and s.t < g.open_at and best < 28 and net.size() >= 3:
		survey_after[f] = s.t + (36 if style in [STEWARD, PIONEER] else 70)
		if _survey(g, f, net, inc):
			return
	if action:
		if g.act.callv(action) and wide and action[1] in [g.SETTLE, g.BUILD]:
			# Run independent civilian orders concurrently once two villages
			# can pay for them. Military orders keep their normal cadence.
			if net.size() >= 3 and mini(s.f[f].g, s.f[f].w) >= 4:
				g.timers[f] = s.t + g.rng.randi_range(5, 9)
	elif wide:
		g.timers[f] = s.t + 6


func _draft(g, f, style):
	var p = g.s.f[f]
	var wanted = [2, 1, 1, 0][style]
	var best = -1.0
	var next_card = p.auto
	for id in p.hand:
		var k = int(id / 3)
		var score = g.rng.randf_range(0, 4)
		if k == wanted:
			score += 3
		if g.upgrade(f, id):
			score += 15
		elif not p.cards[id]:
			for other in range(3 * k, 3 * k + 3):
				score += 2 * int(p.cards[other] > 0)
		if id == 6 and p.u < 4:
			score += 6
		if id == 2 and g.s.t >= g.open_at - 45:
			score += 6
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


func _defend(g, f, style):
	for j in g.s.jobs:
		if j.kind != g.ATTACK or g.s.who[j.b] != f or j.get("militia", false):
			continue
		if g.s.t - j.start != 4:
			continue
		var deficit = j.power - g.defence(j.b)
		if deficit < 1 or deficit > 2:
			continue
		var key = j.b == g.capital(f) or j.b == g.BEACON
		var chance = 0.72 if key else 0.26 if j.b in g.adj[g.BEACON] else 0.11
		if j.b == g.capital(f) and g.defence(j.b) <= 5:
			chance = 0.43
		if not key and g.map_data.scale >= 6 and _severs_supply(g, f, j.b):
			key = true
			chance = 0.90 if g.s.who[g.BEACON] == f else 0.64
		if style == WARDEN:
			chance += 0.16
		if not key and g.s.f[f].u < 4:
			continue
		if g.rng.randf() < chance and g.act(f, g.MILITIA, j.b):
			return true
	return false


func _survey(g, f, net, inc):
	# Trace a strip outward from a settlement. Avoid taking another town or
	# starting a war. Keep enough surplus for a new settlement and an escort.
	if g.s.f[f].g < 7 or g.s.f[f].w < 8:
		return false
	var need = int(inc[1] <= inc[0])
	var best = 35 * g.frontier.cells_per_tile
	var choice = PackedVector2Array()
	var extent = 1.0 if g.map_data.classic else g.frontier.tile_step / 5.0
	for trial in 3:
		var origin = g.map_data.sites[g.rand_from(net)]
		var axis = Vector2.from_angle(g.rng.randf_range(-PI, PI))
		var side = axis.orthogonal()
		var points = PackedVector2Array()
		for delta in [Vector2(12, -14), Vector2(47, -19), Vector2(60, 3), Vector2(51, 17), Vector2(12, 10)]:
			points.append(origin + (axis * delta.x + side * delta.y) * extent)
		var q = g.frontier.preview(g, f, points)
		if q.err or q.foreign or q.towns:
			continue
		var score = q.cells.size() + q.gain[need]
		if score > best:
			best = score
			choice = points
	return not choice.is_empty() and g.claim(f, choice)
