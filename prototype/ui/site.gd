extends "dialog_layout.gd"
## Anchor the town inspector above the build shelf. Camera framing and
## pointer targets use the same physical extent, including at minimum HUD size.
const L = preload("res://i18n/catalog.gd")
const Game = preload("res://game.gd")
const SIZE := Vector2(832, 166)
const FOCUS := ["", "city_trade.farming", "city_trade.forestry", "city_trade.defense"]
const SYMBOL := ["", "food", "wood", "guard"]

var _choice := 0
var _terms := []
var _shown := false


func reset():
	_choice = 0
	_terms = []
	_shown = false


# Keep a confirmation tied to this town, its current benefit and the quoted
# order. A snapshot can replace a village dictionary without changing the town.
func _order(owner, offer: Dictionary) -> Array:
	var g = owner.game
	var i: int = owner.selected
	var v: Dictionary = g.s.villages[i]
	return [
		g.get_instance_id(), owner.me, i, v.origin, v.born, g.s.build[i], v.auto_build,
		g._network(owner.me).linked[i], offer.g, offer.w, offer.u, offer.time
	]


func handle(owner, key: String) -> bool:
	if key.begins_with("restore_"):
		_trace(owner, key)
		return true
	if key == "close":
		reset()
		return false
	if key == "specialize_back" or (key == "esc" and _choice and not owner.popup):
		var reviewing: bool = _choice > 0 and owner.selected >= 0 and not owner.builder.active
		reset()
		return reviewing or key == "specialize_back"
	var preview := key in ["build1", "build2", "build3"]
	if not preview and key not in ["specialize_1", "specialize_2", "specialize_3"]:
		return false
	var g = owner.game
	var i: int = owner.selected
	var f: int = owner.me
	if (
		not owner.running or owner.spectating or owner.hidden_hud or owner.page or owner.popup
		or owner.builder.active or owner.builder.picked >= 0 or owner.sketching or owner.quote
		or i < 0 or i >= g.s.who.size() or i == Game.BEACON or g.s.who[i] != f
		or g.s.winner >= 0 or not g.alive(f) or g.job_at(i)
	):
		reset()
		return true
	var kind := int(key.right(1))
	var offer: Dictionary = g.rate(f, i, Game.BUILD, kind)
	if not preview and kind == _choice and _terms != _order(owner, offer):
		reset()
		return true
	if offer.err:
		return true
	if preview:
		_choice = kind
		_terms = _order(owner, offer)
		_shown = false
	elif _shown and kind == _choice:
		reset()
		owner.issue(Game.BUILD, i, kind)
	return true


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
	var own_town: bool = mine and i != Game.BEACON and job.get("kind", -1) != Game.ATTACK
	if _choice and (not own_town or job):
		reset()
	var x := rect.get_center().x
	var top := rect.position.y
	if f < 0 and i != Game.BEACON and not job:
		app.selected = -1
		return
	target(rect, "block")
	panel(rect, Color("10232afa"), app.GOLD, 7)
	var left := rect.position.x + 22
	draw_line(Vector2(x - 125, top + 18), Vector2(x - 125, top + 148), Color("49574f"))
	btn(Rect2(x + 360, top + 10, 44, 40), "close", "×", false, 23)
	var bx := x - 105
	if own_town and (not job or (job.kind == Game.BUILD and job.f == me)):
		var linked: bool = game._network(me).linked[i] != 0
		_focus(i, bx, top, job, linked)
		_town(i, left, top, linked, not job and not _choice)
		return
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
	if game.allied(me, f):
		text_at(bx, top + 39, L.t("teams.ally") + "   ·   " + game.country(f), 22, app.MINT, app.bold, 0, 439)
		text_at(bx, top + 71, L.t("teams.hint"), 18, app.BONE, app.body, 0, 448)
		if game.countries() > 2:
			btn(Rect2(bx, top + 91, 217, 45), "talk" + str(f), L.t("hud.diplomacy"), false, 17)
		return
	app.combat.attack(app, self, i, left, bx, top)


