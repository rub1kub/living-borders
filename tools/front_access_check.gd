extends SceneTree
## godot --headless --path prototype --script ../tools/front_access_check.gd -- --silent
const Game = preload("res://game.gd")
const World = preload("res://maps/world.gd")
const Access = preload("res://front_access.gd")
var checks := 0
var failed := 0


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", label)
	return ok


func lane(strait := false):
	# Two opposing capitals, one vacant site directly between them, and
	# a third country. The apparent direct road represents a moved plot.
	var g = Game.new(257)
	var grid = g.frontier.grid
	grid._sites = grid._sites.duplicate()
	grid._sites.fill(1)
	g.s.land.fill(0)
	for country in g.seats:
		g.s.area[country] = [0, 0]
	g.positions[0] = grid.center(40 * grid.W + 25)
	g.positions[4] = grid.center(40 * grid.W + 95)
	g.positions[5] = grid.center(40 * grid.W + 145)
	g.frontier.index_centres()
	g.adj[0].append(5)
	g.adj[5].append(0)
	g.adj[4].append(5)
	g.adj[5].append(4)
	for x in range(25, 146):
		if strait and x >= 48 and x < 72:
			grid._sites[40 * grid.W + x] = 0
		elif x < 43 or x >= 82:
			g.frontier.place(g.s, 40 * grid.W + x, int(x >= 82))
	return g


func road():
	var g = lane()
	var access := Access.new()
	var s: Dictionary = g.s
	var grid = g.frontier.grid
	var seam: int = grid.W * 40 + 63
	var plot: Vector2 = grid.center(40 * grid.W + 79)
	check(access.open_ground(g, 0, 0, plot) == 0, "New plot has a walking route")
	check(access.open_ground(g, 0, 0, g.positions[5]) == -1, "No transfer to an enemy")
	check(access.allows(g, 0, 0, 5), "Single capital and an open neutral approach")
	check(access.allows(g, 0, 0, g.BEACON), "Beacon remains a separate objective")
	check(not access.allows(g, 0, -1, 5), "Invalid source")
	s.who[4] = 1
	check(not access.allows(g, 0, 0, 5) and access.blocked_by(g, 0, 0, 5) == 4,
		"A road to the rear is blocked by the closer garrison")
	check(access.allows(g, 0, 0, 4), "The closer town can be attacked")
	check(access.first_town(g, 0, 5) == -1, "No target shortcut before war")
	s.t = 80
	check(g.act(0, g.TREATY, 1, g.treaties.WAR) and access.first_town(g, 0, 5) == 4,
		"Identify the actual town blocking the road")
	check(access.first_town(g, 0, 4) == -1, "Do not redirect a legal order")
	g.frontier.place(s, seam, 2)
	check(access.open_ground(g, 0, 0, plot) == -1, "Direct placement cannot bypass foreign territory")
	check(access.first_town(g, 0, 5) == -1, "Never suggest the same closed road through a third country")
	check(not access.allows(g, 0, 0, 4), "One-cell foreign border blocks a march immediately")
	check(access.blocked_by(g, 0, 0, 4) == g.capital(2), "Show the country holding the road")
	s.who[4] = -1
	check(not access.allows(g, 0, 0, 4), "Settlements and moves cannot cross a third country")
	g.frontier.place(s, seam, -1)
	s.who[4] = 0
	for x in range(82, 111):
		g.frontier.place(s, 40 * grid.W + x, 0)
	check(access.allows(g, 0, 4, 5), "Taking a frontline town unlocks the next step")
	check(access.open_ground(g, 0, 0, g.positions[4]) == 0, "Friendly reinforcements can reach the town")
	s.who[4] = -1
	s.who[5] = 0
	var taken := access.approach(g, 0, 0, 5, 1)
	g.frontier._claim(s, taken, 0, false)
	for x in range(25, 146):
		check(s.land[40 * grid.W + x] == 1, "The occupied road reaches the district at %d" % x)
	g.positions[5] += Vector2(0, 66)
	g.plot_revision += 1
	s.who[5] = 1
	var chain := access.approach(g, 0, 0, 5, 1)
	var last: int = grid.index_of(g.positions[5])
	check(chain.size() > 1 and chain[0] == last, "A displaced town invalidates the old road")
	for cell in chain:
		check(grid.center(last).distance_to(grid.center(cell)) <= grid.STEP, "No diagonal-only joins")
		last = cell


