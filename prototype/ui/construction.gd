extends RefCounted
## Five plans per page, the town always first. Only the explicit confirmation spends resources.
const L = preload("res://i18n/catalog.gd")
const Works = preload("res://works.gd")
const Ships = preload("res://fleet_view.gd")
const INFO := [
	"plot.tip", "works.mill", "works.tip_store", "works.defence", "works.tip_shipyard",
	"works.tip_mine", "works.tip_market", "works.tip_barracks", "works.tip_battery",
	"works.tip_academy", "works.tip_harbor", "works.tip_granary"
]
# Sprites rise from their ground anchor. Include the mill sails and the yard crane.
const SIZE := [
	Vector2.ZERO, Vector2(27, 30), Vector2(24, 20), Vector2(33, 22), Vector2(31, 24),
	Vector2(30, 24), Vector2(31, 19), Vector2(28, 22), Vector2(30, 21), Vector2(27, 30),
	Vector2(30, 26), Vector2(26, 25)
]
const PAGES := [
	[0, Works.MILL, Works.STORE, Works.FORT, Works.SHIPYARD],
	[0, Works.MINE, Works.MARKET, Works.GRANARY, Works.HARBOR],
	[0, Works.BARRACKS, Works.BATTERY, Works.ACADEMY, Works.FORT]
]
const STANCES := ["fleet.convoy", "fleet.patrol", "fleet.raid"]
const MISSIONS := ["fleet.tip_convoy", "fleet.tip_patrol", "fleet.tip_raid"]
var _page := 0
var _world := 0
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
	app.moving = from
	app.popup = ""
	active = true
	kind = 0
	point = pos
	source = from
	if app.sea.overview and (from >= 0 or pos.is_finite()):
		app.zoom_to(app.game.positions[from] if from >= 0 else pos)
	refresh(app)


# Hit-test the same interpolated hull that the player sees. A port's ship
# is an alternate way to inspect its orders, never a second order target.
func ship_at(app, p: Vector2) -> Dictionary:
	var sea = app.sea
	var s = app.game.s
	var q: Vector2 = sea.world(p)
	var pad := maxf(2., 4. / sea.factor)
	var best := INF
	var found := {}
	for ship in s.get("fleet", []):
		if ship.hp <= 0 or not sea.visible_world.has_point(ship.p):
			continue
		var pose := Ships.sample(ship, sea.clock - s.t)
		var pos := Vector2(pose.x, pose.y)
		var d := q.distance_squared_to(pos)
		if d >= best:
			continue
		if sea.overview:
			if (ship.f != app.me and not ship.has("shot")) or d > (pad * 1.5) ** 2:
				continue
		else:
			var end := absf(pose.w) > 1.5 * absf(pose.z)
			var size := Vector2(13, 22) if end else Vector2(23, 19) if ship.trade else Vector2(31, 22)
			var box := Rect2(pos - size * Vector2(.5, .6 if end else .9), size).grow(pad)
			if not box.has_point(q):
				continue
		best = d
		found = ship
	return found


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
			size.y = 37. if b.get("keep_end", 0) else 34.
		var rect := Rect2(b.pos.round() - size * Vector2(.5, 1.), size).grow(pad)
		var d := q.distance_squared_to(rect.get_center())
		if not rect.has_point(q):
			if b.kind not in [Works.SHIPYARD, Works.HARBOR]:
				continue
			var dock := Geometry2D.get_closest_point_to_segment(q, b.pos, b.launch)
			d = q.distance_squared_to(dock)
			if d > (pad + 4.) * (pad + 4.):
				continue
		if d < best:
			best = d
			found = i
	if found < 0:
		var ship := ship_at(app, p)
		if not ship or ship.base >= works.size():
			return false
		found = ship.base
	# A tall keep or a passing ship may cover the gate at some zooms.
	# Keep the middle of the city clickable without sacrificing the larger
	# building hit box out on the road.
	var town: int = app.site_at(p)
	if town >= 0 and (app.game.s.who[town] >= 0 or town == app.game.BEACON):
		var delta: Vector2 = q - app.game.positions[town]
		if absf(delta.x) <= 11. and delta.y >= -17. and delta.y <= 5.:
			return false
	select_work(app, found)
	return true


