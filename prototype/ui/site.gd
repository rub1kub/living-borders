extends "dialog_layout.gd"
## Anchor the town inspector above the build shelf. Camera framing and
## pointer targets use the same physical extent, including at minimum HUD size.
const L = preload("res://i18n/catalog.gd")
const Game = preload("res://game.gd")
const SIZE := Vector2(832, 166)


func _panel(owner) -> Rect2:
	var rect := fit(owner, SIZE, .76)
	rect.position.y += (owner.builder.shelf_top(owner) - 9. - box(rect).end.y) / scale
	return rect


func top(owner) -> float:
	return box(_panel(owner)).position.y


func draw(owner):
	var rect := _panel(owner)
	var game = app.game
	var me: int = app.me
	var i: int = app.selected
	var s = game.s
	var f: int = s.who[i]
	var job: Dictionary = game.job_at(i)
	var mine: bool = f == me
	var x := rect.get_center().x
	var top := rect.position.y
	if f < 0 and i != Game.BEACON and not job:
		app.selected = -1
		return
	target(rect, "block")
	panel(rect, Color("10232afa"), app.GOLD, 7)
	var left := rect.position.x + 22
	var info := L.t("hud.central_island")
	var col: Color = app.GOLD
	if f >= 0:
		col = app.C[f]
		info = L.t("hud.your_land") if mine else game.country(f)
		if i == game.capital(f):
			if mine:
				info = L.t("plot.your_capital")
			elif game.country(f) == game.title(i):
				info = L.t("battle.capital")
			else:
				info = L.t("plot.rival_capital") % game.country(f)
		elif i == Game.BEACON:
			info = L.t("hud.held_by") + game.country(f)
	elif i != Game.BEACON:
		info = L.t("hud.unclaimed_land")
	text_at(left, top + 41, game.title(i), 29, col, app.head, 0, 248)
	text_at(left, top + 70, fit_name(info, app.body, 18, 254), 18, app.LOW, app.body, 0, 257)
	if f >= 0 and job.get("kind", -1) != Game.ATTACK and (mine or job or game.allied(me, f)):
		icon("guard", left + 11, top + 106, 23)
		text_at(left + 29, top + 112, L.t("hud.defense") + str(game.defence(i)), 17, app.BONE, app.bold, 0, 118)
		if mine and i != Game.BEACON:
			var v = s.villages[i]
			text_at(left, top + 146, L.t("hud.villagers_deliveries") % [v.n, v.saved], 16, app.LOW, app.body, 0, 252)
	draw_line(Vector2(x - 125, top + 18), Vector2(x - 125, top + 148), Color("49574f"))
	btn(Rect2(x + 360, top + 10, 44, 40), "close", "×", false, 23)
	var bx := x - 105
	if job:
		if job.kind == Game.ATTACK:
			app.combat.ongoing(app, self, job, left, bx, top)
			return
		var title = {Game.SETTLE: "hud.settling", Game.BUILD: "hud.building", Game.MOVE: "hud.relocating"}
		text_at(bx, top + 39, L.t(title[job.kind]) + "   ·   " + game.country(job.f), 21, app.C[job.f], app.bold, 0, 440)
		text_at(bx, top + 69, L.t("hud.s_left") % (job.end - s.t), 18, app.BONE, app.body, 0, 492)
		text_at(bx, top + 110, L.t("hud.order_in_progress"), 17, app.LOW, app.body, 0, 472)
		return
	if i == Game.BEACON and (s.t < game.open_at or mine):
		text_at(bx, top + 45, L.t("hud.hold_the_beacon_for_60_seconds"), 23, app.BONE, app.head, 0, 440)
		var msg = (
			L.t("hud.opens_in") + app.fmt(game.open_at - s.t)
			if s.t < game.open_at
			else L.t("hud.victory_in") + app.fmt(60 - s.held)
		)
		text_at(bx, top + 77, msg, 20, app.GOLD, app.bold)
		text_at(bx, top + 110, L.t("hud.keep_a_route_to_your_capital"), 17, app.LOW, app.body, 0, 472)
		return
	if mine:
		var village = s.villages[i]
		var stage = Game.Hearth.stage(village)
		var next = Game.Hearth.next_growth(village)
		var summary = L.t("growth.stage" + str(stage))
		if i not in game.connected(me):
			summary += "   ·   " + L.t("hud.cut_off_from_the_capital")
		elif next > 0:
			summary += "   ·   " + L.t("growth.next") % next
		if s.build[i] == 0 or village.get("auto_build", 0):
			text_at(bx, top + 30, summary, 17, app.BONE, app.bold, 0, 447)
			var detail = L.t("growth.automatic")
			if s.build[i]:
				detail = L.t("growth.rebuild") % [L.t(Game.KINDS[s.build[i]]), L.t(["", "growth.food", "growth.wood", "hud.2_defense"][s.build[i]])]
			text_at(bx, top + 56, detail, 16, app.LOW, app.body, 0, 478)
			for n in 3:
				var xx = bx + n * 164
				btn(
					Rect2(xx, top + 70, 154, 44),
					"build" + str(n + 1),
					L.t(Game.KINDS[n + 1]),
					s.build[i] == n + 1,
					17,
					s.f[me].w < 6 or (n == 2 and s.build[i] == Game.Works.FORT)
				)
				center(
					xx + 77,
					top + 141,
					[L.t("hud.3_food"), L.t("hud.3_wood"), L.t("hud.2_defense")][n],
					16,
					app.LOW, app.body, 146
				)
		else:
			var b = s.build[i]
			text_at(
				bx,
				top + 45,
				(
					L.t(Game.KINDS[b])
					+ "   ·   "
					+ ["", L.t("hud.3_food"), L.t("hud.3_wood"), L.t("hud.2_defense")][b]
				),
				23,
				app.BONE,
				app.head
			)
			text_at(
				bx,
				top + 88,
				summary,
				18,
				app.LOW, app.body, 0, 471
			)
		if i == game.capital(me) and Game.Plots.can_choose_home(game, me):
			btn(Rect2(left + 133, top + 85, 124, 38), "relocate_home", L.t("plot.move_home"), false, 15)
		if i != game.capital(me) and s.f[me].move > 0:
			btn(Rect2(left + 142, top + 84, 115, 43), "move", L.t("hud.move"), false, 15)
		return
	if game.allied(me, f):
		text_at(bx, top + 39, L.t("teams.ally") + "   ·   " + game.country(f), 22, app.MINT, app.bold, 0, 439)
		text_at(bx, top + 71, L.t("teams.hint"), 18, app.BONE, app.body, 0, 448)
		if game.countries() > 2:
			btn(Rect2(bx, top + 91, 217, 45), "talk" + str(f), L.t("hud.diplomacy"), false, 17)
		return
	app.combat.attack(app, self, i, left, bx, top)


