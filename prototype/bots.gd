extends RefCounted
## Match-local council. Decisions only use the bot's hand, its economy,
## public territory and orders. Every action goes through player rules.
enum { PIONEER, STEWARD, WARDEN, PILOT }
const Works = preload("res://works.gd")
const Fleet = preload("res://fleet.gd")
const Muster = preload("res://muster.gd")
const GOLD_RESERVE := 2
const CAMPAIGN_FROM := 420
# At these bonuses the reinforced order (19 s by road, 22 s by ferry)
# reaches the same seven-second minimum as an ordinary expedition.
const ROAD_SPEED := 172
const CROSSING_SPEED := 215
const FOOD_RESERVE := 8
const WORK_DELAY := [96, 73, 86, 79]
const WOOD_RESERVE := 10
const RAID_FROM := [82, 140, 128, 105]
const SIEGE_FROM := [135, 175, 160, 150]
const REGROUP := 12
# Solo only. Give both sides time to settle before early raids and capital attacks.
const GENTLE_OPENING := 180
const GENTLE_SIEGE := 480


# Private to the match host. An order can be in flight across multiple turns.
class Memory:
	var ready := 0
	var next_work := 0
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
	var regroup_until := 0
	var relief_ready := 0


var styles = []
var gentle := false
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


func _nearest(g, f: int, net: Array, destination: int) -> int:
	var hops := _distances(g, destination)
	var remaining := hops.size()
	for i in net:
		remaining = mini(remaining, hops[i])
	# A line on the atlas is not a landing. Allow at least one more
	# step when a garrison or another country's land blocks the road.
	if not gentle and remaining == 1 and destination != g.BEACON and g.route(f, destination) < 0:
		return 2
	return remaining


func _objective(g, f, m: Memory, net: Array, leader: int) -> int:
	# Measure from the connected frontier, not between the two capitals.
	# Keep advancing on the chosen front until another offers a clear advantage.
	var best := -INF
	var target := -1
	for enemy in g.seats:
		if enemy == f or not g.alive(enemy) or g.peace(f, enemy):
			continue
		# During the early game, prefer a real frontier to surrounding a
		# lone capital. All capitals obey the same opening time below.
		if gentle and g.s.t < GENTLE_SIEGE and not m.aggressors.has(enemy) and g.count(enemy) == 1:
			continue
		var city: int = g.capital(enemy)
		var distance := _nearest(g, f, net, city)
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
	if s.t >= 42 and s.t % 29 == f:
		_invest(g, f, style, m)
		_admiralty(g, f, style)
	if s.f[f].hand and m.draft != s.f[f].draft:
		m.draft = s.f[f].draft
		m.pick_at = s.t + _rng.randi_range(2, 7)
	if _defend(g, f, style, m):
		return
	if s.f[f].hand and s.t >= m.pick_at:
		_draft(g, f, style)
		return
	if s.t >= 60 and s.t % 17 == f:
		_muster(g, f, style)
	if s.beacon and s.t >= g.open_at and m.holder != s.who[g.BEACON]:
		m.holder = s.who[g.BEACON]
		# React to a change of control, with a head start for pilots at a landing.
		m.respond_at = s.t + _rng.randi_range(2, 4 if style == PILOT else 7)
		if g.BEACON in g._network(f).nearby:
			g.timers[f] = m.respond_at
	# A successful landing can open the next road before the next
	# regular decision. Check ownership and free squads again on arrival.
	if s.t < g.timers[f] and m.raids and s.f[f].u >= 8:
		for i in m.raids:
			if m.raids[i].get("advance", 0) == s.t and s.who[i] == f:
				g.timers[f] = s.t
				break
	if s.t < g.timers[f]:
		# Stagger local projects without delaying a defence, draft or campaign.
		if s.t >= m.next_work:
			m.next_work = s.t + 23
			if _commission(g, f, style):
				m.next_work = s.t + WORK_DELAY[style]
		return
	_recall(g, f, m)
	g.timers[f] = s.t + g.BOT_DELAY + _rng.randi_range(-3, 5)
	_plan(g, f, style, m)


