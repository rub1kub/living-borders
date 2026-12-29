extends RefCounted
## Keep all five plans at hand. Only the explicit confirmation spends resources.
const L = preload("res://i18n/catalog.gd")
const Works = preload("res://works.gd")
const INFO = ["plot.tip", "works.mill", "works.store", "works.defence", "works.port"]
# Sprites rise from their ground anchor. Include the mill sails and the yard crane.
const SIZE := [Vector2.ZERO, Vector2(27, 30), Vector2(24, 20), Vector2(33, 22), Vector2(31, 24)]
const SHELF_LABELS := [
	"plot.city", "rules.mill", "rules.storehouse", "works.fort_short", "works.shipyard"
]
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
var _suspended := false
var _shown_point := Vector2.INF


func close():
	picked = -1
	_picked_pos = Vector2.INF
	_suspended = false
	_shown_point = Vector2.INF
	active = false
	point = Vector2.INF
	source = -1
	offer.clear()
	_last_point = Vector2.INF


func begin(app, pos := Vector2.INF, from := -1):
	close()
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
	if app.sea.overview and (from >= 0 or pos.is_finite()):
		app.zoom_to(app.game.positions[from] if from >= 0 else pos)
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
		if b.kind == Works.FORT and b.get("upgrade_end", 0):
			size.y = 34.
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


func _supplied(g, b: Dictionary) -> bool:
	return (
		b.f >= 0 and b.f < g.seats and b.home >= 0 and b.home < g.s.who.size()
		and g.s.who[b.home] == b.f and g._network(b.f).linked[b.home]
		and g.s.land[g.frontier.grid.index_of(b.pos)] == b.f + 1
	)


func fort_sites(g, pos: Vector2, owner: int, ready: bool, level := 1) -> PackedInt32Array:
	var towns := PackedInt32Array()
	if owner < 0 or not pos.is_finite():
		return towns
	# Supply belongs to the fort. A cut-off town can still benefit from it.
	for i in g.s.who.size():
		if i == g.BEACON or g.s.who[i] != owner or not Works.covers(g, pos, i, level):
			continue
		if not ready or Works.defended(g, i):
			towns.append(i)
	return towns


func draw_picked(app):
	var g = app.game
	var b := _selected(g.s.works)
	if not b or app.sea.overview:
		picked = -1
		return
	var owned: bool = b.f >= 0 and b.f < g.seats
	var town: bool = owned and b.home >= 0 and b.home < g.s.who.size() and g.s.who[b.home] == b.f
	var linked := _supplied(g, b)
	var left := maxi(0, b.end - g.s.t)
	var fort: bool = b.kind == Works.FORT
	var level := Works.level(g, b) if fort else 1
	var upgrade_left := maxi(0, b.get("upgrade_end", 0) - g.s.t)
	var upgrade: bool = fort and linked and not left and b.f == app.me and level == 1
	var status := L.t("hud.s_left") % left if left else L.t("works.ready" if linked else "works.idle")
	if fort and linked and not left:
		var count := fort_sites(g, b.pos, b.f, true, level).size()
		status = L.t("works.protected") % count if count else L.t("works.no_towns")
	var flag: Color = app.C[b.f] if owned else app.DIM
	var owner: String = g.country(b.f) if owned else L.t("works.unclaimed")
	if town:
		owner += "   ·   " + L.t("works.serves") % g.title(b.home)
	elif owned:
		owner += "   ·   " + L.t("hud.cut_off_from_the_capital")
	# Keep both corner controls accessible, even if the window is unusually narrow.
	var w := minf(706., app.size.x - 32.)
	var h := 166. if upgrade else 112.
	var y: float = shelf_top(app) - h - 8.
	var box := Rect2((app.size.x - w) * .5, y, w, h)
	var x := box.position.x + 82.
	var right := box.end.x
	var room := w - (263. if town else 108.)
	app.panel(box, Color("10232af9"), app.LINE, 7)
	app.target(box, "block")
	app.sea.structures.icon(app, b.kind, Vector2(x - 41., y + 56.), 52., level)
	var label := L.t(Works.NAMES[b.kind])
	if fort:
		label += "  II" if level == 2 else "  I"
	app.text_at(x, y + 33, label, 23, app.BONE, app.bold, 0, w - 360.)
	var tone: Color = app.GOLD if left else app.MINT if linked else app.LOW
	app.text_at(right - 74, y + 32, status, 17, tone, app.bold, 2, 255)
	app.diamond(Vector2(x + 5, y + 56), 5, flag)
	app.text_at(x + 18, y + 63, owner, 18, app.BONE, app.body, 0, room - 18.)
	var effect := L.t("works.defence_ii" if level == 2 else INFO[b.kind])
	app.text_at(x, y + 91, effect, 17, app.LOW, app.body, 0, room)
	if town:
		var action := Rect2(right - 165, y + 53, 150, 44)
		app.btn(action, "alert" + str(b.home), L.t("works.locate"), false, 17)
	app.btn(Rect2(right - 55, y + 10, 40, 36), "close", "×", false, 22)
	if upgrade:
		_upgrade_row(app, box, upgrade_left)


