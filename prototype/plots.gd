extends RefCounted
## A site number is a stable identifier in orders and network snapshots. The
## player picks the actual ground, independently of the layout of the atlas.
const L = preload("res://i18n/catalog.gd")


static func radius(g) -> float:
	return 178.0 if g.map_data.scale == 1 else 310.0


static func spacing(g) -> float:
	return 47.0 if g.map_data.scale == 1 else 70.0


static func water(grid, a: Vector2, b: Vector2) -> bool:
	var steps := ceili(a.distance_to(b) / grid.STEP)
	for n in range(1, steps):
		if grid.site(grid.index_of(a.lerp(b, float(n) / steps))) < 0:
			return true
	return false


static func site_error(g, f: int, i: int) -> String:
	var pos: Vector2 = g.positions[i]
	var cell: int = g.frontier.grid.index_of(pos)
	var s = g.s
	if s.land[cell] not in [0, f + 1]:
		return L.t("plot.occupied")
	for plan in s.claims:
		if plan.f != f and cell in plan.cells:
			return L.t("rules.order_in_progress")
	for patch in s.plots:
		if i != patch and pos.distance_squared_to(g.positions[patch]) < spacing(g) ** 2:
			return L.t("plot.close")
	for b in s.works:
		if pos.distance_squared_to(b.pos) < g.Works.CLEARANCE ** 2:
			return L.t("works.distance")
	return ""


static func quote(g, f: int, point: Vector2, from: int = -1) -> Dictionary:
	var s = g.s
	var q := {
		"err": "", "a": -1, "b": -1, "pos": point, "sea": false, "crop": false,
		"time": 12, "g": 4 if from < 0 else 0, "w": 4 if from < 0 else 0, "u": 0, "power": 0
	}
	var grid = g.frontier.grid
	var cell: int = grid.index_of(point)
	if not g.alive(f) or s.winner >= 0 or from < -1:
		q.err = L.t("rules.unavailable")
		return q
	if grid.site(cell) < 0:
		q.err = L.t("plot.land")
		return q
	q.crop = g.frontier.yields[cell] == 0
	var owner: int = s.land[cell] - 1
	if owner != -1 and owner != f:
		q.err = L.t("plot.occupied")
		return q
	# Ice belongs to an existing crossing. A founding click in the vacant
	# end's grid cell uses that exact site, never a new position for its ID.
	var booked := {}
	var at_site: int = g.frontier.centres.get(cell, -1)
	var ice_site := -1
	for h in s.bridges:
		if h.end <= s.t:
			continue
		booked[h.a] = true
		booked[h.b] = true
		if from >= 0 or (at_site != h.a and at_site != h.b):
			continue
		if (
			s.who[at_site] < 0 and at_site not in g.map_data.capitals
			and h.b in g.adj[h.a] and g.cross(h.a, h.b)
		):
			ice_site = at_site
	if from == g.capital(f):
		if at_site != from and booked.has(at_site):
			q.err = L.t("plot.close")
			return q
		return _capital(g, f, q)
	if ice_site >= 0:
		booked.erase(ice_site)
		point = g.positions[ice_site]
		q.pos = point
	for b in s.works:
		if point.distance_squared_to(b.pos) < g.Works.CLEARANCE ** 2:
			q.err = L.t("works.distance")
			return q
	if from >= 0 and (
		from >= s.who.size() or from == g.BEACON or from == g.capital(f)
		or s.who[from] != f or g.job_at(from) or s.f[f].move < 1
	):
		q.err = L.t("rules.can_t_relocate")
		return q
	for job in s.jobs:
		if from >= 0 and job.a == from:
			q.err = L.t("rules.order_in_progress")
			return q
		booked[job.b] = true
		booked[job.a] = true
	for order in s.claims:
		if order.f != f and cell in order.cells:
			q.err = L.t("rules.order_in_progress")
			return q
	var nearest := INF
	var gap := spacing(g)
	var positions: Array = g.positions
	for i in positions.size():
		if i == g.BEACON and not s.beacon:
			continue
		var d: float = positions[i].distance_squared_to(point)
		if i == g.BEACON or s.who[i] >= 0 or booked.has(i):
			if d < gap * gap:
				q.err = L.t("plot.close")
				return q
		elif d < nearest and i not in g.map_data.capitals:
			nearest = d
			q.b = i
	if q.b < 0:
		q.err = L.t("plot.full")
		return q
	var range_limit := radius(g)
	var distance := INF
	var reach := range_limit * 2. if owner == f else range_limit
	var blocked := false
	var linked = g._network(f).towns
	# Reuse the regular site order, including which bank supplies it and
	# whether this particular route is free. Keep the territorial check below.
	var fixed: Dictionary = {}
	if q.b == ice_site:
		fixed = g.rate(f, ice_site, g.SETTLE)
		if fixed.a < 0:
			q.err = fixed.err
			return q
		linked = [fixed.a]
	if from >= 0 and from not in linked:
		q.err = L.t("rules.no_route_to_the_capital")
		return q
	for i in linked:
		if from >= 0 and from != i:
			continue
		var d: float = point.distance_to(positions[i])
		if d >= distance:
			continue
		# A player may land near the far end of any existing causeway or
		# ferry, including long straits on the geographic maps.
		var landing: bool = q.b in g.adj[i] and nearest < (range_limit * .5) ** 2
		if d > reach and not landing and (d > 2.6 * range_limit or (not g.family(f, 0) and not g.Works.active(g, i, g.Works.SHIPYARD))):
			continue
		var steps := ceili(d / grid.STEP)
		var sea := false
		var open := true
		for n in range(1, steps):
			var idx: int = grid.index_of(positions[i].lerp(point, float(n) / steps))
			var country: int = s.land[idx] - 1
			if country >= 0 and not g.allied(f, country):
				blocked = true
				open = false
				break
			if grid.site(idx) < 0:
				sea = true
		if open and (d <= reach or landing or sea):
			q.a = i
			q.sea = sea
			distance = d
	if q.a < 0:
		q.err = L.t("plot.blocked" if blocked else "plot.far")
		return q
	if fixed:
		q.merge(fixed, true)
		q.crop = g.is_crop(ice_site)
		q.fixed = true
		return q
	if q.sea and from < 0 and not g.family(f, 0) and not g.Works.active(g, q.a, g.Works.SHIPYARD):
		q.w += 2
		q.time += 3
	if q.g > s.f[f].g:
		q.err = L.t("rules.food_shortfall") % (q.g - s.f[f].g)
	elif q.w > s.f[f].w:
		q.err = L.t("rules.wood_shortfall") % (q.w - s.f[f].w)
	return q