func port():
	var g = lane(true)
	var access := Access.new()
	var s: Dictionary = g.s
	var grid = g.frontier.grid
	check(access.allows(g, 0, 0, 5), "The far shore is open")
	check(access.open_ground(g, 0, 0, grid.center(40 * grid.W + 76)) == 1, "Far shore needs a ferry")
	check(access.open_ground(g, 0, 0, grid.center(40 * grid.W + 61)) == -1, "No sea endpoints")
	s.who[4] = 1
	check(not access.allows(g, 0, 0, 5), "No landing inland behind a defending town")
	check(access.allows(g, 0, 0, 4), "Coastal town is a legal first landing")
	var coast: int = 40 * grid.W + 46
	g.frontier.place(s, coast, 1)
	check(not access.allows(g, 0, 0, 4), "No sailing through an enemy-held departure bank")
	g.frontier.place(s, coast, -1)
	s.who[4] = 0
	var taken := access.approach(g, 0, 0, 4, 1)
	check(taken.size() == 24 and taken[-1] == 40 * grid.W + 72, "No annexation across the strait")
	for cell in taken:
		check(grid.site(cell) >= 0 and cell % grid.W >= 72, "Only the defending shore changes hands")


func opening(world):
	var g = Game.new(12071, world)
	var access := Access.new()
	for f in g.seats:
		var origin: int = g.capital(f)
		var open := false
		for target in g.adj[origin]:
			if target != g.BEACON and access.allows(g, f, origin, target):
				open = true
				break
		check(open, "%s ×%d opening for seat %d" % [world.kind, world.scale, f])
	if world.scale != 9:
		return
	var before := Time.get_ticks_usec()
	var roads := 0
	for pair in world.edges:
		if Game.BEACON in pair:
			continue
		var a: int = pair[0]
		var b: int = pair[1]
		g.s.who[a] = 0
		g.s.who[b] = 1
		g.s.land[g.frontier.grid.index_of(g.positions[b])] = 2
		access.allows(g, 0, a, b)
		roads += 1
	print("540 sites, ", roads, " initial route checks, ", Time.get_ticks_usec() - before, " us")


func civilian_area():
	var g = lane()
	var grid = g.frontier.grid
	var s: Dictionary = g.s
	s.who[4] = 1
	var row: int = grid.W * 40
	# Uncoloured street only 45px from a foreign hall. The neighbouring
	# field is ours, so an ordinary connectivity check alone would pass.
	for x in range(42, 80):
		g.frontier.place(s, row + x, 0)
	var road := row + 80
	var field := row + 79
	var polygon: PackedVector2Array = g.frontier.sector(grid.center(road))
	check(s.land[road] == 0 and g.frontier.guarded(g, 0, road), "Street belongs to the garrison")
	check(road not in g.frontier.preview(g, 0, polygon).cells, "Patrol quote excludes residential streets")
	check(g.plot(0, grid.center(road)).err != "", "No city foundation under enemy houses")
	s.claims.append({"f": 0, "start": 0, "end": 1, "next": 0, "cells": PackedInt32Array([road])})
	s.t = 1
	g.frontier.step(g)
	check(s.land[road] == 0, "An old patrol cannot take the street after the town changes hands")
	var fort := {"kind": g.Works.FORT, "pos": grid.center(field), "end": 1, "f": 0, "home": 0}
	g.frontier.built(g, fort)
	check(not s.land[road], "A building cannot claim a rival neighbourhood")
	s.t = 75
	g.act(0, g.TREATY, 1, g.treaties.WAR)
	check(g.route(0, 5) < 0 and not g.act(0, g.ATTACK, 5), "Rear capital blocked through the normal order API")
	check(road not in g.frontier.preview(g, 0, polygon).cells, "Declaring war grants no painting rights")
	s.f[0].u = 10
	s.f[0].g = 40
	s.f[0].w = 40
	if not check(g.act(0, g.ATTACK, 4), "The front town can be taken"):
		return
	var assault: Dictionary = g.job_at(4)
	s.t = assault.end
	g.finish(assault)
	check(s.who[4] == 0 and s.land[road] == 1, "Win transfers the garrison district")
	check(g.occupation(4, s.t) == 2 and g.occupation(4, s.t + 30) == 0, "Finite occupation defence")
	# Both previews use ordinary foot troops, not a timber siege.
	s.f[1].u = 10
	s.f[1].g = 40
	s.f[1].w = 40
	var counter: Dictionary = g.rate(1, 4, g.ATTACK)
	var guarded: int = g.defence(4)
	s.t += g.HOLD_GROUND
	var later: Dictionary = g.rate(1, 4, g.ATTACK)
	check(not counter.err and not later.err and guarded == g.defence(4) + 2 and counter.time == later.time + 6,
		"Counterattack takes longer until the town recovers %s, %s" % [counter, later])


