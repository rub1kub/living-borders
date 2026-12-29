extends RefCounted
## Choose a tool, place its footprint, then approve the same price on the host.
const L = preload("res://i18n/catalog.gd")
const Works = preload("res://works.gd")
const INFO = ["plot.tip", "works.mill", "works.store", "works.defence", "works.port"]
# Sprites rise from their ground anchor. Include the mill sails and the yard crane.
const SIZE := [Vector2.ZERO, Vector2(27, 30), Vector2(24, 20), Vector2(33, 22), Vector2(31, 24)]
var picked := -1
var active := false
var kind := 0
var point := Vector2.INF
var offer := {}
var source := -1
var _picked_pos := Vector2.INF
var _last_tick := -1
var _last_order := -1
var _revision := -1
var _last_point := Vector2.INF


func close():
	picked = -1
	_picked_pos = Vector2.INF
	active = false
	point = Vector2.INF
	source = -1
	offer.clear()
	_last_point = Vector2.INF


func begin(app, pos := Vector2.INF, from := -1):
	picked = -1
	_picked_pos = Vector2.INF
	app.clear_claim()
	app.close_panel()
	app.selected = -1
	app.citizen = []
	app.moving = from
	app.popup = ""
	active = true
	kind = 0
	point = pos
	source = from
	offer = {}
	if app.sea.overview:
		app.zoom_to(app.game.positions[from if from >= 0 else app.game.capital(app.me)])
	refresh(app)


func pick(app, p: Vector2) -> bool:
	if active or app.sea.overview:
		return false
	var works: Array = app.game.s.works
	var q: Vector2 = app.sea.world(p)
	var pad := maxf(2., 4. / app.sea.factor)
	var best := INF
	var found := -1
	for i in works.size():
		var b = works[i]
		if not app.sea.visible_world.has_point(b.pos):
			continue
		var size: Vector2 = SIZE[b.kind]
		var rect := Rect2(b.pos.round() - size * Vector2(.5, 1.), size).grow(pad)
		var d := q.distance_squared_to(rect.get_center())
		if not rect.has_point(q):
			if b.kind != Works.SHIPYARD:
				continue
			var dock := Geometry2D.get_closest_point_to_segment(q, b.pos, b.launch)
			d = q.distance_squared_to(dock)
			if d > (pad + 4.) * (pad + 4.):
				continue
		if d < best:
			best = d
			found = i
	if found < 0:
		return false
	app.clear_claim()
	app.close_panel()
	picked = found
	_picked_pos = works[found].pos
	return true


func _selected(works: Array) -> Dictionary:
	# A network update can replace or reorder the array. Plots are unique,
	# and their positions stay fixed when the owner or supplying town changes.
	if picked < 0:
		return {}
	if picked >= works.size() or works[picked].pos != _picked_pos:
		picked = works.find_custom(func(b): return b.pos == _picked_pos)
	return works[picked] if picked >= 0 else {}