func _upgrade_row(app, box: Rect2, left: int):
	var x := box.position.x + 19.
	var y := box.end.y - 33.
	var right := box.end.x
	app.draw_line(Vector2(x, y - 28.), Vector2(right - 18., y - 28.), Color("41504c"))
	var tip := L.t("works.upgrade_tip")
	if left > 0:
		app.text_at(x, y + 6., tip, 17, app.LOW, app.body, 0, box.size.x - 252.)
		app.text_at(right - 19., y + 6., L.t("works.upgrading") % left, 17, app.GOLD, app.bold, 2, 200)
		return
	var q := Works.upgrade_quote(app.game, app.me, picked)
	app.text_at(x, y + 6., tip, 17, app.BONE, app.body, 0, box.size.x - 314.)
	_price(app, right - 281., y, "wood", q.w, app.game.s.f[app.me].w)
	app.text_at(right - 234., y + 6., str(q.time) + L.t("hud.s"), 17, app.LOW)
	var action := Rect2(right - 165., y - 22., 150., 44.)
	app.btn(action, "plan_upgrade", L.t("works.upgrade"), not q.err, 17, q.err != "")


func refresh(app, force := false):
	# A card choice or its timeout can close a panel without a close button.
	if _suspended:
		if app.popup != "":
			return
		_suspended = false
		active = true
		app.moving = source
		force = true
	if not active:
		return
	var pos := point
	if not pos.is_finite():
		if app.sea.overview or app.hit(app.pointer) != "" or app.drag or app.pointer.x < 0:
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
	if key == "plan_upgrade":
		var b := _selected(app.game.s.works)
		if b and not Works.upgrade_quote(app.game, app.me, picked).err:
			if not app.net.play_upgrade(picked):
				app.toast(L.t("hud.order_no_longer_available"))
		return true
	if key == "construct" or key.begins_with("plan_tool_"):
		var tool := 0 if key == "construct" else int(key.trim_prefix("plan_tool_"))
		if tool >= 0 and tool <= Works.SHIPYARD and source < 0:
			if not active or tool != kind:
				begin(app)
			kind = tool
			refresh(app, true)
		return true
	if _suspended:
		# Tab changes, paging, selecting cards and closing a panel belong to
		# that panel. Navigating to a town instead ends the construction plan.
		if key in ["home", "focus", "plan_cancel"] or key.begins_with("talk"):
			close()
		return key in ["plan_ok", "plan_cancel", "plan_locate"]
	if not active:
		return false
	if key in ["esc", "plan_cancel"]:
		close()
		app.moving = -1
	elif key == "plan_locate":
		if point.is_finite():
			app.zoom_to(point)
			refresh(app, true)
	elif key == "":
		var destination: Vector2 = app.sea.world(p)
		# The first tap in the overview moves the camera, not a pinned site.
		if not app.sea.overview or not point.is_finite():
			point = destination
			_shown_point = Vector2.INF
		if app.sea.overview:
			app.zoom_to(destination)
		refresh(app, true)
	elif key == "plan_ok":
		_confirm(app)
	else:
		if key in ["army", "cards", "book", "news"] and point.is_finite():
			active = false
			_suspended = true
			_shown_point = Vector2.INF
			offer = {}
			app.moving = -1
		elif key not in ["block", "pause", "speed", "minus", "plus", "normal"]:
			close()
			app.moving = -1
		return false
	return true