func select_work(app, index: int):
	app.clear_claim()
	app.close_panel()
	picked = index
	_picked_pos = app.game.s.works[index].pos


func _selected(works: Array) -> Dictionary:
	# A network update can replace or reorder the array. Plots are unique,
	# and their positions stay fixed when the owner or supplying town changes.
	if picked < 0:
		return {}
	if picked >= works.size() or works[picked].pos != _picked_pos:
		picked = works.find_custom(func(b): return b.pos == _picked_pos)
	return works[picked] if picked >= 0 else {}


func _supplied(g, b: Dictionary) -> bool:
	return b.f >= 0 and b.f < g.seats and Works.supplied(g, b, b.f)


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
	var upgrade_left := maxi(0, b.get("keep_end", b.get("upgrade_end", 0)) - g.s.t)
	var ready: bool = linked and not left and b.f == app.me
	var upgrade: bool = fort and ready and level < 3
	var navy: bool = ready and b.kind in [Works.SHIPYARD, Works.HARBOR]
	var production: bool = ready and b.kind in app.game.Muster.PLANTS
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
	var w := minf(650., app.size.x - 32.)
	var h := 193. if navy else 166. if upgrade else 112.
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
		label += ["", "  I", "  II", "  III"][level]
	app.text_at(x, y + 33, label, 23, app.BONE, app.bold, 0, w - 360.)
	var tone: Color = app.GOLD if left else app.MINT if linked else app.LOW
	app.text_at(right - 74, y + 32, status, 17, tone, app.bold, 2, 255)
	var city_link: bool = production and town
	var hot: bool = city_link and app.target(Rect2(x, y + 38, room, 37), "alert" + str(b.home))
	app.draw_rect(Rect2(x, y + 48, 5, 15), flag)
	app.text_at(x + 15, y + 63, owner, 18, app.BONE if hot or not city_link else app.GOLD, app.body, 0, room - 15.)
	var effect := _effect(g, b.kind, b.home, level)
	app.text_at(x, y + 91, effect, 17, app.LOW, app.body, 0, room)
	if town:
		var action := Rect2(right - 165, y + 53, 150, 44)
		if production:
			app.btn(action, "army_plant_" + str(g.Muster.PLANTS.find(b.kind)), L.t("muster.choose"), true, 17)
		else:
			app.btn(action, "alert" + str(b.home), L.t("works.locate"), false, 17)
	app.btn(Rect2(right - 55, y + 10, 40, 36), "close", "×", false, 22)
	if upgrade:
		_upgrade_row(app, box, upgrade_left, level)
	elif navy:
		_fleet_row(app, box)


func _effect(g, building: int, town: int, level := 1) -> String:
	if level > 1:
		return L.t("works.defence_iii" if level == 3 else "works.defence_ii")
	if building == Works.MINE and town >= 0 and g.has_method("biome") and g.biome(town) == 2:
		return L.t("works.tip_highland")
	return L.t(INFO[building])


func _fleet_row(app, box: Rect2):
	var s = app.game.s
	var mode: int = s.f[app.me].get("naval", 0)
	var x := box.position.x + 15.
	var y := box.end.y - 59.
	var width := (box.size.x - 42.) / 3.
	app.draw_line(Vector2(x, y - 25.), Vector2(box.end.x - 15., y - 25.), Color("41504c"))
	app.text_at(x + 2., y - 3., L.t(MISSIONS[mode]), 16, app.LOW, app.body, 0, width * 1.7)
	for ship in s.get("fleet", []):
		if ship.base != picked:
			continue
		var status: String
		if ship.hp <= 0:
			status = L.t("fleet.rebuild") % maxi(0, ship.until - s.t)
		elif ship.trade:
			if ship.cargo:
				status = L.t("fleet.gold") % ship.cargo
			elif ship.pay and ship.paid_on + 7 > s.t:
				status = L.t("fleet.unloaded") % ship.pay
			else:
				status = L.t("fleet.outbound")
		else:
			status = L.t("fleet.ship_ready") % [ship.hp, ship.hull]
			for second in s.fleet:
				if second.base == picked and second.get("extra", false) and second.hp > 0:
					status = L.t("muster.both") % [ship.hp, ship.hull, second.hp, second.hull]
					break
		app.text_at(box.end.x - 17., y - 3., status, 16, app.GOLD, app.bold, 2, width * 1.25)
		break
	for i in STANCES.size():
		var b := Rect2(x + (width + 6.) * i, y + 4., width, 44.)
		app.btn(b, "navy_" + str(i), L.t(STANCES[i]), mode == i, 17)