func _town(i: int, x: float, y: float, linked: bool, movable: bool):
	var g = app.game
	var v: Dictionary = g.s.villages[i]
	var home: bool = i == g.capital(app.me)
	var level := Game.Hearth.stage(v)
	var stage := L.t("growth.stage" + str(level))
	if home:
		stage = L.t("battle.capital") + "   ·   " + stage
	text_at(x, y + 35, g.title(i), 28, app.C[app.me], app.head, 0, 248)
	var watch: int = g.occupation(i, g.s.t)
	var lent: int = Game.Relief.lent(g, i, g.s.t)
	if lent:
		stage = L.t("war.away") % lent
	elif watch:
		stage = L.t("war.occupied") % [watch, v.watch_until - g.s.t]
	text_at(x, y + 60, stage, 17, app.BONE, app.bold, 0, 252)
	icon("guard", x + 11, y + 86, 23)
	text_at(x + 29, y + 92, L.t("hud.defense") + str(g.defence(i)), 17, app.BONE, app.bold, 0, 111)
	if movable and home and Game.Plots.can_choose_home(g, app.me):
		btn(Rect2(x + 136, y + 67, 121, 38), "relocate_home", L.t("plot.move_home"), false, 15)
	elif movable and not home and g.s.f[app.me].move > 0:
		btn(Rect2(x + 142, y + 67, 115, 38), "move", L.t("hud.move"), false, 15)

	var stats := L.t("hud.villagers_deliveries") % [v.n, v.saved]
	var left := Game.Hearth.next_growth(v)
	var note := L.t("city_trade.max_stage") if linked else L.t("city_trade.paused")
	var width := 252.
	if left:
		var goal: int = v.saved + left
		stats += "/" + str(goal)
		if linked:
			note = L.t("city_trade.next") % L.t("growth.stage" + str(level + 1))
			width = 173.
			var start := Vector2(x + 181, y + 143)
			draw_line(start, start + Vector2(71, 0), Color("455a5c"), 5)
			if v.saved:
				draw_line(start, start + Vector2(71. * v.saved / goal, 0), app.MINT, 5)
	text_at(x, y + 125, stats, 16, app.LOW, app.body, 0, 252)
	text_at(x, y + 148, note, 16, app.LOW if linked else app.RED, app.body, 0, width)


func _effect(kind: int, automatic := false) -> String:
	if kind == Game.Works.FORT:
		return L.t("hud.2_defense")
	var amount := 1 if automatic else 3
	return L.t("city_trade.food" if kind == Game.Works.MILL else "city_trade.wood") % [amount, Game.INCOME]


func _price(offer: Dictionary) -> String:
	return L.t("city_trade.price") % [offer.w, offer.time]


# The target is encoded in the button key. A snapshot that changes the
# recommended crossing between press and release cannot redirect the player.
func _trace(owner, key: String):
	var g = owner.game
	var i: int = owner.selected
	if (not owner.running or owner.spectating or owner.page or owner.popup or _choice
			or i < 0 or i >= g.s.who.size() or i == g.BEACON or g.s.who[i] != owner.me
			or not g.alive(owner.me) or g._network(owner.me).linked[i]):
		return
	var next: int = owner.layers.supply.crossing(g, owner.me, i)
	if key != "restore_" + str(next):
		return
	if next < 0:
		owner.close_panel()
		owner.layers.mode = owner.layers.SUPPLY
		owner.sea.reset_camera()
		return
	owner.look_at_site(next)
	owner.zoom_to(g.positions[next])