func _visible(app) -> bool:
	if app.sea.overview or app.hidden_hud or app.popup != "" or app.page != "":
		return false
	# sea.visible_world includes a drawing margin outside the screen.
	var screen: Vector2 = app.sea.screen(point)
	return Rect2(Vector2.ZERO, app.size).has_point(screen) and app.hit(screen) == ""


func _confirm(app):
	if not point.is_finite() or _shown_point != point or not _visible(app):
		return
	refresh(app, true)
	if not offer or offer.err:
		return
	var ok: bool = (
		app.net.play_found(point, source) if kind == 0 else app.net.play_work(kind, point)
	)
	if ok:
		app.play_fx("wood")
		close()
		app.moving = -1
	else:
		app.toast(L.t("hud.order_no_longer_available"))


func preview(sea):
	if sea.overview:
		return
	var g = sea.model
	if picked >= 0:
		var b := _selected(g.s.works)
		if not b:
			return
		if b.kind == Works.FORT:
			var linked := _supplied(g, b)
			var ready: bool = linked and b.end <= g.s.t
			var level := Works.level(g, b)
			var towns := fort_sites(g, b.pos, b.f if linked else -1, ready, level)
			var extension := Works.fort_radius(g, 2) if b.get("upgrade_end", 0) > g.s.t else 0.
			sea.structures.fort_area(
				sea, b.pos, Works.fort_radius(g, level), towns, linked, ready, extension
			)
		var focus := _picked_pos - Vector2(0, 9)
		sea.draw_arc(focus, 21., .06, TAU - .06, 38, Color(sea.app.GOLD, .86), 1.2, true)
		return
	if not active or not offer:
		return
	var pos: Vector2 = offer.pos
	var me: int = sea.app.me
	var good: bool = offer.err == ""
	if kind == Works.FORT:
		var towns := fort_sites(g, pos, me if good else -1, false)
		sea.structures.fort_area(sea, pos, Works.fort_radius(g), towns, good, false)
	if not sea.visible_world.has_point(pos):
		return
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


func shelf_top(app) -> float:
	return _shelf_rect(app).position.y


func _shelf_rect(app) -> Rect2:
	# Reserve the bottom corners for cards and the map navigation controls.
	var scale := maxf(.4, app.get_viewport_transform().get_scale().x)
	var w := minf(clampf(360. / scale, 680., 848.), app.size.x - 552.)
	var height := clampf(35. / scale, 64., 72.)
	var bottom := height + 22.
	if w < 520.:
		w = minf(680., app.size.x - 32.)
		bottom += 74.
	return Rect2((app.size.x - w) * .5, app.size.y - bottom, w, height)


func _price(app, x: float, y: float, icon: String, price: int, stock: int):
	app.icon(icon, x + 9., y, 19.)
	var color: Color = app.LOW if stock >= price else app.RED
	app.text_at(x + 22., y + 6., str(price), 16, color, app.bold)