func draw_picked(app):
	var g = app.game
	var b := _selected(g.s.works)
	if not b or app.sea.overview:
		picked = -1
		return
	var owned: bool = b.f >= 0 and b.f < g.seats
	var town: bool = owned and b.home >= 0 and b.home < g.s.who.size() and g.s.who[b.home] == b.f
	var linked: bool = town and g._network(b.f).linked[b.home]
	var left := maxi(0, b.end - g.s.t)
	var status := L.t("hud.s_left") % left if left else L.t("works.ready" if linked else "works.idle")
	var flag: Color = app.C[b.f] if owned else app.DIM
	var owner: String = g.country(b.f) if owned else L.t("works.unclaimed")
	if town:
		owner += "   ·   " + L.t("works.serves") % g.title(b.home)
	elif owned:
		owner += "   ·   " + L.t("hud.cut_off_from_the_capital")
	# Keep both corner controls accessible, even if the window is unusually narrow.
	var w := minf(706., app.size.x - 32.)
	var y: float = app.size.y - (128 if app.size.x >= w + 540. else 210)
	var box := Rect2((app.size.x - w) * .5, y, w, 112)
	var x := box.position.x + 82.
	var right := box.end.x
	var room := w - (263. if town else 108.)
	app.panel(box, Color("10232af9"), app.LINE, 7)
	app.target(box, "block")
	app.sea.structures.icon(app, b.kind, Vector2(x - 41., y + 56.), 52.)
	app.text_at(x, y + 33, L.t(Works.NAMES[b.kind]), 23, app.BONE, app.bold, 0, w - 360.)
	var tone: Color = app.GOLD if left else app.MINT if linked else app.LOW
	app.text_at(right - 74, y + 32, status, 17, tone, app.bold, 2, 190)
	app.diamond(Vector2(x + 5, y + 56), 5, flag)
	app.text_at(x + 18, y + 63, owner, 18, app.BONE, app.body, 0, room - 18.)
	app.text_at(x, y + 91, L.t(INFO[b.kind]), 17, app.LOW, app.body, 0, room)
	if town:
		var action := Rect2(right - 165, y + 53, 150, 44)
		app.btn(action, "alert" + str(b.home), L.t("works.locate"), false, 17)
	app.btn(Rect2(right - 55, y + 10, 40, 36), "close", "×", false, 22)


func refresh(app, force := false):
	if not active:
		return
	var pos := point
	if not pos.is_finite():
		if app.hit(app.pointer) != "" or app.drag or app.pointer.x < 0:
			offer = {}
			return
		pos = app.sea.world(app.pointer)
	var s = app.game.s
	if (
		not force and offer and _last_tick == s.t and _last_order == s.jobs.size() + s.works.size()
		and _last_point == pos and _revision == s.land_rev
	):
		return
	_last_tick = s.t
	_revision = s.land_rev
	_last_order = s.jobs.size() + s.works.size()
	_last_point = pos
	offer = (
		app.game.plot(app.me, pos, source)
		if kind == 0
		else Works.quote(app.game, app.me, kind, pos)
	)


func handle(app, key: String, p: Vector2) -> bool:
	if key == "construct":
		begin(app)
		return true
	if not active:
		return false
	if key in ["esc", "plan_cancel"]:
		close()
		app.moving = -1
		return true
	if key.begins_with("plan_tool_"):
		kind = int(key.trim_prefix("plan_tool_"))
		refresh(app, true)
		return true
	if key == "":
		if app.sea.overview:
			app.zoom_to(app.sea.world(p))
			return true
		point = app.sea.world(p)
		refresh(app, true)
		return true
	if key == "plan_ok":
		if not point.is_finite():
			return true
		refresh(app, true)
		if not offer or offer.err:
			return true
		var ok: bool = (
			app.net.play_found(point, source) if kind == 0 else app.net.play_work(kind, point)
		)
		if ok:
			app.play_fx("wood")
			app.moving = -1
			close()
		else:
			app.toast(L.t("hud.order_no_longer_available"))
		return true
	if key not in ["block", "pause", "speed", "minus", "plus"]:
		close()
		app.moving = -1
	return false


func preview(sea):
	if picked >= 0 and not sea.overview and _selected(sea.model.s.works):
		var pos := _picked_pos - Vector2(0, 9)
		sea.draw_arc(pos, 21., .06, TAU - .06, 38, Color(sea.app.GOLD, .86), 1.2, true)
		return
	if not active or not offer or sea.overview:
		return
	var pos: Vector2 = offer.pos
	if not sea.visible_world.has_point(pos):
		return
	var g = sea.model
	var me: int = sea.app.me
	var good: bool = offer.err == ""
	var tone = sea.app.MINT if good else sea.app.RED
	if kind == 0:
		var from: int = offer.a if offer.a >= 0 else g.capital(me)
		var origin: Vector2 = g.positions[from]
		if source != g.capital(me) and offer.a >= 0:
			sea.draw_dashed_line(origin, pos, Color(tone, .8), 1.4, 6, true, true)
		var id = ("keep" if source == g.capital(me) else "town") + str(me)
		sea.sprite(id, pos, Color(1., 1., 1., .78) if good else Color(1., .46, .35, .58))
	else:
		sea.structures.preview(sea, kind, pos, me, good, offer.launch)
	sea.draw_arc(pos, 18., .08, TAU - .08, 36, Color(tone, .95), 1.3, true)