func _upgrade_row(app, box: Rect2, left: int, level: int):
	var x := box.position.x + 19.
	var y := box.end.y - 33.
	var right := box.end.x
	app.draw_line(Vector2(x, y - 28.), Vector2(right - 18., y - 28.), Color("41504c"))
	var tip := L.t("works.keep_tip" if level == 2 else "works.upgrade_tip")
	if left > 0:
		app.text_at(x, y + 6., tip, 17, app.LOW, app.body, 0, box.size.x - 252.)
		var status := L.t("works.keep_wait" if level == 2 else "works.upgrading")
		app.text_at(right - 19., y + 6., status % left, 17, app.GOLD, app.bold, 2, 200)
		return
	var q := Works.upgrade_quote(app.game, app.me, picked)
	var wallet = app.game.s.f[app.me]
	var cost_x := right - (321. if q.gold else 278.)
	app.text_at(x, y + 6., tip, 17, app.BONE, app.body, 0, cost_x - x - 6.)
	_price(app, cost_x, y, "wood", q.w, wallet.w)
	if q.gold:
		_price(app, cost_x + 51., y, "gold", q.gold, wallet.get("gold", 0))
	app.text_at(right - 221., y + 6., str(q.time) + L.t("hud.s"), 17, app.LOW)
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
	if key == "plan_page":
		close()
		app.moving = -1
		_page = (_page + 1) % PAGES.size()
		return true
	if key == "plan_upgrade":
		var b := _selected(app.game.s.works)
		if b and not Works.upgrade_quote(app.game, app.me, picked).err:
			if not app.net.play_upgrade(picked):
				app.toast(L.t("hud.order_no_longer_available"))
		return true
	if key == "construct" or key.begins_with("plan_tool_"):
		var tool := 0 if key == "construct" else int(key.trim_prefix("plan_tool_"))
		if tool >= 0 and tool < Works.NAMES.size() and source < 0:
			if tool not in PAGES[_page]:
				_page = PAGES.find_custom(func(row): return tool in row)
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
		if key in ["army", "cards", "book", "news", "stock", "progress", "diplomacy"] and point.is_finite():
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
			var upgrading: bool = b.get("keep_end", b.get("upgrade_end", 0)) > g.s.t
			var extension := Works.fort_radius(g, level + 1) if upgrading else 0.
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
	var w := minf(maxf(650., 420. / scale), app.size.x - 641.)
	var height := clampf(31. / scale, 54., 68.) if app.options.compact and not active else clampf(35. / scale, 64., 72.)
	var bottom := height + 22.
	if w < 585.:
		w = minf(650., app.size.x - 32.)
		bottom += 74.
	return Rect2((app.size.x - w) * .5, app.size.y - bottom, w, height)


func _price(app, x: float, y: float, icon: String, price: int, stock: int):
	app.icon(icon, x + 9., y, 19.)
	var color: Color = app.LOW if stock >= price else app.RED
	app.text_at(x + 22., y + 6., str(price), 16, color, app.bold)


func shortcut(slot: int) -> int:
	return PAGES[_page][slot] if slot >= 0 and slot < PAGES[_page].size() else -1


