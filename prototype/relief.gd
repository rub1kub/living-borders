extends RefCounted
## Relief belongs to a live assault. A guard can't defend two towns
## at once. Routes and travel times are recomputed by the host.
const MAX_GUARDS := 3
const COUNTER_TIME := 4


static func lent(g, town: int, when: int) -> int:
	for job in (g._resolving if g._resolving else g.s.jobs):
		if not job.has("relief") or job.end < when:
			continue
		for troop in job.get("relief", []):
			if troop.source == town and troop.f == g.s.who[town]:
				return troop.strength
	return 0


static func present(job: Dictionary, when: int) -> int:
	var amount := 0
	for troop in job.get("relief", []):
		if troop.arrival <= when:
			amount += troop.strength
	return amount


static func in_transit(job: Dictionary, now: int) -> int:
	var eta := 0
	for troop in job.get("relief", []):
		var remaining: int = troop.arrival - now
		if remaining > 0 and (not eta or remaining < eta):
			eta = remaining
	return eta


static func _roads(g, f: int, site: int, until: int, need: int) -> Array:
	var network: Dictionary = g._network(f)
	if not network.linked[site]:
		return []
	# Work outwards from the attacked town. Never march through another
	# siege or an enemy strip. A crossing takes longer than an open road.
	var next := {site: -1}
	var cost := {site: 0}
	var queue := [site]
	var result := []
	while queue and need > 0:
		var town: int = queue.pop_back()
		if town != site and not lent(g, town, g.s.t):
			var available := mini(2 if town == g.capital(f) else 1, g.defence(town) - 1)
			if available > 0:
				var route := PackedInt32Array([town])
				while route[-1] != site:
					route.append(next[route[-1]])
				var amount := mini(available, need)
				result.append({"f": f, "source": town, "path": route, "strength": amount,
					"start": g.s.t, "arrival": g.s.t + cost[town]})
				need -= amount
		for a in g.adj[town]:
			if a == site or not network.linked[a] or g.job_at(a).get("kind", -1) in [g.ATTACK, g.MOVE]:
				continue
			var step := 2 + ceili(g.positions[town].distance_to(g.positions[a]) / 105.)
			if g.cross(a, town) and not g.iced(a, town):
				step += 2
			var time: int = cost[town] + step
			if time > until or time >= cost.get(a, 100000):
				continue
			if g.front_access.open_ground(g, f, a, g.positions[town]) < 0:
				continue
			cost[a] = time
			next[a] = town
			queue.erase(a)
			queue.append(a)
		queue.sort_custom(func(a, b): return cost[a] > cost[b] if cost[a] != cost[b] else a > b)
	return result


static func offer(g, f: int, site: int) -> Dictionary:
	if site < 0 or site >= g.s.who.size() or not g.alive(f) or g.s.winner >= 0:
		return {}
	var job: Dictionary = g.job_at(site)
	if job.get("kind", -1) != g.ATTACK or job.b != site or job.end <= g.s.t:
		return {}
	var remaining: int = job.end - g.s.t
	var state: Dictionary = g.forecast(site, job.power, job.end)
	var order := PackedInt64Array([site, job.a, job.f, job.start, job.end, g.s.who[site]])
	if job.f == f:
		# The attacker can answer a reversal once, before the last clash.
		if job.has("counter") or job.has("counter_recalled") or state.wins or remaining < COUNTER_TIME or not g.march_supplied(job):
			return {}
		var amount := mini(2, 1 - state.gap)
		if g.s.f[f].u < amount or state.gap + amount <= 0:
			return {}
		order.append(amount)
		return {"terms": order, "strength": amount, "eta": COUNTER_TIME}
	if g.s.who[site] != f or site == g.BEACON or not state.wins or job.has("relief") or remaining < 3:
		return {}
	var needed: int = state.gap
	# If the militia can cover the last two points, expose that option
	# again once the supporting cities have committed.
	var troops := _roads(g, f, site, remaining, mini(needed, MAX_GUARDS))
	if not troops:
		return {}
	var total := 0
	for troop in troops:
		order.append_array(PackedInt64Array([troop.source, troop.strength, troop.arrival - g.s.t]))
		for hop in troop.path:
			order.append(hop)
		order.append(-1)
		total += troop.strength
	return {"terms": order, "strength": total, "eta": troops[-1].arrival - g.s.t, "troops": troops}


static func send(g, f: int, site: int, terms: PackedInt64Array) -> bool:
	var plan := offer(g, f, site)
	if not plan or terms != plan.terms:
		return false
	var job: Dictionary = g.job_at(site)
	if job.f == f:
		g.s.f[f].u -= plan.strength
		job.counter = {"start": g.s.t, "arrival": g.s.t + plan.eta, "strength": plan.strength}
	else:
		job.relief = plan.troops
	return true


static func advance(g, job: Dictionary):
	# A relief column that lost a stop before arrival cannot reach
	# the destination. A guard already inside stays for the whole battle.
	if job.has("relief"):
		for troop in job.relief.duplicate():
			if troop.arrival < g.s.t:
				continue
			var road: PackedInt32Array = troop.path
			for j in range(road.size() - 1):
				if g.s.who[road[j]] != troop.f or g.front_access.open_ground(g, troop.f, road[j], g.positions[road[j+1]]) < 0:
					job.relief.erase(troop)
					break
	if job.has("counter") and not job.counter.get("joined", false):
		# The second wave must use the original departure town and road.
		# A recall spends the one response but returns the uncommitted squads.
		if not g.march_supplied(job):
			g._return_squads(job.f, job.counter.strength)
			job.erase("counter")
			job.counter_recalled = true
		elif job.counter.arrival == g.s.t:
			job.counter.joined = true
			job.units += job.counter.strength
			job.power += job.counter.strength
