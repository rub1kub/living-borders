extends SceneTree
## godot --headless --path prototype --script ../tools/teams_check.gd
## Append -- --bots to run full classic matches with four autonomous seats.
const Game = preload("res://game.gd")
const T = preload("res://treaties.gd")
const SIDES := [[0, 1, 2, 3], [0, 1, 0, 1], [0, 0, 1, 1]]
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL teams: ", label)
	return ok


func game(mode: int, beacon := false):
	var g = Game.new(123)
	g.s.beacon = beacon
	check(g.set_teams(mode, 2), "configure mode %d" % mode)
	return g


func step(g, seconds: int):
	for _i in seconds:
		g.tick([])


func winners(g) -> Array:
	return range(g.seats).filter(func(f): return g.won(f))


func setup():
	var g = Game.new(123)
	check(g.map_data.classic and g.seats == 4 and not g.s.teams, "classic free-for-all default")
	for mode in [1, 2, 0]:
		check(
			(
				g.set_teams(mode, 2)
				and g.s.sides == SIDES[mode]
				and g.s.teams == (mode != 0)
				and g.s.team_mode == mode
			),
			"change lobby mode to %d" % mode
		)
		for f in g.seats:
			for other in g.seats:
				check(
					g.allied(f, other) == (SIDES[mode][f] == SIDES[mode][other]),
					"mode %d, seats %d and %d" % [mode, f, other]
				)
		check(
			not g.allied(-1, 1) and not g.allied(0, g.seats) and not winners(g),
			"neutral and unfinished"
		)
	check(
		(
			not g.set_teams(2, 1)
			and not g.set_teams(2, 4)
			and not g.set_teams(3, 2)
			and not g.set_teams(1, 5)
			and g.s.sides == SIDES[0]
		),
		"invalid setups leave the previous lobby intact"
	)
	g.tick([])
	check(not g.set_teams(1, 2) and g.s.sides == SIDES[0], "sides locked after the start")


func budget(g, f: int) -> Vector2i:
	return Vector2i(g.s.f[f].g, g.s.f[f].w)


func diplomacy(mode: int, ally: int):
	var g = game(mode)
	check(
		(
			not g.act(0, Game.TREATY, ally, T.PEACE)
			and not g.act(ally, Game.TREATY, 0, T.PEACE)
			and g.s.offers.is_empty()
			and g.s.truce.is_empty()
		),
		"no truce with an ally"
	)
	var price := {T.FOOD: Vector2i(4, -4), T.WOOD: Vector2i(-4, 4), T.GIFT: Vector2i(3, 0)}
	for kind in price:
		var sender := budget(g, 0)
		var receiver := budget(g, ally)
		check(
			(
				g.act(0, Game.TREATY, ally, kind)
				and budget(g, 0) == sender
				and g.act(ally, Game.TREATY, 0, T.ACCEPT)
				and not g.act(ally, Game.TREATY, 0, T.ACCEPT)
				and budget(g, 0) == sender - price[kind]
				and budget(g, ally) == receiver + price[kind]
			),
			"allied trade or gift %d is settled exactly once" % kind
		)
	step(g, 60)
	g.s.who[1] = ally  # A town bordering our capital. No route or resource excuse.
	var before: Dictionary = g.s.f[0].duplicate(true)
	check(
		(
			g.route(0, 1) == g.capital(0)
			and not g.rate(0, 1, Game.ATTACK).err.is_empty()
			and not g.act(0, Game.ATTACK, 1)
			and not g.s.jobs
			and g.s.f[0] == before
		),
		"ally's town cannot be attacked"
	)
	g.s.who[1] = 3
	check(not g.act(0, Game.ATTACK, 1), "changing owner does not declare war")
	check(g.act(0, Game.TREATY, 3, T.WAR), "declare war on the new owner")
	check(g.act(0, Game.ATTACK, 1), "same town can be attacked when hostile")


