extends RefCounted
## The quick row never changes order. Opening the complete catalogue is free
## and the planner keeps its current site until another tool is selected.
const L = preload("res://i18n/catalog.gd")
const Works = preload("res://works.gd")
const Ages = preload("res://chronicle.gd")
const QUICK := [0, Works.MILL, Works.STORE, Works.FORT, Works.SHIPYARD]
const MORE := [
	[Works.BARRACKS, Works.BATTERY, Works.ACADEMY],
	[Works.GRANARY, Works.MINE, Works.MARKET, Works.HARBOR]
]
const INFO := [
	"plot.tip", "works.mill", "works.tip_store", "works.defence", "works.tip_shipyard",
	"works.tip_mine", "works.tip_market", "works.tip_barracks", "works.tip_battery",
	"works.tip_academy", "works.tip_harbor", "works.tip_granary"
]


static func key(k: int) -> String:
	return "construct" if k == 0 else "plan_tool_" + str(k)


static func title(k: int, g = null, f := -1) -> String:
	if k and g != null and f >= 0 and f < g.seats:
		var id := Ages.SITES.find(k)
		if id >= 0 and Ages.rank(g.s.f[f], id):
			return L.t("dev.name" + str(id))
	return L.t("plot.city" if not k else "works.fort_short" if k == Works.FORT else Works.NAMES[k])


static func where(k: int) -> String:
	match k:
		0: return L.t("plan.site_town")
		Works.FORT: return L.t("plan.site_fort")
		Works.MINE: return L.t("plan.site_mine")
		Works.SHIPYARD: return L.t("plan.site_shipyard")
		Works.HARBOR: return L.t("plan.site_port")
	return L.t("plan.site_default")


static func effect(g, k: int, town := -1, level := 1, f := -1) -> String:
	if k and f >= 0 and f < g.seats:
		var p: Dictionary = g.s.f[f]
		var interval := g.INCOME as int
		match k:
			Works.MILL: return L.t("dev.mill") % [3 + p.cards[3] + g.perk(f, "milling"), interval]
			Works.STORE: return L.t("dev.store") % [3 + p.cards[4] + g.perk(f, "lumber"), interval]
			Works.FORT: return L.t("dev.fort") % (1 + level + g.perk(f, "fort"))
			Works.BARRACKS: return L.t("dev.barracks") % (2 + g.perk(f, "bunks"))
			Works.HARBOR: return L.t("dev.harbor") % g.perk(f, "trade") if g.perk(f, "trade") else L.t(INFO[k])
			Works.SHIPYARD: return L.t("dev.shipyard") % g.perk(f, "navy") if g.perk(f, "navy") else L.t(INFO[k])
			Works.ACADEMY: return L.t("dev.school") % [1 + g.perk(f, "scholar"), interval]
			Works.MARKET: return L.t("dev.exchange") % [2 + g.perk(f, "exchange"), interval]
			Works.BATTERY: return L.t("dev.redoubt") % (2 + g.perk(f, "redoubt"))
			Works.MINE:
				var gross: int = 3 + g.perk(f, "mine")
				if town >= 0:
					return L.t("dev.mine") % [gross + (2 if g.biome(town) == 2 else 0), interval]
				return L.t("dev.mines") % [gross, interval, gross + 2]
			Works.GRANARY: return L.t("dev.granary") % [4 + g.perk(f, "grain"), interval]
	if level > 1:
		return L.t("works.defence_iii" if level == 3 else "works.defence_ii")
	if k == Works.MINE and town >= 0 and g.has_method("biome") and g.biome(town) == 2:
		return L.t("works.tip_highland")
	return L.t(INFO[k])


static func _scale(app) -> float:
	return maxf(.38, app.get_viewport_transform().get_scale().x)


func rect(app) -> Rect2:
	# Keep the hand and camera controls independent even on short screens.
	var px := _scale(app)
	var w := minf(maxf(705., 465. / px), app.size.x - 641.)
	var h := clampf(34. / px, 54., 80.) if app.options.compact else clampf(40. / px, 68., 94.)
	var bottom := h + 22.
	if w < 599.:
		w = minf(705., app.size.x - 32.)
		bottom += 74.
	return Rect2((app.size.x - w) * .5, app.size.y - bottom, w, h)


