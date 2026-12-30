extends SceneTree
## godot --headless --path prototype --script ../tools/works_ext_check.gd -- --silent
## Real plot quotes on the classic coast. Only the treasury and claimed land
## are fixtures. Every kind must keep its exact price and supply conditions.
const Game = preload("res://game.gd")
const Economy = preload("res://economy.gd")
const W = Game.Works
const M = Game.Muster
var checks := 0
var errors := 0


func check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		errors += 1
		printerr("FAIL works: ", label)
	return value


func _test(kind: int):
	var name_key: String = W.NAMES[kind]
	var g := Game.new(111)
	var s = g.s
	var grid = g.frontier.grid
	var p: Dictionary = s.f[0]
	var home: int = g.capital(0)
	p.gold = 30
	p.w = 40
	for cell in grid.disc(g.positions[home], 107.):
		if grid.site(cell) >= 0:
			g.frontier.place(s, cell, 0)
	var spot := W.suggest(g, 0, home, kind)
	if not check(spot.is_finite(), name_key + " has a valid site"):
		return
	var offer := W.quote(g, 0, kind, spot)
	check(offer.a == home and offer.time == W.TIME[kind] and offer.w == W.COST[kind]
		and offer.gold == W.GOLD[kind], name_key + " exact price")
	var initial := Economy.capacity(g, 0)
	p.w = offer.w - 1
	check(not g.work(0, kind, spot) and not s.works and p.gold == 30
		and p.w == offer.w - 1, name_key + " insufficient wood is atomic")
	p.w = 40
	if offer.gold:
		p.gold = offer.gold - 1
		check(not g.work(0, kind, spot) and not s.works and p.w == 40
			and p.gold == offer.gold - 1, name_key + " insufficient gold is atomic")
	p.gold = 30
	if not check(g.work(0, kind, spot), name_key + " accepted"):
		return
	var b: Dictionary = s.works[0]
	if kind in [W.HARBOR, W.SHIPYARD]:
		check(W.water(g, b.launch), name_key + " launch on water")
	check(not g.work(0, kind, spot) and s.works.size() == 1 and p.gold == 30 - offer.gold
		and p.w == 40 - offer.w, name_key + " no duplicate charges")
	s.t = b.end - 1
	check(not W.active(g, home, kind) and W.count(g, 0, kind) == 0
		and Economy.capacity(g, 0) == initial, name_key + " construction has no effect")
	s.t = b.end
	check(W.active(g, home, kind) and W.count(g, 0, kind) == 1, name_key + " operational")
	var space := Vector3i.ZERO
	match kind:
		W.STORE: space = Vector3i(6, 12, 0)
		W.GRANARY: space = Vector3i(12, 0, 0)
		W.MARKET: space = Vector3i(0, 0, 12)
		W.FORT: _keep(g, home)
	check(Economy.capacity(g, 0) == initial + space, name_key + " matching capacity")
	if kind != W.FORT:
		check(not W.suggest(g, 0, home, kind).is_finite(), name_key + " one per city")
	g.frontier.place(s, grid.index_of(spot), -1)
	W.refresh(g)
	check(b.f == -1 and not W.operational(g, b) and W.count(g, 0, kind) == 0
		and Economy.capacity(g, 0) == initial, name_key + " loses benefits with land")
	g.frontier.place(s, grid.index_of(spot), 0)
	W.refresh(g)
	check(b.f == 0 and b.home == home and W.operational(g, b), name_key + " supplied after recapture")
	if kind in M.PLANTS:
		_production(g, b)


func _production(g, work: Dictionary):
	var view := preload("res://structures_view.gd").new()
	var kind: int = M.PLANTS.find(work.kind)
	var name_key: String = W.NAMES[work.kind]
	var p: Dictionary = g.s.f[0]
	p.g = 30
	p.gold = 30
	p.w = 40
	p.u = 1
	if not check(g.act(0, g.MUSTER, kind, M.ADD), name_key + " paid for a unit"):
		return
	var line: Dictionary = p.production[kind]
	var first: Dictionary = view._production(g, 0, g.s.t)
	check(first.has(work.pos) and first[work.pos].progress == 0., name_key + " activity starts on order")
	check(view._production(g, 1, g.s.t).is_empty(), name_key + " no enemy production signals")
	check(g.act(0, g.MUSTER, kind, M.CANCEL) and view._production(g, 0, g.s.t).is_empty(),
		name_key + " no completion after cancellation")
	if not check(g.act(0, g.MUSTER, kind, M.ADD), name_key + " reorder"):
		return
	g.s.t = line.end
	if kind == M.SQUAD:
		p.u = g.cap(0)
		M.tick(g, 0)
		var held: Dictionary = view._production(g, 0, g.s.t)
		check(held.has(work.pos) and held[work.pos].progress == 1. and held[work.pos].age < 0.,
			"Full reserve holds paid order without a false success")
		p.u -= 1
		g.s.t += 3
	M.tick(g, 0)
	var saved: Dictionary = g.s.duplicate(true)
	var signal_at: Dictionary = view._production(g, 0, g.s.t + .5)
	check(signal_at.has(work.pos) and signal_at[work.pos].age == .5 and line.finished == g.s.t,
		name_key + " actual completion signal")
	check(view._production(g, 0, g.s.t + 2.).is_empty(), name_key + " no lingering signal")
	check(saved == g.s, name_key + " painter never changes production or ships")


func _keep(g, home: int):
	var p: Dictionary = g.s.f[0]
	var b: Dictionary = g.s.works[0]
	for rank in [2, 3]:
		var offer := W.upgrade_quote(g, 0, 0)
		check(not offer.err and offer.level == rank, "valid upgrade quote")
		var before := Vector2i(p.w, p.gold)
		check(W.upgrade(g, 0, 0) and not W.upgrade(g, 0, 0)
			and before - Vector2i(p.w, p.gold) == Vector2i(offer.w, offer.gold), "one payment")
		g.s.t += offer.time - 1
		check(W.level(g, b) == rank - 1 and W.fort_bonus(g, home) == rank, "no early bonus")
		g.s.t += 1
		check(W.level(g, b) == rank and W.fort_bonus(g, home) == rank + 1, "upgraded defence")
	check(not W.upgrade(g, 0, 0) and W.fort_radius(g, 3) == W.fort_radius(g) * 1.5, "tier III")


func _initialize():
	for kind in range(1, W.NAMES.size()):
		_test(kind)
	print("Works: %d checks, %d failures" % [checks, errors])
	quit(1 if errors else 0)
