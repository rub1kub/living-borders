extends SceneTree
## godot --headless --path prototype --script ../tools/ice_plot_check.gd
## Local simulation only. A fixed landing must never rewire an existing road.
const Game = preload("res://game.gd")
const WHITE_TRAIL := 0
const SHORE_ICE := 1
const CUSTOM_BANK := Vector2(254, 104)
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ice plot ", label)
	return ok


func advance(g, seconds: int):
	for t in seconds:
		g.tick([])


func frozen(f := 0, custom := false):
	var g := Game.new(13)
	advance(g, Game.FIRST)
	var p = g.s.f[f]
	# The reverse crossing exercises the same card regardless of deck order.
	if SHORE_ICE not in p.hand:
		p.hand[0] = SHORE_ICE
	check(g.act(f, Game.PICK, SHORE_ICE, p.draft), "pick shore ice")
	var origin := 2 if f == 0 else 7
	var started: bool = g.found(f, CUSTOM_BANK) if custom else g.act(f, Game.SETTLE, origin)
	check(started, "settle near bank")
	advance(g, 12)
	check(g.s.who[origin] == f and g.iced(2, 7), "card froze the crossing")
	return g


func landing(f: int, target: int, offset: Vector2):
	var g = frozen(f)
	var bot = g.rate(f, target, Game.SETTLE)
	var pos: Vector2 = g.positions[target]
	var point := pos + offset
	var q = g.plot(f, point)
	check(not bot.err and bot.g == 4 and bot.w == 4 and bot.time == 12, "regular site price")
	check(not q.err and q.b == target and q.pos == pos and q.a == bot.a, "same landing and origin")
	check(q.g == bot.g and q.w == bot.w and q.time == bot.time, "same costs and duration")
	var p = g.s.f[f]
	p.w = 3
	check(not g.found(f, point) and p.w == 3 and not g.s.jobs, "shortfall still applies")
	p.w = 4
	var grain: int = p.g
	var roads: Array = g.adj.duplicate(true)
	var bridges: Array = g.s.bridges.duplicate(true)
	if not check(g.found(f, point), "manual settlement accepted"):
		return
	var job = g.job_at(target)
	check(job.a == bot.a and job.end == g.s.t + 12 and job.kind == Game.SETTLE, "issued order")
	check(p.w == 0 and p.g == grain - 4, "charged once")
	check(g.s.plots.is_empty() and g.adj == roads and g.s.bridges == bridges, "no road changes")
	p.w = 8
	p.g = 8
	check(not g.found(f, point) and g.s.jobs.size() == 1, "site reserved during construction")
	advance(g, 12)
	check(g.s.who[target] == f and g.positions[target] == pos, "settled at exact endpoint")
	check(not g.found(f, point) and g.iced(2, 7), "occupied bank remains protected")


func restrictions():
	var g = frozen()
	var bank: Vector2 = g.positions[7]
	var off_site := bank + Vector2(3, 0)
	g.s.f[0].move = 1
	check(not g.found(0, off_site), "other cell cannot move the frozen endpoint")
	check(not g.found(0, bank, 2) and g.s.f[0].move == 1, "relocation cannot reuse the endpoint")
	check(not g.found(1, bank, g.capital(1)), "capital cannot replace the frozen endpoint")
	check(not g.found(2, bank), "ice alone is not a supply route")
	check(g.positions[7] == bank and g.s.plots.is_empty() and g.iced(2, 7), "no displaced ice")
	var grid = g.frontier.grid
	var idx: int = grid.index_of(bank)
	g.s.claims.append({"f": 1, "cells": PackedInt32Array([idx])})
	check(not g.found(0, bank), "rival claim")
	g.s.claims.clear()
	g.s.works.append({"pos": bank + Vector2(8, 0)})
	check(not g.found(0, bank), "clearance from buildings")
	g.s.works.clear()
	g.frontier.place(g.s, idx, 1)
	check(not g.found(0, bank), "rival ownership")
	g.frontier.place(g.s, idx, -1)
	var cut: int = grid.index_of(g.positions[2].lerp(bank, .04))
	g.frontier.place(g.s, cut, 1)
	check(not g.found(0, bank), "hostile roadblock")
	g.frontier.place(g.s, cut, 0)
	advance(g, 20)
	var paid = g.plot(0, bank)
	check(not g.iced(2, 7) and not paid.err and paid.w == 6 and paid.time == 15, "thaw restores fare")