func _sprite(app, k: int, center: Vector2, span: float):
	if k:
		app.sea.structures.icon(app, k, center, span)
	else:
		var tex = app.sea.sprites["town" + str(app.sea.color_order[app.me])]
		var dims: Vector2 = tex.get_size()
		dims = (dims * span / maxf(dims.x, dims.y)).round()
		app.draw_texture_rect(tex, Rect2((center - dims * .5).round(), dims), false)


static func price(app, x: float, y: float, icon: String, cost: int, stock: int, ratio := 1.):
	app.icon(icon, x + 9. * ratio, y, 19. * ratio)
	app.text_at(x + 22. * ratio, y + 6. * ratio, str(cost), 16. * ratio, app.BONE if stock >= cost else app.RED, app.bold)


static func _cost(app, k: int, x: float, y: float, ratio: float):
	var stock = app.game.s.f[app.me]
	var wood: int = 4 if not k else Works.COST[k]
	price(app, x, y, "wood", wood, stock.w, ratio)
	if not k:
		price(app, x + 42 * ratio, y, "food", 4, stock.g, ratio)
	elif Works.GOLD[k]:
		price(app, x + (52 if wood >= 10 else 42) * ratio, y, "gold", Works.GOLD[k], stock.gold, ratio)


func _tile(app, k: int, tile: Rect2, ratio: float, extra := false):
	var button := key(k)
	var over: bool = app.target(tile, button) or app.hotkeys.focused(button)
	var selected: bool = app.builder.active and app.builder.kind == k
	if selected or over:
		app.panel(tile.grow(-1.), Color("2c4443"), app.GOLD if selected else app.LINE, 4., false)
	var label := title(k, app.game, app.me)
	var enhanced := label != title(k)
	var ink: Color = app.GOLD if selected or over else app.MINT if enhanced else app.BONE
	var x := tile.position.x
	var y := tile.get_center().y
	if app.options.compact and not extra:
		var span := minf(40. * ratio, tile.size.x * .3)
		_sprite(app, k, Vector2(x + span * .5 + 3., y), span)
		# Keep the familiar short name in the quick row. The planner and
		# the building inspector show the full name of its upgraded form.
		app.text_at(x + span + 6., y + 6 * ratio, title(k), 17 * ratio, ink, app.bold, 0, tile.size.x - span - 10.)
	else:
		var mid := tile.get_center().x
		var span := minf(31. * ratio, tile.size.x * .27)
		var offset := (39 if not k else 23) * ratio
		app.center(mid, y - 7 * ratio, label, 17 * ratio, ink, app.bold, tile.size.x - 8.)
		_sprite(app, k, Vector2(mid - offset, y + 11 * ratio), span)
		_cost(app, k, mid - offset + span * .6, y + 12 * ratio, ratio)


func shelf(app):
	var b := rect(app)
	var ratio := maxf(1., minf(1.55, .64 / _scale(app)))
	var end := 102. * ratio
	var step := (b.size.x - end - 12.) / QUICK.size()
	app.panel(b, Color("10232af9"), app.LINE, 7)
	app.target(b, "block")
	for slot in QUICK.size():
		var tile := Rect2(b.position + Vector2(4. + step * slot, 3.), Vector2(step, b.size.y - 6.))
		_tile(app, QUICK[slot], tile, ratio)
	var all := Rect2(b.end.x - end - 5., b.position.y + 5., end, b.size.y - 10.)
	var hover: bool = app.target(all, "plan_page")
	var opened: bool = app.popup == "plans"
	var active: bool = opened or (app.builder.active and app.builder.kind not in QUICK)
	app.panel(all, Color("344441" if hover or active else "1f3438"), app.GOLD if hover or active else app.LINE, 4, false)
	app.center(all.get_center().x, all.get_center().y + 6 * ratio, L.t("plan.fold") if opened else L.t("plan.more") % (INFO.size() - QUICK.size()), 18 * ratio, app.GOLD, app.bold, end - 8.)


