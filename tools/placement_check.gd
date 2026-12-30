extends "deployment_check.gd"
## godot --headless --path prototype --script ../tools/placement_check.gd -- --silent --placement
## Independent ENet peers share only a loopback transport, never a SceneMultiplayer.

func cell(g, f: int) -> Vector2:
	var grid = g.frontier.grid
	var p: Vector2 = g.positions[g.capital(f)]
	for delta in [Vector2(12, 0), Vector2(-6, 3), Vector2(0, -3), Vector2.ZERO]:
		var i: int = grid.index_of(p + delta)
		if grid.site(i) >= 0:
			return grid.center(i)
	return Vector2.INF


func match_ready(host, guest) -> bool:
	host.game = Game.new(147)
	guest.game = Game.new(256)
	if not check(host.net.host(3, 1, LOOPBACK), "Host on loopback") or not check(guest.net.join(LOOPBACK), "Join"):
		return false
	if not await until(func(): return guest.net.humans == 2, "Lobby admitted"):
		return false
	check(not host.net.placement.active and not guest.net.placement.active, "No picks in the lobby")
	if not check(host.net.start_game(), "Start with one vacant seat"):
		return false
	return await until(func(): return guest.net.placement.active and host.net.placement.active, "Placement after loading")


func compare_starts(host, guest):
	var g = host.game
	check(host.game.positions == guest.game.positions and host.game.s.plots == guest.game.s.plots, "Shared coordinates")
	check(g.s.land == guest.game.s.land and g.s.area == guest.game.s.area, "Shared land and production")
	check(g.adj == guest.game.adj and g.new_ferries == guest.game.new_ferries, "Shared routes")
	check(g.s.t == 0 and guest.game.s.t == 0 and g.s.plots.size() == g.seats, "All start together")
	for f in g.seats:
		var idx: int = g.frontier.grid.index_of(g.positions[g.capital(f)])
		check(g.frontier.grid.site(idx) >= 0 and g.s.land[idx] == f + 1, "Valid ownership " + str(f))
		check(g.s.f[f].w == 9 and g.s.f[f].g == 9, "No placement cost for humans or bots")
	check(host.net.bots() == [2, 3], "Guest and host keep their original seats")


func island():
	var p := Player.new()
	var g = p.game
	var grid = g.frontier.grid
	var phase = p.net.placement
	phase.begin(p)
	# A one-cell island initially has no way to found a second settlement.
	# A second land cell across a short strait must unlock the same site.
	var point: Vector2 = grid.center(grid.index_of(Vector2(200, 235)))
	grid._sites = grid._sites.duplicate()
	grid._sites.fill(0)
	grid._sites[grid.index_of(point)] = 1
	check(phase.reason(g, point, phase.homes) == "placement.stranded", "Isolated island rejected")
	check(not phase.reserve(g, 0, point), "Host cannot lock a stranded start")
	var shore := point + Vector2(66, 63)
	grid._sites[grid.index_of(shore)] = 2
	check(phase.reserve(g, 0, point), "Small island with a nearby landing allowed")
	phase.close(p)
	p.net.free()
	p.free()


func run():
	island()
	var host := player("Host")
	var guest := player("Guest")
	if not await match_ready(host, guest):
		return finish()
	var g = host.game
	var point := cell(g, 2)
	check(not host.net.request_home(Vector2.INF) and not host.net.request_home(g.positions[g.BEACON]), "No water or NaN")
	check(not host.net.play(g.GUARD, 0, 0) and not guest.net.play(g.GUARD, 0, 0), "Match orders are locked")
	check(guest.net.request_home(point) and host.net.request_home(point), "Simultaneous picks")
	if not await until(func(): return guest.net.placement.message == "deployment.busy", "Rejected contested spot"):
		return finish()
	check(guest.net.placement.homes[0] == point and guest.net.placement.homes[1] == guest.net.placement.NONE,
		"First valid pick retained")
	check(not host.net.request_home(cell(g, 0)), "Confirmed seat cannot be stolen or silently reassigned")
	guest.net.placement.message = ""
	check(guest.net.request_home(point + Vector2(3, 0)), "Send adjacent position")
	if not await until(func(): return guest.net.placement.message == "deployment.busy", "Host enforces actual separation"):
		return finish()
	var other := cell(g, 0)
	check(guest.net.request_home(other), "Choose alternative")
	if not await until(func(): return not guest.net.placement.active and not host.net.placement.active, "Final snapshot"):
		return finish()
	check(g.positions[g.capital(0)] == point and g.positions[g.capital(1)] == other, "Both free picks kept")
	compare_starts(host, guest)
	check(guest.net.play(g.GUARD, 0, 0), "Orders unlock")
	await until(func(): return not g.s.f[1].guard and not guest.game.s.f[1].guard, "Regular snapshots resume")
	host.net.leave()
	guest.net.leave()
	if not await match_ready(host, guest):
		return finish()
	var confirmed := cell(host.game, 1)
	check(host.net.request_home(confirmed), "Host confirms first")
	host.net.placement.deadline = Time.get_ticks_msec() - 1
	if not await until(func(): return not guest.net.placement.active and not host.net.placement.active, "Timed fallback"):
		return finish()
	check(host.game.positions[host.game.capital(0)] == confirmed, "Timeout retained accepted pick")
	compare_starts(host, guest)
	host.net.leave()
	guest.net.leave()
	if not await match_ready(host, guest):
		return finish()
	check(host.net.request_home(cell(host.game, 3)), "Reserve and wait for guest")
	guest.net.leave()
	await until(func(): return host.net.humans == 1 and not host.net.placement.active, "Departure unblocks match")
	check(host.net.bots() == [1, 2, 3] and host.game.s.plots.size() == 4, "Departed seat becomes bot")
	finish()