func relocation():
	var g = frozen(0, true)
	var copy := Game.new(13)
	copy.s = g.s.duplicate(true)
	copy.apply_plots()
	check(copy.s.bridges == g.s.bridges and copy.positions[2] == CUSTOM_BANK, "restored snapshot")
	g.freeze(1, 16, 30)
	g.s.f[0].move = 1
	if not check(g.found(0, Vector2(305, 181), 2), "move a custom village"):
		return
	check(g.iced(2, 7), "ice retained while endpoints are unchanged")
	advance(g, 12)
	check(g.positions[2] == g.map_data.sites[2] and g.s.who[2] < 0, "plot released")
	check(7 in g.adj[2] and not g.iced(2, 7), "restored atlas edge did not inherit the ice")
	check(g.iced(1, 16), "other crossings unaffected")


func white_trail():
	var g = frozen(0, true)
	var dest := Vector2(302, 55)
	g.s.f[0].cards[WHITE_TRAIL] = 1
	g.s.f[0].move = 1
	var q = g.plot(0, dest, 2)
	if not check(not q.err and not q.sea and g.found(0, dest, 2), "overland move"):
		return
	# Returning site 2 to its original bank turns the dry 2-3 road into a ferry.
	advance(g, 12)
	check(g.s.who[q.b] == 0 and g.cross(2, q.b), "restored road now crosses water")
	check(g.s.bridges.is_empty() and g.new_roads.is_empty(), "no ice or diagonal from an unused bank")


func water_move(custom: bool):
	var g = frozen(0, custom)
	advance(g, 20)
	g.s.f[0].cards[WHITE_TRAIL] = 1
	g.s.f[0].move = 1
	var dest: Vector2 = g.positions[7]
	var q = g.plot(0, dest, 2)
	if not check(not q.err and q.sea and q.b == 7 and g.found(0, dest, 2), "move across water"):
		return
	var roads: Array = g.new_roads.duplicate(true)
	var revision: int = g.plot_revision
	advance(g, 12)
	check(g.s.who[7] == 0 and g.cross(2, 7), "both routes cross water")
	check(g.plot_revision == revision + int(custom), "only rebuild to release a custom plot")
	for road in g.new_roads:
		check(road in roads, "no extra diagonal after moving")
	if custom:
		check(g.s.bridges.is_empty(), "ice cannot follow a displaced bank even across water")
	else:
		check(g.iced(2, 7) and g.s.bridges.size() == 1 and g.s.bridges[0].end == g.s.t + 30, "valid trail")


func combined_ice(bot: bool, copies: int):
	var g = frozen()
	# Let the planner's initial delay elapse. Reserve the other available
	# sites so it can spend the last four wood on the same landing as a player.
	g.planner.turn(g, 0)
	advance(g, 4)
	var p = g.s.f[0]
	p.cards[WHITE_TRAIL] = 1
	p.cards[SHORE_ICE] = copies
	p.g = 16
	p.w = 16
	for i in [1, 3, 4]:
		check(g.act(0, Game.SETTLE, i), "concurrent settlement")
	if bot:
		g.planner.turn(g, 0)
	else:
		check(g.found(0, g.positions[7]), "manual ice landing")
	var job = g.job_at(7)
	if not check(job and job.kind == Game.SETTLE and job.a == 2, "settle across 2-7, bot=%s" % bot):
		return
	check(job.end == g.s.t + 12 and p.g == 0 and p.w == 0, "same landing fee and duration")
	advance(g, 12)
	check(g.s.who[7] == 0 and g.iced(2, 7) and g.iced(1, 16), "both ice effects active")
	check(g.s.plots.is_empty() and g.new_roads.is_empty(), "fixed landing preserves roads")
	var seen := {}
	for h in g.s.bridges:
		var key: int = g.edge(h.a, h.b)
		check(not seen.has(key) and h.b in g.adj[h.a] and g.cross(h.a, h.b), "one ice per crossing")
		seen[key] = true
		var duration := 20 * copies
		if key == g.edge(2, 7):
			duration = maxi(duration, 30)
		check(h.end == g.s.t + duration, "longer ice effect prevails")


func _initialize():
	landing(0, 7, Vector2.ZERO)
	landing(1, 2, Vector2(-.25, .25))
	restrictions()
	relocation()
	white_trail()
	for custom in [false, true]:
		water_move(custom)
	for copies in [1, 2]:
		combined_ice(false, copies)
		combined_ice(true, copies)
	print("ice_plot checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