func _muster(g, f: int, style: int):
	var s = g.s
	var p = s.f[f]
	if not s.works or p.gold <= GOLD_RESERVE or p.g < FOOD_RESERVE or p.w < WOOD_RESERVE:
		return
	var front := false
	var siege := false
	var sea := false
	for i in g._network(f).nearby:
		if s.who[i] < 0 or s.who[i] == f or g.peace(f, s.who[i]):
			continue
		var a: int = g.route(f, i)
		if a < 0:
			continue
		front = true
		if not siege and not p.artillery and i != g.BEACON and g.defence(i) >= 6:
			siege = g.rate(f, i, g.ATTACK).u >= 5
		if g.cross(a, i) and not g.iced(a, i) and Works.active(g, a, Works.SHIPYARD):
			sea = sea or g.fleet.strength(g, f, i) < 2
	for ship in s.fleet:
		sea = sea or (ship.f == f and (ship.has("shot") or ship.hp < ship.hull))
	# Count regular recruitment due before the paid squad can arrive.
	var delay: int = Muster.SECONDS[Muster.SQUAD]
	var ready: int = p.u + int(s.t % g.INCOME + delay >= g.INCOME)
	if s.t % 30 + delay >= 30:
		ready += g.recruits(f)
	var goal: int = [10, 5, 8, 7][style] if front else 4
	var need := [ready < mini(goal, g.cap(f)), siege, sea]
	var order := [Muster.SQUAD, Muster.ARTILLERY, Muster.SHIP]
	if p.u >= 4 and style in [PILOT, PIONEER]:
		order.push_front(order.pop_at(2 if style == PILOT else 1))
	for k in order:
		if not need[k] or p.production[k].quantity or p.production[k].repeat:
			continue
		if (p.gold - Muster.GOLD[k] < GOLD_RESERVE or p.g - Muster.FOOD[k] < FOOD_RESERVE
				or p.w - Muster.WOOD[k] < WOOD_RESERVE):
			continue
		var plants := Works.count(g, f, Muster.PLANTS[k])
		if plants and Muster.ready(g, f, k) < Muster.limit_of(g, f, k, plants):
			g.act(f, g.MUSTER, k, Muster.ADD)
			return


# Budget once per council cycle. A badly needed upgrade that is one income
# tick away is worth saving for, even if another branch is cheaper now.
func _invest(g, f: int, style: int, m: Memory):
	var p: Dictionary = g.s.f[f]
	if p.gold < 6 + GOLD_RESERVE:
		return
	var score := [23, 27, 22]
	var preferred: int = [1, 0, 2, 0][style]
	score[preferred] += 11
	if p.u < 4 or g.recruits(f) < 1:
		score[0] += 6 + 5 * int(p.skills[0] % 2 == 1)
	if g.job_at(g.capital(f)).get("kind", -1) == g.ATTACK:
		score[2] += 17
	elif m.siege_until > g.s.t or not m.failures.is_empty():
		score[1] += 17
	var branch := -1
	var best := -10000
	for i in 3:
		var price: int = g.Chronicle.cost(p, i)
		var value: int = score[i] - p.skills[i] * 10 - price / 3
		if value > best:
			branch = i
			best = value
	if branch >= 0 and p.gold >= g.Chronicle.cost(p, branch) + GOLD_RESERVE:
		g.act(f, g.TRAIN, branch)


func _admiralty(g, f: int, style: int):
	if gentle and g.s.t < GENTLE_OPENING:
		return # Keep the default escort order during the opening.
	var own := false
	var trade := false
	var danger := false
	var prize := false
	for ship in g.s.fleet:
		if ship.hp <= 0:
			continue
		if ship.f == f:
			own = own or not ship.trade
			trade = trade or ship.trade
			danger = danger or ship.hp < ship.hull
		elif ship.trade and g.at_war(f, ship.f):
			prize = true
	if not own:
		return
	var order := Fleet.PATROL
	if trade and (danger or not prize or style in [STEWARD, WARDEN]):
		order = Fleet.ESCORT
	elif prize and style in [PILOT, PIONEER] and not danger:
		order = Fleet.RAID
	if g.s.f[f].naval != order:
		g.act(f, g.NAVAL, order)