func conquest_shape(capital: bool, coastal: bool):
	var g = lane(coastal)
	var s: Dictionary = g.s
	var grid = g.frontier.grid
	var row: int = 40 * grid.W
	var target := 5 if capital else 4
	if not capital:
		s.who[target] = 1
	else:
		# A fallen country's distant land is released, not inherited.
		g.frontier.place(s, row + 218, 1)
	# Ground belonging to a neighbour cannot be annexed along with the road.
	g.frontier.place(s, row + grid.W * 4 + 89, 2)
	s.t = 81
	s.f[0].u = 20
	s.f[0].g = 40
	s.f[0].w = 40
	s.f[0].skills[1] = 7
	var label := ("capital" if capital else "town") + (" coast" if coastal else " inland")
	var before: PackedByteArray = s.land.duplicate()
	var area: Array = s.area.duplicate(true)
	var rev: int = s.land_rev
	var shape: PackedInt32Array = g.frontier.capture_preview(g, target, 0)
	check(before == s.land and area == s.area and rev == s.land_rev and s.who[target] == 1,
		"Preview spends no territory " + label)
	var shown := {}
	for cell in shape:
		shown[cell] = true
	check(shown.size() == shape.size() and shown.has(grid.index_of(g.positions[target])),
		"Each affected cell shown once " + label)
	check(not shown.has(row + grid.W * 4 + 89) and not shown.has(row + 218), "Outside land excluded " + label)
	if not check(g.act(0, g.TREATY, 1, g.treaties.WAR) and g.act(0, g.ATTACK, target), "Send " + label):
		return
	var job: Dictionary = g.job_at(target)
	s.t = job.end
	g.finish(job)
	if not check(s.who[target] == 0, "Capture " + label):
		return
	var gained := 0
	var unmarked := 0
	for idx in grid.COUNT:
		if before[idx] != 1 and s.land[idx] == 1:
			gained += 1
			if not shown.has(idx):
				unmarked += 1
	check(not unmarked and gained == shown.size(), "%s preview %d cells, gained %d, unmarked %d" % [label, shown.size(), gained, unmarked])
	check(s.area[0][0] + s.area[0][1] == area[0][0] + area[0][1] + gained, "Count each gain once")


func simultaneous_defence(reverse: bool):
	var g = Game.new(143)
	g.s.t = 34
	g.s.next = 150
	for p in g.s.f:
		p.w = 40
		p.g = 40
		p.guard = false
	for order in [[0, 2], [0, 3], [1, 7], [1, 8]]:
		check(g.act(order[0], Game.SETTLE, order[1]), "Prepare a two-town front")
	while g.s.t < 61:
		g.tick([])
	check(g.act(1, Game.TREATY, 0, g.treaties.WAR), "Declare war before both marches")
	check(g.act(1, Game.ATTACK, 3), "Attack near a second garrison")
	var help := Game.Relief.offer(g, 0, 3)
	if not check(help and help.troops[0].source == 2 and g.act(0, Game.RELIEF, 3, 0, help.terms),
			"The neighbouring town sends its guard"):
		return
	check(g.act(1, Game.ATTACK, 2), "Attack the exposed donor")
	var attack: Dictionary = g.job_at(2)
	if not check(attack and attack.end == g.job_at(3).end, "Both battles end together"):
		return
	if reverse:
		g.s.jobs.reverse()
	while g.s.t < attack.end - 1:
		g.tick([])
	check(g.forecast(2, attack.power, attack.end).wins, "The donor is forecast to fall")
	g.tick([])
	check(g.s.who[2] == 1 and g.s.who[3] == 0, "A guard cannot win two battles on the same tick")
	check(not g._resolving and not Game.Relief.lent(g, 2, g.s.t), "The loan expires after resolution")


func second_wave(reopen: bool):
	var g = lane()
	var s: Dictionary = g.s
	var seam: int = g.frontier.grid.W * 40 + 63
	s.t = 81
	s.who[4] = 1
	s.f[0].u = 6
	s.f[1].guard = false
	if not check(g.act(0, Game.TREATY, 1, g.treaties.WAR) and g.act(0, Game.ATTACK, 4)
			and g.act(1, Game.MILITIA, 4), "Militia repels the first wave"):
		return
	var job: Dictionary = g.job_at(4)
	var plan := Game.Relief.offer(g, 0, 4)
	var reserve: int = s.f[0].u
	if not check(plan.get("strength") == 2, "An open road allows the deciding second wave"):
		return
	g.frontier.place(s, seam, 2)
	check(not Game.Relief.offer(g, 0, 4) and not g.act(0, Game.RELIEF, 4, 0, plan.terms)
		and s.f[0].u == reserve, "A newly closed road invalidates the quote before payment")
	g.frontier.place(s, seam, -1)
	if not check(g.act(0, Game.RELIEF, 4, 0, plan.terms) and s.f[0].u == reserve - 2
			and g.forecast(4, job.power, job.end).wins, "A paid wave changes the forecast"):
		return
	g.tick([])
	g.frontier.place(s, seam, 2)
	check(not g.forecast(4, job.power, job.end).wins, "No forecast through an occupied road")
	g.tick([])
	check(not job.has("counter") and s.f[0].u == reserve, "Recall the blocked wave exactly once")
	if not reopen:
		while s.t < job.end:
			g.tick([])
		check(s.who[4] == 1 and s.f[0].reports[0].get("blocked", false),
			"A lasting cut cancels the march with a road-specific explanation")
		return
	g.frontier.place(s, seam, -1)
	check(not g.act(0, Game.RELIEF, 4, 0, plan.terms), "Reopening a road cannot buy a third wave")
	while s.t < job.end:
		g.tick([])
	check(s.who[4] == 1 and s.f[0].reports[0].get("counter") == 0,
		"The original troops fight alone after the road reopens")