func borders(mode: int, ally: int):
	var g = game(mode)
	step(g, 60)
	var grid = g.frontier.grid
	var line := PackedVector2Array([Vector2(173, 149), Vector2(235, 149)])
	var cells: PackedInt32Array = grid.outline(line, g.frontier.brush())
	for i in cells:
		if not g.s.land[i]:
			g.frontier.place(g.s, i, ally)
	var before: Dictionary = g.s.f[0].duplicate(true)
	var point := Vector2(228, 148)
	check(
		(
			g.s.land[grid.index_of(point)] == ally + 1
			and not g.found(0, point)
			and not g.work(0, Game.Works.MILL, point)
			and not g.s.jobs
			and not g.s.works
			and g.s.f[0] == before
		),
		"cannot found or build on an allied field"
	)
	check(
		not g.claim(0, line) and not g.s.claims and g.s.f[0] == before,
		"allied territory cannot be taken or charged"
	)
	# Declaring war allows a march, never a purchase of another country's fields.
	check(g.act(0, Game.TREATY, 3, T.WAR), "war with the rival district")
	var allied := PackedInt32Array()
	var enemy := PackedInt32Array()
	for i in cells:
		if g.s.land[i] != ally + 1:
			continue
		if grid.center(i).y < 149.:
			allied.append(i)
		else:
			g.frontier.place(g.s, i, 3)
			enemy.append(i)
	check(not enemy.is_empty() and not g.claim(0, line) and g.s.f[0] == before, "no wartime land purchase")
	# Open a neutral strip between the two protected districts.
	for i in enemy.duplicate():
		if grid.center(i).y < 154.:
			g.frontier.place(g.s, i, -1)
			enemy.erase(i)
	var q = g.frontier.preview(g, 0, line)
	if not check(
		not allied.is_empty() and not enemy.is_empty() and q.cells.size() > 2
		and q.foreign and q.u >= 1 and g.claim(0, line),
		"mixed claim includes reachable neutral fields only"
	):
		return
	for i in q.cells:
		if g.s.land[i]:
			check(false, "mixed preview would transfer occupied land")
			return
	# Late changes of owner protect both an ally and an enemy from the wave.
	g.frontier.place(g.s, q.cells[-1], ally)
	allied.append(q.cells[-1])
	g.frontier.place(g.s, q.cells[-2], 3)
	enemy.append(q.cells[-2])
	step(g, q.time)
	var intact := true
	for i in allied:
		intact = intact and g.s.land[i] == ally + 1
	for i in enemy:
		intact = intact and g.s.land[i] == 4
	check(intact and g.s.land[q.cells[0]] == 1 and not g.s.claims, "recheck ownership during capture")


func late_truce():
	var g = game(Game.FREE_FOR_ALL)
	step(g, g.open_at - 1)
	g.s.who[1] = 1
	g.s.who[3] = 0
	check(g.act(0, Game.TREATY, 1, T.PEACE), "offer before the unused Beacon opening")
	step(g, 2)
	check(
		(
			not g.act(0, Game.ATTACK, Game.BEACON)
			and g.act(1, Game.TREATY, 0, T.ACCEPT)
			and not g.act(0, Game.ATTACK, 1)
		),
		"late acceptance blocks combat without a Beacon"
	)
	step(g, 59)
	check(g.peace(0, 1), "late truce lasts its full minute")
	g.tick([])
	check(not g.at_war(0, 1) and g.act(0, Game.TREATY, 1, T.WAR), "declare after truce expires")
	check(not g.peace(0, 1) and g.act(0, Game.ATTACK, 1), "attack after expiry")
	check(
		(
			g.act(1, Game.TREATY, 0, T.PEACE)
			and g.act(0, Game.TREATY, 1, T.ACCEPT)
			and g.peace(1, 0)
			and not g.s.jobs
		),
		"new late truce cancels a live attack"
	)


# Seed connected routes only. Every capital still falls to a priced attack,
# with normal travel time, garrison, elimination and victory checks.
func route(g, f: int, sites: Array):
	for i in sites:
		g.s.who[i] = f
	g.s.f[f].u = g.cap(f)


func capture(g, attacker: int, owner: int) -> bool:
	var target: int = g.capital(owner)
	if not check(g.act(owner, Game.GUARD, 0, 0), "manual defence for the scripted defeat"):
		return false
	if not check(g.act(attacker, Game.TREATY, owner, T.WAR), "declare before besieging the capital"):
		return false
	if not check(g.act(attacker, Game.ATTACK, target), "start siege %d -> %d" % [attacker, owner]):
		return false
	var end: int = g.job_at(target).end
	step(g, end - g.s.t - 1)
	check(g.alive(owner) and not winners(g), "no early elimination or win")
	g.tick([])
	return check(g.s.who[target] == attacker and not g.alive(owner), "capital fell on schedule")