# Limits apply to supplied works, not buildings commissioned long ago and
# since captured. A growing country can rebuild a lost port or a new front.
func _commission(g, f: int, style: int) -> bool:
	var s = g.s
	var p = s.f[f]
	if p.g < FOOD_RESERVE or p.w < WOOD_RESERVE + Works.COST[Works.MILL]:
		return false
	var capital: int = g.capital(f)
	var network = g._network(f)
	var towns: Array = network.towns
	if towns.size() < 2 or g.job_at(capital).get("kind", -1) == g.ATTACK:
		return false
	var counts := PackedInt32Array()
	counts.resize(Works.NAMES.size())
	var sites := {}
	var total := 0
	var limit := mini(3 if g.map_data.scale == 1 else 10, 1 + towns.size() / 3)
	for b in s.works:
		if b.f != f or b.home < 0 or not network.linked[b.home]:
			continue
		total += 1
		if b.end > s.t or total >= limit:
			return false
		counts[b.kind] += 1
		sites[b.home] = sites.get(b.home, 0) | (1 << b.kind)
	var options := []
	var winter: bool = g.family(f, 0) > 0
	var inc: Array = g.income(f)
	var gap: int = inc[0] - inc[1]
	var industry := Works.MILL if gap < 0 else Works.STORE
	var opening: bool = s.t < 90 and towns.size() <= 3
	var low_food: bool = p.g + 2 * inc[0] < p.w + 2 * inc[1] - 5
	var strained: bool = p.u * 2 < g.cap(f) or g.recruits(f) < 1
	var docks := counts[Works.SHIPYARD] + counts[Works.HARBOR]
	for i in towns:
		if g.job_at(i).get("kind", -1) == g.ATTACK:
			continue
		var port: bool = s.beacon and g.BEACON in g.adj[i]
		var border := false
		var staging := false
		var coast := false
		var crossings := 0
		for n in g.adj[i]:
			if n == g.BEACON and not s.beacon:
				continue
			var water: bool = g.cross(i, n)
			coast = coast or water
			if g.allied(f, s.who[n]):
				continue
			if s.who[n] >= 0 and not g.peace(f, s.who[n]):
				border = true
				staging = staging or n == g.capital(s.who[n])
			if water and not winter and not g.iced(i, n) and g.route(f, n) == i:
				crossings += 1
		var vacant: bool = not sites.has(i)
		var priority := {}
		if crossings:
			priority[Works.SHIPYARD] = [35, 22, 20, 66][style] + 5 * crossings + 10 * int(port)
		if (border or port or (i == capital and style == WARDEN)) and counts[Works.FORT] < 3:
			var defence: int = g.defence(i)
			if defence < 8 and not Works.assigned(g, f, i, Works.FORT):
				priority[Works.FORT] = [31, 30, 55, 27][style] + 12 * int(border) + 8 * int(port) - defence
		if i == capital and (style == STEWARD or absi(gap) >= 5):
			priority[industry] = 54 if style == STEWARD and not total else 22 + mini(16, absi(gap))
		if not opening:
			var safe: bool = not border or i == capital
			if safe:
				var highlands: bool = g.biome(i) == 2
				var treasury: int = 10 if p.gold < 12 else 0
				priority[Works.MINE] = 31 + 15 * int(highlands) + treasury + 6 * int(style == STEWARD)
				priority[Works.MARKET] = 26 + treasury + 8 * int(style == STEWARD) + 8 * int(coast)
				priority[Works.ACADEMY] = 25 + 14 * int(style == STEWARD) + 5 * int(i == capital)
				priority[Works.GRANARY] = 18 + 30 * int(low_food) + 6 * int(style == STEWARD)
				priority[Works.BARRACKS] = 27 + 17 * int(strained) + 10 * int(style == PIONEER)
			if border:
				priority[Works.BATTERY] = [44, 30, 39, 32][style] + 21 * int(staging)
			if coast:
				priority[Works.HARBOR] = [20, 37, 17, 35][style] + 18 * int(docks > 0)
				if counts[Works.HARBOR] and not counts[Works.SHIPYARD]:
					priority[Works.SHIPYARD] = maxi(priority.get(Works.SHIPYARD, 0), 49)
		for kind in priority:
			if sites.get(i, 0) & (1 << kind) or p.w < WOOD_RESERVE + Works.COST[kind]:
				continue
			if Works.GOLD[kind] and p.gold < GOLD_RESERVE + Works.GOLD[kind]:
				continue
			var score: int = priority[kind] + 3 * int(vacant) - 19 * counts[kind]
			if score > 8:
				options.append([score, i, kind])
	options.sort_custom(func(a, b): return a[0] > b[0])
	# An inland town can have a ferry road without space for a pier. Sample
	# alternatives from other industries instead of retrying only shipyards.
	var tried := {}
	var attempts := 0
	for option in options:
		if tried.get(option[2], 0) >= 2:
			continue
		if _place_work(g, f, option[1], option[2]):
			return true
		tried[option[2]] = tried.get(option[2], 0) + 1
		attempts += 1
		if attempts >= 6:
			break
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
			if kind in [Works.SHIPYARD, Works.HARBOR]:
				var shore := false
				for side in [dir, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
					var water: int = grid.index_of(point + side * 30.)
					if water >= 0 and grid.site(water) < 0:
						shore = true
						break
				if not shore:
					continue
			var q = Works.quote(g, f, kind, point)
			if (not q.err and q.a == town and g.s.f[f].w - q.w >= WOOD_RESERVE
					and g.s.f[f].g - q.g >= FOOD_RESERVE
					and (not q.gold or g.s.f[f].gold - q.gold >= GOLD_RESERVE)):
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
		if raid.get("advance", 0) > g.s.t and g.s.who[site] == f:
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
			m.failures[site] = {"enemy": owner, "origin": raid.origin,
				"regroup": raid.end + REGROUP, "retry": g.s.t + delay}
	for site in m.failures.keys():
		var loss = m.failures[site]
		if g.s.who[site] != loss.enemy or g.s.t > loss.retry + 60:
			m.failures.erase(site)


# A vacant Beacon can sit behind the same repeatedly severed route.
# Once the cumulative phase has started, commit several columns if a full
# hold interval has passed with nobody reaching it. A takeover ends the push.
func _open_route(g, m: Memory) -> bool:
	return (g.s.beacon and m.holder == -1 and g.s.t >= g.cumulative_at
		and g.s.t >= m.respond_at + g.HOLD)


# Only the choice to march changes. Defending, building and contesting the
# Beacon stay available. Avoid piling onto a nation already under attack.
func _ready_to_raid(g, f: int, style: int, m: Memory, owner: int, town: int) -> bool:
	var opening := GENTLE_SIEGE if town == g.capital(owner) else GENTLE_OPENING
	var stagger: int = [0, 18, 12, 6][style] + f % 6
	if g.s.t < maxi(m.regroup_until, opening + stagger):
		return false
	for job in g.s.jobs:
		if job.kind == g.ATTACK and job.b != g.BEACON and g.s.who[job.b] == owner:
			return false
	return true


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
	var remaining := _nearest(g, f, net, destination) if destination >= 0 else 0
	var advantage = wide and target >= 0 and net.size() >= 20 and net.size() * 4 > g.count(target) * 5
	var campaign: bool = wide and net.size() >= 12 and (
		(target >= 0 and s.t >= CAMPAIGN_FROM) or _open_route(g, m)
	)
	# On a long crossing a single column can lose its foothold before the
	# next arrives. Mature empires can sustain multiple fronts after 15 min.
	var cautious: bool = gentle and not (campaign and s.t >= 900)
	var leading: bool = campaign and target >= 0 and net.size() > g.count(target)
	# When a large country stalls, keep the flanks expanding even if the
	# apparent shortcut to the capital is blocked by a real frontier.
	var mature := _long_campaign(g, f)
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
			if not campaign:
				value += _hinterland(g, f, i)
				# On a long route to a rival, fix shortages before extending
				# another road. The Beacon race has its own port priorities.
				var stock = s.f[f]
				if wide and not s.beacon and net.size() >= 3 and mini(stock.g, stock.w) < 9:
					var shortage: int = stock.w + inc[1] - stock.g - inc[0]
					if absi(shortage) >= 6 and g.is_crop(i) == (shortage > 0):
						value += mini(28, absi(shortage) * 2)
			if port and not landing and (style == PILOT or s.t > 120):
				value += 23
		else:
			if cautious and not _ready_to_raid(g, f, style, m, owner, i):
				continue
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
		if campaign and owner != f:
			# Keep the decisive route active while a second column advances
			# on a parallel road. A failed detour must not lock out a siege.
			if hops[i] < remaining:
				value += 140
			else:
				value += 46 - mini(100, (hops[i] - remaining) * 14)
			if flanking:
				value += mini(54, floori(g.positions[m.front].distance_to(g.positions[i]) / 10.))
			if owner == target and target >= 0:
				value += 22
			elif owner < 0 and hops[i] <= remaining + 2:
				value += 25
			if mature and owner < 0:
				value = maxf(value, 5. + _hinterland(g, f, i))
		elif flanking and owner < 0 and i != g.BEACON:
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
		var loaded: bool = s.f[f].artillery > 0 and price.u >= 5 and i != g.BEACON and (holder < 0 or holding)
		# In the last duel, losing a landing to militia can close the only
		# road inland. Accept a slower crossing if the reserve can cover it.
		var reinforce := false
		if campaign and kind == g.ATTACK and hops[i] <= remaining + 1:
			var ferry: bool = g.cross(price.a, i)
			var pace := CROSSING_SPEED if ferry else ROAD_SPEED
			# A large force with the economic lead can afford to hold a
			# bridgehead even if the defender calls up the local militia.
			reinforce = ((mature and leading) or (ferry and duel and not s.beacon)
				or g.perk(f, "speed") >= pace)
		# On Easy, try an ordinary first march against a capital. A failed
		# attempt gives the commander a reason to send a larger force.
		var probe: bool = cautious and owner >= 0 and i == g.capital(owner) and not setback
		if kind == g.ATTACK and owner >= 0 and not under_attack and not probe and (
			loaded or setback or i == g.capital(owner) or i == g.BEACON or reinforce
		):
			var deadline: int = g.HOLD - s.held if holder >= 0 and not holding else -1
			var extra: int = g.SIEGE if loaded else g.suggest_attack(f, i, 2, deadline)
			if extra:
				var heavier = g.rate(f, i, kind, extra)
				if (not heavier.err and s.f[f].u >= heavier.u + 2 and s.f[f].g >= heavier.g + 4
						and s.f[f].w >= heavier.w + (WOOD_RESERVE if loaded else 0)):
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
			if not gentle and not critical and i != g.BEACON:
				var outpost: bool = i != g.capital(owner)
				# A second road does not make the same town a fresh target.
				# Only a decisive siege can interrupt regrouping.
				if setback and s.t < setback.regroup and (outpost or prediction.militia):
					continue
				if outpost and not campaign:
					# Keep two squads for a call-up instead of spending the last
					# defenders on a remote skirmish. Compare public arrival odds.
					if s.f[f].u - price.u < 2 and i not in g.adj[capital]:
						continue
					value += 5 * clampi(4 - prediction.defence, -2, 2)
					# A new war or a raid easily turned back by militia is
					# less attractive than a breakthrough on an active front.
					if not g.at_war(f, owner) or prediction.militia:
						value -= 12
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
	if action and action[1] == g.ATTACK and not g.can_march(f, action[2]):
		var rival: int = s.who[action[2]]
		if not g.act(f, g.TREATY, rival, g.treaties.WAR):
			return
	if action and g.act.callv(action):
		if action[1] == g.ATTACK:
			var site = action[2]
			var job = g.job_at(site)
			m.raids[site] = {"enemy": s.who[site], "end": job.end, "origin": job.a}
			if cautious and site != g.BEACON:
				m.regroup_until = job.end + [12, 20, 18, 15][style]
			# A secured flank opens routes too. Recheck it on arrival
			# before a counterattack can strand the new garrison.
			if (leading and mature) or ((leading or mature) and hops[site] < remaining):
				m.raids[site].advance = job.end + 1
			# A second force can open another front while the first order is in flight.
			if holder >= 0 and not holding and landing and s.f[f].u >= 3:
				g.timers[f] = s.t + _rng.randi_range(6, 10)
			elif campaign and s.f[f].u >= 10:
				# Spread the reserve across several roads. Each decision still
				# starts one order with its normal cost and travel time.
				var pace := clampi(9 - net.size() / 11, 2, 7)
				var parallel: bool = leading and net.size() >= 80 and s.f[f].u >= 35
				g.timers[f] = s.t + pace + _rng.randi_range(0, 2) - int(parallel)
			elif advantage and s.f[f].u >= 10:
				# A larger connected economy can sustain several parallel fronts.
				g.timers[f] = s.t + _rng.randi_range(4, 7)
			elif not s.beacon and s.f[f].u >= 5:
				var fast = style == PIONEER or (style == PILOT and g.cross(job.a, site))
				g.timers[f] = s.t + _rng.randi_range(5, 9) if fast else s.t + _rng.randi_range(8, 12)
		elif wide:
			# Run independent civilian orders concurrently once two villages
			# can pay for them. Military orders keep their normal cadence.
			if campaign and net.size() >= 24 and mini(s.f[f].g, s.f[f].w) >= 10:
				g.timers[f] = s.t + _rng.randi_range(3, 5)
			elif net.size() >= 3 and mini(s.f[f].g, s.f[f].w) >= 4:
				g.timers[f] = s.t + _rng.randi_range(5, 9)
	elif wide or urgent:
		g.timers[f] = s.t + _rng.randi_range(4, 8)


func _hinterland(g, f: int, i: int) -> int:
	# A second road broadens the frontier and protects the new town from
	# being cut off. During a campaign the route to the objective comes first.
	var links := 0
	var nearest := INF
	for n in g.adj[i]:
		if n != g.BEACON and g.s.who[n] == f and not g.cross(n, i):
			links += 1
			nearest = minf(nearest, g.positions[n].distance_to(g.positions[i]))
	if not links:
		return 0
	var proximity := clampi(roundi(26. - nearest / g.frontier.tile_step), -5, 5)
	return mini(2, links - 1) * 17 + proximity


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


func _long_campaign(g, f: int) -> bool:
	return (not g.s.beacon and g.map_data.scale >= 6 and g.s.t >= 780
		and g._network(f).towns.size() >= 55)


# On long routes a slow crossing can lose its starting town before the
# order finishes. A bot can only pin a card it has already drafted.
func _pin_travel(g, f: int) -> bool:
	if not _long_campaign(g, f) or g.perk(f, "speed") >= CROSSING_SPEED:
		return false
	var p: Dictionary = g.s.f[f]
	var best_speed := 0
	var chosen := -1
	for id in p.cards.size():
		if not p.cards[id]:
			continue
		var speed: int = g.Deck._rule(id).get("speed", 0)
		if speed > best_speed:
			best_speed = speed
			chosen = id
	return chosen >= 0 and (chosen == p.pin or g.act(f, g.PIN, chosen))


# Look at printed card effects, never opponents' hands. Commit to a few
# copies via the same pin action available in the player's collection.
func _affinity(g, f: int, style: int, id: int) -> int:
	if id < g.Deck.CLASSIC * 3:
		return 0
	var rule: Dictionary = g.Deck._rule(id)
	var p: Dictionary = g.s.f[f]
	if rule.is_empty():
		return 0
	var campaign: bool = not g.s.beacon and g.map_data.scale >= 6 and g.s.t >= 280
	var goal: int = CROSSING_SPEED if _long_campaign(g, f) else [110, 32, 61, 94][style]
	if campaign and rule.has("speed") and g.perk(f, "speed") < goal:
		return 12 + rule.speed
	if p.u < 4 and rule.has("recruit"):
		return 7
	var focus: Array = [
		["attack", "supply", "claim"], ["science", "growth", "gold"],
		["defense", "fort", "recruit"], ["speed", "navy", "trade"]
	][style]
	for i in focus.size():
		if rule.has(focus[i]) and p.cards[id] < 3:
			return 8 - i
	return 0


func _draft(g, f, style):
	var p = g.s.f[f]
	var wanted = [2, 1, 6, 3][style]
	# Rotate the four paths without a dedicated personality across each table.
	var second: int = [0, 4, 5, 7][(hash([_rng.seed, f / 4]) + f) % 4]
	var best = -1.0
	var next_card = p.auto
	for id in p.hand:
		var k = int(id / 3)
		var score = _rng.randf_range(0, 4) + _affinity(g, f, style, id)
		var path: int = g.path_index(k)
		if path == wanted:
			score += 3
		elif path == second:
			score += 2
		if path == 4:
			var commerce: bool = Works.count(g, f, Works.MARKET) > 0 or g.s.fleet.any(
				func(ship): return ship.f == f and ship.trade and ship.hp > 0)
			score += 5 if commerce else 2 if style == STEWARD else 0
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
		if not g.s.beacon and path == 2 and g.s.t >= 100:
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
	if not g.act(f, g.PICK, next_card, p.draft):
		return
	if _pin_travel(g, f):
		return
	var favorite := _affinity(g, f, style, next_card)
	var current := _affinity(g, f, style, p.pin)
	if favorite >= 7 and favorite > current:
		g.act(f, g.PIN, next_card)
	elif p.pin >= 0 and current == 0:
		g.act(f, g.PIN, p.pin)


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
		or p.w < WOOD_RESERVE + Works.UPGRADE_COST or p.g < FOOD_RESERVE
	):
		return false
	# Save timber for the capital. Away from home, prefer a cheaper call-up
	# whenever the available squads suffice. Never stack overlapping forts.
	var home: int = g.capital(f)
	if job.b != home and (
		(p.u >= 2 and battle.militia) or g.job_at(home).get("kind", -1) == g.ATTACK
	):
		return false
	var existing := Works.fort_bonus(g, job.b, job.end)
	for index in s.works.size():
		var b = s.works[index]
		if b.kind != Works.FORT or b.f != f:
			continue
		var q := Works.upgrade_quote(g, f, index)
		if q.err or s.t + q.time > job.end or not Works.covers(g, b.pos, job.b, q.level):
			continue
		if p.w - q.w < WOOD_RESERVE or (q.gold and p.gold - q.gold < GOLD_RESERVE):
			continue
		var gain: int = q.level + 1 - existing + (g.perk(f, "fort") if not existing else 0)
		if gain >= battle.gap and Works.upgrade(g, f, index):
			m.next_work = s.t + WORK_DELAY[styles[f]]
			return true
	return false