func draw(app):
	var mid: float = app.size.x * .5
	var top: float = app.size.y - (194 if source < 0 else 108)
	var w := minf(848.0, app.size.x - 38.)
	var rect := Rect2(mid - w*.5, top, w, app.size.y - top - 15)
	app.panel(rect, Color("10232af9"), app.LINE, 8)
	app.target(rect, "block")
	var x := rect.position.x + 15
	if source < 0:
		var step := (w - 30.) / 5.
		for k in 5:
			var b := Rect2(x + step*k, top + 13, step - 4, 68)
			var hover: bool = app.target(b, "plan_tool_" + str(k))
			var focus := k == kind
			app.panel(b, Color("354641") if focus else app.INK, app.GOLD if focus or hover else app.LINE, 5, false)
			var pos := Vector2(b.position.x + 27, b.position.y + 34)
			if k == 0:
				var tex = app.sea.sprites["town" + str(app.me)]
				var dims: Vector2 = tex.get_size()
				app.draw_texture_rect(tex, Rect2((pos - dims*.5).round(), dims), false)
			else:
				app.sea.structures.icon(app, k, pos, 40.)
			app.text_at(b.position.x + 52, top + 40,
				L.t("plot.city" if k == 0 else Works.NAMES[k]), 17,
				app.GOLD if focus else app.BONE, app.bold, 0, b.size.x - 57)
			app.icon("wood", b.position.x + 62, top + 61, 18)
			app.text_at(b.position.x + 76, top + 67, str(4 if k == 0 else Works.COST[k]), 15, app.LOW, app.bold)
			if k == 0:
				app.icon("food", b.position.x + 107, top + 61, 18)
				app.text_at(b.position.x + 120, top + 67, "4", 15, app.LOW, app.bold)
		top += 86
	var home: bool = source == app.game.capital(app.me)
	var chosen := point.is_finite()
	var label = L.t("plot.move_home" if home else "hud.relocate" if source >= 0 else "plot.place" if not kind else "plot.build")
	var tip = L.t("plot.home_hint" if home else "plot.move_hint" if source >= 0 else INFO[kind])
	var message = L.t("plot.choose") if not chosen else L.t("plot.adjust")
	var error: bool = chosen and not offer.is_empty() and offer.err != ""
	if error:
		message = offer.err
	elif chosen and kind != 0 and offer:
		message = L.t("works.serves") % app.game.title(offer.a)
	elif chosen and kind == 0 and source < 0 and offer:
		message = L.t("plot.ferry" if offer.sea else "plot.road") % [
			app.game.title(offer.a), L.t("hud.fields" if offer.crop else "hud.forest")]
	app.text_at(x + 6, top + 32, message, 19, app.RED if error else app.BONE, app.bold, 0, w-305.)
	var tx := x + 7
	if chosen and not error and offer and not home:
		for item in ["g", "w"]:
			if offer[item]:
				app.icon("food" if item == "g" else "wood", tx + 9, top + 60, 22)
				app.text_at(tx + 25, top + 67, str(offer[item]), 18, app.GOLD, app.bold)
				tx += 51
		app.text_at(tx, top + 67, str(offer.time) + L.t("hud.s"), 17, app.LOW)
		tx += 59
	app.text_at(tx, top + 67, tip, 16, app.LOW, app.body, 0, rect.end.x - 260. - tx)
	app.btn(Rect2(rect.end.x - 247, top + 21, 175, 51), "plan_ok", label, chosen and not error, 18, not chosen or error)
	app.btn(Rect2(rect.end.x - 62, top + 21, 47, 51), "plan_cancel", "×", false, 23)