func shelf(app):
	var box := _shelf_rect(app)
	var stock = app.game.s.f[app.me]
	var step := (box.size.x - 8.) / 5.
	var y := box.get_center().y
	app.panel(box, Color("10232af9"), app.LINE, 7)
	app.target(box, "block")
	for k in SHELF_LABELS.size():
		var tile := Rect2(box.position + Vector2(4. + step * k, 3.), Vector2(step, box.size.y - 6.))
		var hover: bool = app.target(tile, "construct" if k == 0 else "plan_tool_" + str(k))
		var focus := active and k == kind
		if focus or hover:
			var tint: Color = app.GOLD if focus else app.LINE
			app.panel(tile.grow(-1.), Color("30433e"), tint, 4., false)
		elif k and not (active and kind == k - 1):
			var edge := Vector2(tile.position.x, y - 21.)
			app.draw_line(edge, edge + Vector2(0, 42), Color("41504c"))
		var span := minf(40., step * .31)
		var center := Vector2(tile.position.x + 7. + span * .5, y)
		if k == 0:
			var tex = app.sea.sprites["town" + str(app.me)]
			var dims: Vector2 = tex.get_size()
			dims = (dims * span / maxf(dims.x, dims.y)).round()
			app.draw_texture_rect(tex, Rect2((center - dims * .5).round(), dims), false)
		else:
			app.sea.structures.icon(app, k, center, span)
		var x := tile.position.x + span + 12.
		var ink: Color = app.GOLD if focus or hover else app.BONE
		app.text_at(x, y - 6., L.t(SHELF_LABELS[k]), 17, ink, app.bold, 0, tile.end.x - x - 5.)
		var wood: int = 4 if k == 0 else Works.COST[k]
		_price(app, x, y + 12., "wood", wood, stock.w)
		if k == 0:
			_price(app, x + span, y + 12., "food", 4, stock.g)


func draw(app):
	var box := _shelf_rect(app)
	if source < 0:
		shelf(app)
		box.position.y -= 76.
	box.size.y = 70.
	app.panel(box, Color("10232af9"), app.LINE, 7)
	app.target(box, "block")
	var home: bool = source == app.game.capital(app.me)
	var chosen := point.is_finite()
	var locate := chosen and not _visible(app)
	var error: bool = chosen and (not offer or offer.err != "")
	var x := box.position.x + 15.
	var y := box.position.y
	var right := box.end.x - (231. if chosen else 78.)
	var message := L.t("plot.choose" if not chosen else "plot.adjust")
	var tip := L.t("plot.home_hint" if home else "plot.move_hint" if source >= 0 else INFO[kind])
	if locate:
		message = L.t("hud.zoom_here" if app.sea.overview else "plot.adjust")
	elif error:
		message = offer.get("err", L.t("hud.order_no_longer_available"))
	elif kind == Works.FORT and offer and not offer.err:
		var count := fort_sites(app.game, offer.pos, app.me, false).size()
		message = L.t("works.in_range") % count if count else L.t("works.no_towns")
	elif chosen and kind:
		message = L.t("works.serves") % app.game.title(offer.a)
	elif chosen and source < 0:
		message = L.t("plot.ferry" if offer.sea else "plot.road") % [
			app.game.title(offer.a), L.t("hud.fields" if offer.crop else "hud.forest")
		]
	var summary_end := right
	if chosen and not error and not home and not locate:
		summary_end -= 59.
		app.text_at(summary_end + 6., y + 27., str(offer.time) + L.t("hud.s"), 17, app.LOW)
		for item in ["w", "g"]:
			if offer[item]:
				summary_end -= 45.
				var asset := "food" if item == "g" else "wood"
				_price(app, summary_end, y + 21., asset, offer[item], app.game.s.f[app.me][item])
	var ink: Color = app.RED if error and not locate else app.BONE
	app.text_at(x, y + 27., message, 18, ink, app.bold, 0, summary_end - x - 4.)
	app.text_at(x, y + 53., tip, 16, app.LOW, app.body, 0, right - x)
	_shown_point = Vector2.INF
	if chosen:
		var ok := Rect2(box.end.x - 218., y + 11., 150., 48.)
		if locate:
			app.btn(ok, "plan_locate", L.t("army.locate"), true, 17)
		else:
			var label := "plot.move_home" if home else "hud.relocate"
			if source < 0:
				label = "plot.build" if kind else "plot.place"
			app.btn(ok, "plan_ok", L.t(label), not error, 18, error)
			if not error:
				_shown_point = point
	app.btn(Rect2(box.end.x - 58., y + 11., 46., 48.), "plan_cancel", "×", false, 23)