func _support_capital(g, f: int, m: Memory, job: Dictionary, gap: int) -> bool:
	if gap > g.Relief.MAX_GUARDS:
		return false
	var plan: Dictionary = g.Relief.offer(g, f, job.b)
	if not plan or plan.strength < gap:
		return false
	# Keep at least the defence of a supplied village at every stop.
	# Losing even a rear town can cut the column's road to the capital.
	for troop in plan.troops:
		if g.defence(troop.source) - troop.strength < 2:
			return false
	if not g.act(f, g.RELIEF, job.b, 0, plan.terms):
		return false
	# Allow the districts to recover. A second attack can use this opening.
	m.relief_ready = job.end + g.RECOVERY_TIME
	return true


func _defend(g, f, style, m: Memory):
	var choice := -1
	var priority := 0
	for j in g.s.jobs:
		if j.kind != g.ATTACK or g.s.who[j.b] != f or j.get("militia", false):
			continue
		# Support the new garrison across the strait before the road
		# beyond it is cut. Only towns with enough travel time can lend.
		if g.s.t == j.start + 2 and g.occupation(j.b, g.s.t) and _long_campaign(g, f):
			var help: Dictionary = g.Relief.offer(g, f, j.b)
			if help and g.act(f, g.RELIEF, j.b, 0, help.terms):
				return true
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
		var rally: bool = g.s.f[f].u >= 2 and battle.militia
		var home: bool = j.b == g.capital(f)
		# Use the usual reaction and willingness roll. Only consider a
		# transfer when local militia cannot handle this particular attack.
		if not rally and (not home or gentle or g.s.beacon or not battle.wins
				or g.s.t != j.start + delay or g.s.t < m.relief_ready):
			continue
		var rank := 1
		var chance := 28 if g.s.beacon and j.b in g.adj[g.BEACON] else 12
		if home:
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
			if (g.map_data.scale >= 6 and g.s.f[f].u >= 8
					and (_open_route(g, m) or (not g.s.beacon and g.s.t > CAMPAIGN_FROM))):
				chance = maxi(chance, 95 if rank == 2 or g.cross(j.a, j.b) else 57)
		if style == WARDEN:
			chance += 14
		if rank > priority and (draw >> 8) % 100 < chance:
			if not rally:
				if _support_capital(g, f, m, j, battle.gap):
					return true
				continue
			choice = j.b
			priority = rank
	return choice >= 0 and g.act(f, g.MILITIA, choice)