func _info(app, k: int, b: Rect2, ratio: float):
	var x := b.position.x + 18 * ratio
	var y := b.position.y + 27 * ratio
	var w := b.size.x - 36 * ratio
	var seconds: int = Works.duration(app.game, app.me, k) if k else 12
	var shortcut: String = app.hotkeys.plan_label(app, key(k))
	var label := title(k, app.game, app.me)
	var title_width := w - 190 * ratio
	if shortcut:
		var px: float = _scale(app)
		var text_px: int = app.font_pixels(16 * ratio, px)
		var key_width := clampf(app.bold.get_string_size(shortcut, 0, -1, text_px).x / px + 14 * ratio, 27 * ratio, 116 * ratio)
		title_width -= key_width + 12 * ratio
		var width: float = app.bold.get_string_size(label, 0, -1, app.font_pixels(20 * ratio, px)).x / px
		var cap := Rect2(x + minf(width, title_width) + 12 * ratio, y - 20 * ratio, key_width, 25 * ratio)
		app.panel(cap, Color("1e353c"), app.LINE, 3, false)
		app.center(cap.get_center().x, y - 2 * ratio, shortcut, 16 * ratio, app.LOW, app.bold, key_width - 6 * ratio)
	app.text_at(x, y, label, 20 * ratio, app.GOLD, app.bold, 0, title_width)
	_cost(app, k, x + w - 161 * ratio, y - 7 * ratio, ratio)
	app.text_at(x + w, y, L.t("plan.cost_time") % seconds, 17 * ratio, app.LOW, app.body, 2, 56 * ratio)
	app.text_at(x, y + 30 * ratio, effect(app.game, k, -1, 1, app.me), 18 * ratio, app.BONE, app.body, 0, w)
	app.text_at(x, y + 57 * ratio, where(k), 17 * ratio, app.LOW, app.body, 0, w)


func help(app):
	if app.pressed or app.drag or app.net.comms.opened or app.hidden_hud:
		return
	var hovered: String = app.hit(app.pointer)
	var opened: bool = app.popup == "plans"
	for k in range(INFO.size()) if opened else QUICK:
		var button := key(k)
		if not app.hotkeys.focused(button) and button != hovered:
			continue
		# The active plan already shows its cost, effect and placement rule.
		if not opened and app.builder.active and app.builder.kind == k:
			continue
		var ratio := maxf(1., .72 / _scale(app))
		var dims := Vector2(574, 102) * ratio
		var center := rect(app).get_center().x
		for entry in app.buttons:
			if entry[1] == button:
				center = entry[0].get_center().x
				break
		var top := rect(app).position.y
		if opened:
			top = expanded(app).position.y
		elif app.selected >= 0:
			top = app.inspector.top(app)
		elif app.builder.active or app.builder.picked >= 0:
			top -= 112 * ratio
		var pos := Vector2(clampf(center - dims.x * .5, 10., app.size.x - dims.x - 10.), top - dims.y - 9.)
		var b := Rect2(pos, dims)
		app.panel(b, Color("0d2129fc"), app.LINE, 6)
		_info(app, k, b, ratio)
		return


# Open upward from the same button. No second copy of the quick tools,
# and the active blueprint and its position survive toggling the extra rows.
func expanded(app) -> Rect2:
	var shelf_rect := rect(app)
	var row := clampf(45. / _scale(app), 69., 102.)
	var height := row * MORE.size() + 10.
	return Rect2(shelf_rect.position - Vector2(0, height + 6.), Vector2(shelf_rect.size.x, height))


func catalogue(app):
	var menu := expanded(app)
	var ratio := clampf(.72 / _scale(app), 1., 1.54)
	var row := (menu.size.y - 10.) / MORE.size()
	app.panel(menu, Color("10232afc"), app.LINE, 7)
	app.target(menu, "block")
	for n in MORE.size():
		var step: float = (menu.size.x - 10.) / MORE[n].size()
		var y := menu.position.y + 5. + row * n
		for slot in MORE[n].size():
			var tile := Rect2(menu.position.x + 5. + step * slot, y, step, row)
			_tile(app, MORE[n][slot], tile, ratio, true)
	shelf(app)
	help(app)