func returning_wave():
	for cancel_at in [81, 85, -1]:
		var g = lane()
		var s: Dictionary = g.s
		var p: Dictionary = s.f[0]
		s.t = 81
		s.who[4] = 1
		s.f[1].guard = false
		p.u = 6
		# Two copies give two free recruits beside the paid one at 01:30.
		p.cards[6] = 2
		p.choices = 2
		if not check(g.act(0, Game.TREATY, 1, g.treaties.WAR) and g.act(0, Game.ATTACK, 4)
				and g.act(1, Game.MILITIA, 4), "March with three squads against militia"):
			return
		var job: Dictionary = g.job_at(4)
		var plan := Game.Relief.offer(g, 0, 4)
		if not check(g.committed_units(job) == 3 and plan and g.act(0, Game.RELIEF, 4, 0, plan.terms),
				"Defensive militia is not part of the attacking column"):
			return
		check(job.units == 3 and g.committed_units(job) == 5 and p.u == 1, "Count the second wave in transit")
		if cancel_at != 81:
			while s.t < job.counter.arrival:
				g.tick([])
			check(job.units == 5 and g.committed_units(job) == 5, "Count the joined wave only once")
		if cancel_at >= 0:
			check(g.act(0, Game.TREATY, 1, g.treaties.PEACE) and g.act(1, Game.TREATY, 0, g.treaties.ACCEPT)
				and not g.job_at(4) and p.u == 6, "Truce returns both waves at %d" % cancel_at)
			continue
		while s.t < job.end - 1:
			g.tick([])
		check(p.u == 4 and g.cap(0) == 6, "Four at home before the town falls")
		g.tick([])
		check(s.who[4] == 0 and p.u == 7 and g.cap(0) == 7, "All three survivors fit after capture")


func ward_changes():
	var g = lane()
	var grid = g.frontier.grid
	var f = g.frontier
	var near: int = grid.index_of(g.positions[4])
	var outer: int = grid.index_of(g.positions[0] + Vector2(57, 0))
	check(not f.guarded(g, 2, near), "An empty site has no guard")
	g.s.who[4] = 1
	check(f.guarded(g, 2, near) and not f.guarded(g, 1, near), "The new town guards its own ground")
	check(f.guarded(g, 2, outer), "A capital protects its outer ring")
	g.s.who = g.s.who.duplicate()
	g.s.who[0] = 1
	check(not f.guarded(g, 2, outer), "A captured capital has the ordinary radius")
	g.positions[4] += Vector2(0, 96)
	f.index_centres()
	check(not f.guarded(g, 2, near), "Moving a town frees the old ground")
	var moved: int = grid.index_of(g.positions[4])
	check(f.guarded(g, 2, moved), "The new centre is protected")
	g.s.who[4] = -1
	check(not f.guarded(g, 2, moved), "A vacated town releases its ground")


func _init():
	ward_changes()
	for capital in [true, false]:
		for coastal in [true, false]:
			conquest_shape(capital, coastal)
	simultaneous_defence(false)
	simultaneous_defence(true)
	second_wave(true)
	second_wave(false)
	returning_wave()
	civilian_area()
	road()
	port()
	opening(World.new())
	for kind in World.TYPES:
		if kind == "classic":
			continue
		var world := World.new()
		if check(world.configure(kind, 12071, "", World.make_tiles(kind, 12071, 55), [], 1, 4), kind):
			opening(world)
	var large := World.new()
	if check(large.configure("islands", 197, "", World.make_tiles("islands", 197, 55), [], 9, 16), "540 sites"):
		opening(large)
	print("Front access: ", checks, " checks, ", failed, " failures")
	quit(int(failed != 0))