func _focus(i: int, x: float, y: float, job: Dictionary, linked: bool):
	var g = app.game
	var current: int = g.s.build[i]
	var auto: int = g.s.villages[i].auto_build
	var offer: Dictionary
	if _choice:
		offer = g.rate(app.me, i, Game.BUILD, _choice)
		if _terms != _order(app, offer):
			reset()
	var heading := L.t("city_trade.confirm" if _choice else "city_trade.title" if linked else "city_trade.cut")
	text_at(x, y + 32, heading, 22, app.GOLD if linked or _choice else app.RED, app.bold, 0, 235)
	var advice := ""
	if not linked and not _choice:
		var next: int = app.layers.supply.crossing(g, app.me, i)
		advice = L.t("city_trade.retake" if next >= 0 else "city_trade.relay")
		var caption := L.t("city_trade.crossing") % g.title(next) if next >= 0 else L.t("view.supply")
		btn(Rect2(x + 246, y + 4, 207, 36), "restore_" + str(next), caption, false, 18)
	elif linked and not _choice:
		btn(Rect2(x + 246, y + 4, 207, 36), "march_choose", L.t("war.choose"), false, 18)
	else:
		var status := L.t("city_trade.linked" if linked else "city_trade.cut")
		text_at(x + 448, y + 32, status, 16, app.MINT if linked else app.RED, app.bold, 2, 156)

	if _choice or job or (current and not auto):
		var kind: int = _choice if _choice else job.get("opt", current)
		var output := L.t(FOCUS[kind]) + "    " + _effect(kind)
		icon(SYMBOL[kind], x + 15, y + 61, 27)
		text_at(x + 38, y + 68, output, 21, app.BONE, app.bold, 0, 444)
		if _choice:
			var detail := L.t("city_trade.override")
			if auto == kind:
				detail = L.t("city_trade.before") % _effect(auto, true)
			elif auto:
				detail = L.t("city_trade.replace") % [L.t(FOCUS[auto]), _effect(auto, true)]
			if offer.err:
				detail = offer.err
			text_at(x, y + 96, detail, 17, app.RED if offer.err else app.LOW, app.body, 0, 482)
			# Keep both controls below the original three hit boxes. A double
			# click in the bottom of a choice must never pay for the order.
			btn(Rect2(x, y + 116, 142, 41), "specialize_back", L.t("city_trade.back"), false, 17)
			btn(
				Rect2(x + 153, y + 116, 329, 41), "specialize_" + str(kind),
				L.t("city_trade.choose") % _price(offer), not offer.err, 18, not offer.err.is_empty()
			)
			_shown = not offer.err
		else:
			var condition := L.t("city_trade.defense_rule" if kind == Game.Works.FORT else "city_trade.supply_rule")
			text_at(x, y + 101, condition, 17, app.LOW, app.body, 0, 482)
			var locked := advice if advice else L.t("city_trade.locked")
			if job:
				locked = L.t("city_trade.pending") % maxi(0, job.end - g.s.t)
			text_at(x, y + 141, locked, 18, app.GOLD if job else app.BONE, app.bold, 0, 482)
		return

	_options(i, x, y, auto, advice)


func _options(i: int, x: float, y: float, auto: int, detail: String):
	var offer: Dictionary
	if not detail:
		detail = (L.t("city_trade.residents") % [L.t(FOCUS[auto]), _effect(auto, true)] if auto
				else L.t("city_trade.automatic") % Game.Hearth.STAGE_DELIVERIES[1])
	text_at(x, y + 59, detail, 17, app.BONE, app.body, 0, 482)
	for kind in range(1, 4):
		var quote: Dictionary = app.game.rate(app.me, i, Game.BUILD, kind)
		# All three choices share one price. The first can always be
		# upgraded, even if the residents already chose farming.
		if kind == 1:
			offer = quote
		var b := Rect2(x + (kind - 1) * 164, y + 66, 154, 49)
		var disabled: bool = not quote.err.is_empty()
		var hover := target(b, "block" if disabled else "build" + str(kind)) and not disabled
		var fill := Color("14282e") if disabled else Color("365054") if hover else Color("20353b")
		panel(b, fill, app.GOLD if hover else Color("66716a"), 4, false)
		var label := L.t(FOCUS[kind])
		var effect := _effect(kind)
		if kind == auto:
			label = L.t("city_trade.active" if kind == Game.Works.FORT else "city_trade.upgrade")
			if kind == Game.Works.FORT:
				effect = L.t("city_trade.always")
		icon(SYMBOL[kind], b.position.x + 18, y + 78, 19)
		center(b.position.x + 88, y + 84, label, 17, app.LOW if disabled else app.BONE, app.bold, 116)
		center(b.get_center().x, y + 105, effect, 16, app.LOW if disabled else app.MINT, app.body, 143)
	var note: String = offer.err if offer.err else L.t("city_trade.permanent")
	text_at(x, y + 147, note, 16, app.RED if offer.err else app.LOW, app.body, 0, 270)
	text_at(x + 482, y + 147, _price(offer), 17, app.GOLD, app.bold, 2, 204)


var _front_key := []
var _front_town := -1


func front_town(owner, site: int) -> int:
	var g = owner.game
	var key := [g.get_instance_id(), g.s.t, g.s.land_rev, g.plot_revision, g.s.jobs.size(), site, owner.me]
	if key != _front_key:
		_front_key = key
		_front_town = g.front_access.first_town(g, owner.me, site)
	return _front_town


func approach(owner):
	var g = owner.game
	var i: int = owner.selected
	if i < 0 or i >= g.positions.size() or g.s.who[i] == owner.me or g.job_at(i):
		return
	if owner.march_origin >= 0 and g.route(owner.me, i) >= 0:
		owner.look_at_site(i)
		return
	# A changed border while the button was held must never redirect a click.
	if _front_town >= 0 and _front_town == g.front_access.first_town(g, owner.me, i):
		owner.look_at_site(_front_town)
		owner.zoom_to(g.positions[_front_town])