# Search only on request. A suggestion uses the actual legal founding quote,
# including claimed land, crossings, and the adjacency of hand-placed towns.
func next_site(g, f: int, target_site: int) -> Vector2:
	var near := {}
	for i in g.reach(f):
		if g.s.who[i] < 0 and i != g.BEACON and i not in g.map_data.capitals:
			near[i] = true
	if near.is_empty():
		return Vector2.INF
	var seen := {target_site: true}
	var pending := [target_site]
	var cursor := 0
	var fallback := Vector2.INF
	while cursor < pending.size():
		var i: int = pending[cursor]
		cursor += 1
		if near.has(i):
			var offer: Dictionary = g.plot(f, g.positions[i])
			if offer.a >= 0 and offer.b == i:
				if not offer.err:
					return offer.pos
				if not fallback.is_finite():
					fallback = offer.pos
		for id in g.adj[i]:
			if seen.has(id) or id == g.BEACON or g.s.who[id] >= 0 or id in g.map_data.capitals:
				continue
			seen[id] = true
			pending.append(id)
	return fallback


func approach(owner):
	var g = owner.game
	var i: int = owner.selected
	if i < 0 or i >= g.positions.size() or g.s.who[i] == owner.me or g.job_at(i):
		return
	if g.route(owner.me, i) >= 0:
		owner.look_at_site(i)
		return
	var candidate := next_site(g, owner.me, i)
	if candidate.is_finite():
		owner.zoom_to(candidate)
		owner.builder.begin(owner, candidate)
		return
	# A wall of other countries might block all neutral routes. Show the
	# nearest supplied town and the front, never issue an order on its behalf.
	var base: int = g.capital(owner.me)
	for id in g._network(owner.me).towns:
		if g.positions[id].distance_squared_to(g.positions[i]) < g.positions[base].distance_squared_to(g.positions[i]):
			base = id
	owner.close_panel()
	owner.layers.mode = owner.layers.FRONTS
	owner.zoom_to(g.positions[base])
	owner.toast(L.t("combat.blocked"))