func capitals(mode: int):
	var g = game(mode)
	step(g, 60)
	route(g, 0, [3, 8, 13])
	route(g, 2, [12, 17, 18])
	if mode == Game.TWO_TEAMS:
		check(
			g.route(0, g.capital(2)) == 13 and not g.act(0, Game.ATTACK, g.capital(2)),
			"adjacent allied capital is protected"
		)
	if not capture(g, 0, 1) or not capture(g, 2, 3):
		return
	check(g.countries() == 2 and g.alive(0) and g.alive(2), "two surviving capitals")
	if mode == Game.TWO_TEAMS:
		check(winners(g) == [0, 2] and g.s.reason == "event.last_team", "both living allies win")
	else:
		check(not winners(g), "two free-for-all players must still fight")
		if capture(g, 0, 2):
			check(winners(g) == [0] and g.s.reason == "event.last_capital", "sole winner")


func comeback():
	var g = game(Game.COOP)
	step(g, 60)
	route(g, 2, [14, 9])
	route(g, 0, [3, 8, 13, 1, 16])
	if not capture(g, 2, 1):
		return
	check(
		(
			not winners(g)
			and g.allied(0, 1)
			and g.side_alive(1) == 1
			and not g.act(1, Game.GUARD, 0, 1)
		),
		"eliminated partner is out but still belongs to the side"
	)
	if capture(g, 0, 2) and capture(g, 0, 3):
		check(
			winners(g) == [0, 1] and g.s.winner == 0 and not g.alive(1) and g.s.defeats[1].f == 2,
			"eliminated partner shares victory without resurrection"
		)


func beacon(mode: int, ally: int):
	var g = game(mode, true)
	step(g, g.open_at)
	route(g, 0, [3])
	route(g, ally, [g.capital(ally) + 3])
	if not check(g.act(0, Game.ATTACK, Game.BEACON), "take the Beacon"):
		return
	step(g, g.job_at(Game.BEACON).end - g.s.t)
	check(
		g.s.who[Game.BEACON] == 0 and not g.act(ally, Game.ATTACK, Game.BEACON),
		"ally cannot steal the Beacon"
	)
	step(g, Game.HOLD - 1)
	check(not winners(g) and g.s.held == Game.HOLD - 1, "no win one second early")
	g.tick([])
	check(
		(
			g.s.winner == 0
			and g.s.reason == "event.beacon_held"
			and winners(g) == [0, ally]
			and g.countries() == 4
		),
		"Beacon victory shared by teammates"
	)


func bots(mode: int, active_beacon: bool):
	var g = game(mode, active_beacon)
	var seats := range(g.seats)
	while g.s.t < 1800 and g.s.winner < 0:
		g.tick(seats)
		for j in g.s.jobs:
			if j.kind == Game.ATTACK and j.start == g.s.t and g.allied(j.f, g.s.who[j.b]):
				check(false, "bot attacked its own side")
				return
		for offer in g.s.offers.values():
			if offer[3] == T.PEACE and g.allied(offer[0], offer[1]):
				check(false, "bot offered an ally a truce")
				return
		for order in g.s.claims:
			if order.start != g.s.t:
				continue
			for cell in order.cells:
				if g.allied(order.f, g.s.land[cell] - 1):
					check(false, "bot attempted to annex allied land")
					return
	var result := winners(g)
	print(
		"Bots mode=",
		mode,
		" beacon=",
		active_beacon,
		" t=",
		g.s.t,
		" winners=",
		result,
		" ",
		g.s.reason
	)
	check(
		(
			result.size() == 2
			and g.alive(g.s.winner)
			and (
				g.s.reason == "event.last_team"
				or (active_beacon and g.s.reason == "event.beacon_held")
			)
		),
		"classic bot match reaches a shared victory"
	)


func _initialize():
	setup()
	diplomacy(1, 2)
	diplomacy(2, 1)
	borders(1, 2)
	borders(2, 1)
	late_truce()
	capitals(1)
	capitals(0)
	comeback()
	beacon(1, 2)
	beacon(2, 1)
	if "--bots" in OS.get_cmdline_user_args():
		for mode in [1, 2]:
			for enabled in [false, true]:
				bots(mode, enabled)
	print("Teams: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