static func can_choose_home(g, f: int) -> bool:
	var s = g.s
	if not g.alive(f) or s.t >= 60 or s.plots.has(g.capital(f)) or g.count(f) != 1:
		return false
	for group in [s.jobs, s.claims, s.works]:
		for action in group:
			if action.f == f or action.get("b", -1) == g.capital(f):
				return false
	return s.f[f].get("settled", false) == false


static func _capital(g, f: int, q: Dictionary) -> Dictionary:
	var i: int = g.capital(f)
	q.a = i
	q.b = i
	q.time = 0
	if not can_choose_home(g, f):
		q.err = L.t("plot.home_late")
	elif q.pos.distance_to(g.positions[i]) > radius(g) * .73:
		q.err = L.t("plot.home_far")
	else:
		for n in g.positions.size():
			if i == n or (g.s.who[n] < 0 and (n != g.BEACON or not g.s.beacon) and not g.job_at(n)):
				continue
			if q.pos.distance_to(g.positions[n]) < spacing(g) * 1.55:
				q.err = L.t("plot.close")
				break
	return q


static func commit(g, f: int, point: Vector2, from: int = -1) -> bool:
	var q := quote(g, f, point, from)
	if q.err:
		return false
	if q.get("fixed", false):
		return g.act(f, g.SETTLE, q.b)
	var s = g.s
	if from == g.capital(f):
		if q.pos != g.positions[from]:
			for bridge in s.bridges.duplicate():
				if bridge.a == from or bridge.b == from:
					s.bridges.erase(bridge)
		var fringe = g.frontier
		var extent: float = 37.0 if g.map_data.scale == 1 else 5.5 * fringe.tile_step
		for cell in fringe.grid.disc(g.positions[from], extent):
			if s.land[cell] == f + 1:
				fringe.place(s, cell, -1)
		s.plots[from] = [q.pos, from]
		g.apply_plots()
		for cell in fringe.grid.disc(q.pos, extent):
			if not s.land[cell]:
				fringe.place(s, cell, f)
		s.land_rev += 1
		return true
	s.plots[q.b] = [q.pos, q.a]
	g.apply_plots()
	s.f[f].w -= q.w
	s.f[f].g -= q.g
	if from >= 0:
		s.f[f].move -= 1
	g.start_job(f, g.MOVE if from >= 0 else g.SETTLE, q.b, maxi(0, from), q)
	return true


static func rebuild(g):
	# Never mutate atlas sites or their cache. An isolated preview and each
	# network participant can rebuild these roads from the same small patch.
	var previous: Array = g.positions
	g.positions = g.map_data.sites.duplicate()
	g.new_roads.clear()
	g.new_ferries.clear()
	var patches: Dictionary = g.s.plots
	for i in patches:
		g.positions[i] = patches[i][0]
	# Retiring a plot can restore its ID to another shore. Only check
	# restored sites here: a fresh snapshot may include new plots AND ice.
	for h in g.s.bridges.duplicate():
		if (
			(not patches.has(h.a) and previous[h.a] != g.positions[h.a])
			or (not patches.has(h.b) and previous[h.b] != g.positions[h.b])
		):
			g.s.bridges.erase(h)
	for neighbours in g.adj:
		neighbours.clear()
	for edge in g.map_data.edges:
		var a: int = edge[0]
		var b: int = edge[1]
		if patches.has(a) or patches.has(b):
			# An unused ID can come from a different continent. Do not
			# inherit its old neighbours after a free placement.
			var original: float = g.map_data.sites[a].distance_to(g.map_data.sites[b])
			var limit := maxf(radius(g), original + spacing(g))
			if g.positions[a].distance_squared_to(g.positions[b]) > limit * limit:
				continue
		g.adj[a].append(b)
		g.adj[b].append(a)
	var local_limit := radius(g) * .78
	for i in patches:
		var pos: Vector2 = g.positions[i]
		var parent: int = patches[i][1]
		for j in g.positions.size():
			if j == i or j in g.adj[i]:
				continue
			var limit := local_limit if j != parent else radius(g) * 2.6
			if pos.distance_squared_to(g.positions[j]) > limit * limit:
				continue
			if g.map_data.kind == "wall" and j != g.BEACON:
				var split: float = 420.0 * g.map_data.scale
				if j != parent and (pos.x < split) != (g.positions[j].x < split):
					continue
			g.adj[i].append(j)
			g.adj[j].append(i)
			g.new_roads.append([mini(i, j), maxi(i, j)])
		for j in g.adj[i]:
			if water(g.frontier.grid, pos, g.positions[j]):
				g.new_ferries[g.edge(i, j)] = true
	g.frontier.sites = g.positions
	g.frontier.index_centres()