func shelf(app):
	if _world != app.game.get_instance_id():
		_world = app.game.get_instance_id()
		_page = 0
	var box := _shelf_rect(app)
	var stock = app.game.s.f[app.me]
	var step := (box.size.x - 78.) / 5.
	var y := box.get_center().y
	app.panel(box, Color("10232af9"), app.LINE, 7)
	app.target(box, "block")
	for slot in PAGES[_page].size():
		var k := shortcut(slot)
		var tile := Rect2(box.position + Vector2(4. + step * slot, 3.), Vector2(step, box.size.y - 6.))
		var hover: bool = app.target(tile, "construct" if k == 0 else "plan_tool_" + str(k))
		var focus := active and k == kind
		if focus or hover:
			var tint: Color = app.GOLD if focus else app.LINE
			app.panel(tile.grow(-1.), Color("30433e"), tint, 4., false)
		elif slot and not (active and kind == shortcut(slot - 1)):
			var edge := Vector2(tile.position.x, y - 21.)
			app.draw_line(edge, edge + Vector2(0, 42), Color("41504c"))
		var span := minf(33. if active else 43., step * .29)
		var dual: bool = k == 0 or Works.GOLD[k] > 0
		var mid := tile.get_center().x
		var simple: bool = app.options.compact and not active
		var center := Vector2(mid - (35. if dual else 22.), y + 10.)
		if simple:
			center = Vector2(tile.position.x + span * .5 + 3., y)
		if k == 0:
			var tex = app.sea.sprites["town" + str(app.sea.color_order[app.me])]
			var dims: Vector2 = tex.get_size()
			dims = (dims * span / maxf(dims.x, dims.y)).round()
			app.draw_texture_rect(tex, Rect2((center - dims * .5).round(), dims), false)
		else:
			app.sea.structures.icon(app, k, center, span)
		var ink: Color = app.GOLD if focus or hover else app.BONE
		var title: String = {0: "plot.city", Works.FORT: "works.fort_short"}.get(k, Works.NAMES[k])
		if simple:
			app.text_at(tile.position.x + span + 6., y + 6, L.t(title), 17, ink, app.bold, 0, step - span - 10.)
			if hover and app.selected < 0:
				var tooltip := Rect2(mid - 57., box.position.y - 47., 114., 39.)
				app.panel(tooltip)
				var price: int = 4 if k == 0 else Works.COST[k]
				_price(app, mid - (44. if dual else 17.), tooltip.get_center().y, "wood", price, stock.w)
				if dual:
					_price(app, mid + 4, tooltip.get_center().y, "food" if k == 0 else "gold",
						4 if k == 0 else Works.GOLD[k], stock.g if k == 0 else stock.gold)
			continue
		app.center(mid, y - 7., L.t(title), 17, ink, app.bold, step - 8.)
		var x := mid - 20. if dual else mid - 1.
		var wood: int = 4 if k == 0 else Works.COST[k]
		_price(app, x, y + 11., "wood", wood, stock.w)
		if k == 0:
			_price(app, x + 36., y + 11., "food", 4, stock.g)
		elif dual:
			_price(app, x + (43. if wood >= 10 else 36.), y + 11., "gold", Works.GOLD[k], stock.get("gold", 0))
	var page := Rect2(box.end.x - 70., box.position.y + 4., 65., box.size.y - 8.)
	var over: bool = app.target(page, "plan_page")
	app.panel(page, Color("344441" if over else "1f3438"), app.GOLD if over else app.LINE, 4, false)
	var cx := page.get_center().x
	app.center(cx, y - 2., L.t("works.more"), 17, app.BONE, app.bold, 55.)
	for i in PAGES.size():
		var start := Vector2(cx + 13. * (i - 1) - 4., y + 10.)
		app.draw_rect(Rect2(start, Vector2(9., 3.)), app.GOLD if i == _page else Color("556965"))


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
	var tip := (
		L.t("plot.home_hint" if home else "plot.move_hint") if source >= 0
		else _effect(app.game, kind, offer.get("a", -1))
	)
	if app.sea.overview:
		message = L.t("plot.overview")
	elif locate:
		message = L.t("plot.adjust")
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
		for item in ["w", "g", "gold"]:
			if offer.get(item, 0):
				summary_end -= 50. if offer[item] >= 10 else 43.
				var asset := "food" if item == "g" else "gold" if item == "gold" else "wood"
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
