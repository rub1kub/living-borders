extends "first_input.gd"
## godot --headless --fixed-fps 10 --path prototype --script ../tools/build_input.gd -- --silent
## Omit --headless to also compare the rendered construction sites before and after completion.
## Fixtures supply the budget, land and snapshots. All player orders use input events.
const Works = preload("res://works.gd")
const HOME := Vector2(122, 142)
const TOWN := Vector2(236, 125)
const WATER := Vector2(416, 77)
const INLAND := Vector2(82.5, 172.5)
const LOTS := [TOWN, Vector2(77, 119), Vector2(135, 93), Vector2(169, 149), Vector2(129, 193)]
var town_id := -1


func control(key_name: String) -> Rect2:
	for b in app.buttons:
		if b[1] == key_name:
			return b[0]
	return Rect2()


func touch(pos: Vector2):
	var pixel = root.get_final_transform() * app.get_global_transform_with_canvas() * pos
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = pixel
		event.pressed = pressed
		Input.parse_input_event(event)
		await frame()


func wallet() -> Vector2i:
	var p = app.game.s.f[app.me]
	return Vector2i(p.g, p.w)


func hover_tool(id: String):
	var mouse := InputEventMouseMotion.new()
	mouse.position = root.get_final_transform() * app.get_global_transform_with_canvas() * control(id).get_center()
	Input.parse_input_event(mouse)
	await frame()
	check(app.hit(app.pointer) == id and not app.builder.active, "Hover does not place " + id)


func _placement_hint():
	# Exercise the transition even in unattended runs that skip capital selection.
	app.reset()
	app.running = true
	app.close_menu()
	app.net.placement.begin(app)
	await frame()
	await button("place_auto")
	await button("place_confirm")
	app.paused = true
	await frame()
	check(not app.net.placement.active and not app.hit(app.pointer) and app._first_border_hint(),
		"После выбора столицы подсказку о границе не закрывает описание постройки")
	await capture_frame("first_hint")
	var g = app.game
	# Probe past the starting disc (37 world units on the classic board).
	var distance := maxf(42., g.frontier.tile_step * 9.)
	var other := 1
	var origin: Vector2 = g.positions[g.capital(other)]
	for i in 24:
		var probe: Vector2 = origin + Vector2.from_angle(TAU * i / 24.) * distance
		if g.frontier.order(g, other, g.frontier.sector(probe)):
			break
	check(g.s.claims.any(func(c): return c.f == other) and app._first_border_hint(),
		"Расширение соседа не убирает подсказку игрока")
	await hover_tool("plan_tool_4")
	await capture_frame("first_hover")
	await button("plan_tool_4")
	check(app.builder.active and app.builder.kind == Works.SHIPYARD, "Первый клик выбирает верфь")
	await key(KEY_ESCAPE)
	await key(KEY_5)
	check(app.builder.active and app.builder.kind == Works.SHIPYARD, "Верфь доступна с клавиатуры")
	await key(KEY_ESCAPE)
	await touch(control("plan_tool_4").get_center())
	check(app.builder.active and app.builder.kind == Works.SHIPYARD, "Верфь доступна касанием")
	await touch(control("plan_cancel").get_center())
	origin = g.positions[g.capital(app.me)]
	for i in 24:
		var p: Vector2 = app.sea.screen(origin + Vector2.from_angle(TAU * i / 24.) * distance)
		var preview: Dictionary = app.orders._read(app, p)
		if preview.has("points") and not preview.q.err:
			await touch(p)
			break
	check(g.s.claims.any(func(c): return c.f == app.me) and not app._first_border_hint(),
		"Первый приказ касанием занимает землю и убирает подсказку")
	app.home()
	app.last_touch = 0.
	await frame()


func _shelf_input():
	var original = app.options.duplicate()
	var before := wallet()
	for preset in [[65, 90, "ru"], [110, 115, "en"]]:
		app.options.ui = preset[0]
		app.options.text = preset[1]
		app.options.language = preset[2]
		app.apply_options()
		await frame()
		var keys := ["construct", "plan_tool_1", "plan_tool_2", "plan_tool_3", "plan_tool_4"]
		var last := control("cards").end.x
		for id in keys:
			var b := control(id)
			check(
				b.size.y >= 48. and b.position.x > last - 1.
				and app.hit(b.get_center()) == id and b.end.x < app.size.x - 255.,
				"Прямой выбор %s при масштабе %d" % [id, preset[0]]
			)
			last = b.end.x
		controls_fit("Полка %s" % preset[2])
		await hover_tool("plan_tool_4")
		await capture_frame("shelf_" + preset[2])
		var hand := control("cards")
		var toggle := control("plan_page")
		var town_button := control("construct")
		await button("plan_page")
		check(app.popup == "plans", "Каталог открывается одним нажатием")
		for tool in Works.NAMES.size():
			var id: String = "plan_tool_" + str(tool) if tool else "construct"
			var rect := control(id)
			check(
				rect.size.y >= 48. and app.hit(rect.get_center()) == id
				and app.buttons.filter(func(entry): return entry[1] == id).size() == 1,
				"Есть ровно одна кнопка %s" % app.L.t(Works.NAMES[tool])
			)
		controls_fit("Каталог %s" % preset[2])
		await hover_tool("plan_tool_" + str(Works.MINE))
		var panel: Rect2 = app.builder.menu.expanded(app)
		check(hand == control("cards") and toggle == control("plan_page") and town_button == control("construct"),
			"The toggle and quick tools stay exactly where they were")
		check(panel.end.y == app.builder.menu.rect(app).position.y - 6.
			and panel.position.x < toggle.position.x and panel.end.x >= toggle.end.x,
			"The extra buildings open directly above the shelf")
		await capture_frame("catalogue_" + preset[2])
		await click(toggle.get_center())
		check(not app.popup and not app.builder.active, "Same click closes the extra options")
		await click(toggle.get_center())
		await key(KEY_ESCAPE)
		check(not app.popup and not app.builder.active, "Закрытие каталога без смены инструмента")
		await button("plan_tool_4")
		await key(KEY_F)
		check(app.builder.active and not app.builder.point.is_finite()
			and not control("plan_locate").has_area() and not control("plan_ok").has_area()
			and app.builder._guidance(app, false) == app.L.t("plan.site_shipyard"),
			"Верфь ждёт выбора берега вручную, F не выбирает за игрока")
		controls_fit("Выбор берега %s" % preset[2])
		await capture_frame("yard_manual_" + preset[2])
		await button("plan_cancel")
		for slot in 5:
			check(app.builder.shortcut(slot) == slot, "Быстрый доступ не переставил здания")
	app.options = original
	app.apply_options()
	await frame()
	for k in 5:
		await key(KEY_1 + k)
		check(
			app.builder.active and app.builder.kind == k and not control("plan_ok").has_area(),
			"Клавиша %d выбирает инструмент" % (k + 1)
		)
	await key(KEY_ESCAPE)
	await key(KEY_B)
	check(app.builder.active and app.builder.kind == 0, "Клавиша B выбирает город")
	await key(KEY_ESCAPE)
	check(wallet() == before and not app.builder.active, "Выбор и отмена не расходуют ресурсы")


func rejected(pos: Vector2, reason: String):
	var previous := wallet()
	var jobs: int = app.game.s.jobs.size()
	var works: int = app.game.s.works.size()
	await click(app.sea.screen(pos))
	var error: String = app.builder.offer.get("err", "")
	check(
		error == app.L.t(reason) and not control("plan_ok").has_area(),
		"Недоступное место %s, причина «%s»" % [pos, error]
	)
	await key(KEY_ENTER)
	check(
		(
			app.builder.active
			and wallet() == previous
			and app.game.s.jobs.size() == jobs
			and app.game.s.works.size() == works
		),
		"Enter не обходит отказ"
	)


func relocate() -> bool:
	var g = app.game
	var home: int = g.capital(app.me)
	var old: Vector2 = g.positions[home]
	var grid = g.frontier.grid
	var budget := wallet()
	await button("home")
	await button("relocate_home")
	await click(app.sea.screen(HOME))
	if not check(
		(
			app.builder.source == home
			and control("plan_ok").has_area()
			and app.builder.offer.time == 0
			and app.builder.offer.g == 0
			and app.builder.offer.w == 0
		),
		"Начальный перенос столицы бесплатен"
	):
		return false
	await button("plan_ok")
	if not check(
		(
			g.s.t < 60
			and g.positions[home].distance_to(HOME) < 1.
			and g.map_data.sites[home] == old
			and app.sea.sites[home] == g.positions[home]
			and g.s.land[grid.index_of(old)] == 0
			and g.s.land[grid.index_of(HOME)] == app.me + 1
			and wallet() == budget
			and not g.s.jobs
		),
		"Столица и граница перемещены без изменения карты и без расхода"
	):
		return false
	await button("home")
	check(
		(
			app.selected == home
			and not control("relocate_home").has_area()
			and g.plot(app.me, old, home).err == app.L.t("plot.home_late")
		),
		"Второй перенос недоступен и в меню, и в расчёте цены"
	)
	await button("close")
	return true


func _town_panels():
	var plan = app.builder
	var g = app.game
	var spot: Vector2 = plan.point
	var budget := wallet()
	await button("army")
	await key(KEY_ENTER)
	check(
		app.popup == "army" and not plan.active and not control("plan_ok").has_area()
		and plan.point == spot and not g.s.jobs and wallet() == budget,
		"Войска скрывают строительство, Enter не создаёт невидимый заказ"
	)
	await key(KEY_ESCAPE)
	check(
		app.popup == "" and plan.active and plan.point == spot and control("plan_ok").has_area(),
		"После Esc из войск вернулось выбранное место города"
	)
	await button("cards")
	check(
		app.popup == "book" and not control("plan_ok").has_area() and plan.point == spot,
		"Коллекция карточек скрывает подтверждение"
	)
	var cell: int = g.frontier.grid.index_of(spot)
	var previous: int = g.s.land[cell] - 1
	g.frontier.place(g.s, cell, 1)
	g.s.land_rev += 1
	await button("close")
	await key(KEY_ENTER)
	check(
		plan.active and plan.point == spot and plan.offer.get("err") == app.L.t("plot.occupied")
		and not control("plan_ok").has_area() and not g.s.jobs and wallet() == budget,
		"Земля перешла сопернику за открытой панелью, заказ недоступен"
	)
	g.frontier.place(g.s, cell, previous)
	g.s.land_rev += 1
	await frame()
	check(control("plan_ok").has_area() and plan.point == spot, "Участок снова доступен")
	for i in 4:
		await button("plus")
	await key(KEY_ENTER)
	check(
		control("plan_locate").has_area() and not control("plan_ok").has_area()
		and not g.s.jobs and wallet() == budget,
		"Выбранное место за пределами экрана нельзя подтвердить"
	)
	await button("plan_locate")
	check(control("plan_ok").has_area() and plan.point == spot, "Камера вернулась к участку")
	await button("normal")
	check(plan.active and plan.point == spot and plan.kind == 0, "Сброс камеры сохраняет город")


func charter() -> bool:
	var g = app.game
	var budget := wallet()
	await button("construct")
	if not check(
		app.builder.active and app.builder.kind == 0 and not control("plan_ok").has_area(),
		"Строить открывает выбор места без подтверждения до первого нажатия"
	):
		return false
	controls_fit("Строительство")
	await rejected(WATER, "plot.land")
	await rejected(g.positions[g.capital(1)], "plot.occupied")
	await click(app.sea.screen(TOWN))
	var preview: Dictionary = app.builder.offer.duplicate()
	if not check(
		(
			not preview.err
			and control("plan_ok").has_area()
			and g.map_data.sites.all(func(p): return p.distance_to(TOWN) > 12.)
		),
		"Свободное место вне всех исходных точек"
	):
		return false
	await _town_panels()
	await button("plan_cancel")
	await key(KEY_A)
	await key(KEY_A)
	check(
		(
			not app.builder.active
			and not app.builder.point.is_finite()
			and not g.s.jobs
			and wallet() == budget
			and not g.s.plots.has(preview.b)
		),
		"Отмена не создаёт город и не расходует ресурсы"
	)
	await button("construct")
	await touch(app.sea.screen(TOWN))
	var ok := control("plan_ok")
	if not check(
		ok.has_area() and app.builder.point.distance_to(TOWN) < 1., "Точка выбрана касанием"
	):
		return false
	await touch(ok.get_center())
	await key(KEY_ENTER)
	await create_timer(.55).timeout
	town_id = preview.b
	return check(
		(
			g.s.jobs.size() == 1
			and g.s.jobs[0].kind == g.SETTLE
			and g.s.jobs[0].b == town_id
			and not app.builder.active
			and g.positions[town_id].distance_to(TOWN) < 1.
			and app.sea.sites[town_id] == g.positions[town_id]
			and budget - wallet() == Vector2i(preview.g, preview.w)
		),
		"Касание и повторный Enter создают один заказ с указанной ценой и координатами"
	)


func reserve_land(center: Vector2, radius: float):
	var g = app.game
	for cell in g.frontier.grid.disc(center, radius):
		if not g.s.land[cell]:
			g.frontier.place(g.s, cell, app.me)
	g.s.land_rev += 1


func inspect_work(idx: int, finger := false) -> bool:
	var b = app.game.s.works[idx]
	var budget := wallet()
	var point: Vector2 = app.sea.screen(b.pos - Vector2(0, 9))
	if finger:
		await touch(point)
	else:
		await click(point)
	return check(
		app.builder.picked == idx and not app.builder.active and app.selected == -1
		and app.popup == "" and control("close").has_area()
		and control("alert" + str(b.home)).has_area() and control("construct").has_area()
		and wallet() == budget,
		"Выбрана постройка %s, привязка к городу %d" % [app.L.t(Works.NAMES[b.kind]), b.home]
	)


func build(kind: int, pos: Vector2, home: int) -> bool:
	var s = app.game.s
	var count: int = s.works.size()
	var budget := wallet()
	var tool := "plan_tool_" + str(kind)
	if kind == Works.FORT:
		await touch(control(tool).get_center())
	else:
		await button(tool)
	check(
		app.builder.active and app.builder.kind == kind and not app.builder.point.is_finite(),
		"Выбор одним нажатием на полку"
	)
	if kind == Works.SHIPYARD:
		await rejected(INLAND, "works.shore")
		check(app.builder._reason(app) == app.L.t("works.shore"), "The marker explains that a shipyard needs water")
		await capture_frame("yard_inland")
		var inland: Vector2 = app.builder.point
		await key(KEY_F)
		check(not control("plan_locate").has_area() and not control("plan_ok").has_area()
			and app.builder.point == inland and wallet() == budget and s.works.size() == count,
			"The player must pick a new site after an invalid placement")
	if kind == Works.FORT:
		await touch(app.sea.screen(pos))
	else:
		await click(app.sea.screen(pos))
	if kind == Works.SHIPYARD:
		var pinned: Vector2 = app.builder.point
		await key(KEY_N)
		await key(KEY_N)
		check(not app.popup and app.builder.active and app.builder.point == pinned
			and pinned.distance_to(pos) < 1. and not control("plan_locate").has_area()
			and app.builder.offer.get("site_ok", false) and wallet() == budget and s.works.size() == count,
			"The catalogue preserves the manually selected coast without spending")
		await capture_frame("yard_coast")
	var offer: Dictionary = app.builder.offer.duplicate()
	if not check(
		(
			control("plan_ok").has_area()
			and not offer.err
			and offer.a == home
			and offer.w == Works.COST[kind]
			and offer.time == Works.TIME[kind]
		),
		"Участок %s для %s — %s" % [pos, app.L.t(Works.NAMES[kind]), offer.err]
	):
		return false
	if kind == Works.FORT:
		var towns = app.builder.fort_sites(app.game, offer.pos, app.me, false)
		check(towns == PackedInt32Array([home]) and wallet() == budget, "Предпросмотр защищает столицу")
		controls_fit("Подтверждение форта")
		await touch(control("plan_ok").get_center())
		await create_timer(.55).timeout
	else:
		await button("plan_ok")
	if not check(
		(
			not app.builder.active
			and s.works.size() == count + 1
			and budget - wallet() == Vector2i(0, Works.COST[kind])
		),
		"Один заказ и одно списание дерева"
	):
		return false
	var b = s.works.back()
	if not check(
		(
			b.kind == kind
			and b.home == home
			and b.pos.distance_to(pos) < 1.
			and b.end == s.t + Works.TIME[kind]
			and not Works.active(app.game, home, kind)
		),
		"Эффект не действует до окончания стройки"
	):
		return false
	var finger := kind == Works.MILL
	if not await inspect_work(count, finger):
		return false
	check(not control("plan_upgrade").has_area(), "Текущая стройка не допускает улучшения")
	if finger:
		await touch(control("close").get_center())
		await create_timer(.55).timeout
	else:
		await button("close")
	return check(app.builder.picked < 0 and control("construct").has_area(), "Осмотр стройки закрыт")


func advance(t: int) -> bool:
	if app.speed == 1:
		await button("speed")
		await button("speed")
	else:
		await key(KEY_SPACE)
	if not await wait_until(t):
		return false
	await key(KEY_SPACE)
	return check(app.paused, "Проверяем состояние на паузе")


func building_yields() -> Vector2i:
	# Test the raw bonus independently of overstock and city upkeep.
	var result := [0, 0]
	Works.production(app.game, app.me, result)
	return Vector2i(result[0], result[1])


func picture():
	if DisplayServer.get_name() == "headless":
		return null
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func find_landing(home: int) -> Vector2:
	# The bots may have claimed part of the opposite coast.
	var g = app.game
	for cell in g.frontier.grid.disc(Vector2(152, 278), 60.):
		var point: Vector2 = g.frontier.grid.center(cell)
		var offer: Dictionary = g.plot(app.me, point)
		if not offer.err and offer.a == home and offer.sea:
			return point
	return Vector2.INF


func crossing(home: int, landing: Vector2, wood: int, duration: int):
	await button("construct")
	await click(app.sea.screen(landing))
	var offer: Dictionary = app.builder.offer
	check(
		(
			control("plan_ok").has_area()
			and offer.sea
			and offer.a == home
			and offer.w == wood
			and offer.time == duration
		),
		"Переправа стоит %d дерева и длится %d с — %s" % [wood, duration, offer.err]
	)
	await button("plan_cancel")


func inspect_finished(home: int) -> bool:
	var s = app.game.s
	# A tall neighbouring keep can overlap the city gate. Clicking the
	# overlapping pixels must still open the city, then the fort below it.
	var keep: Dictionary = s.works[2]
	var original_position: Vector2 = keep.pos
	keep.pos = app.game.positions[home] + Vector2(0, 30)
	keep.upgrade_end = s.t
	await frame()
	await click(app.sea.screen(app.game.positions[home]))
	check(app.selected == home and app.builder.picked < 0, "Башня у ворот не перехватывает нажатие на город")
	await button("close")
	await inspect_work(2)
	await button("close")
	keep.pos = original_position
	keep.erase("upgrade_end")
	await frame()
	for idx in s.works.size():
		if not await inspect_work(idx):
			return false
	controls_fit("Осмотр верфи")
	var port = s.works.back()
	for mode in 3:
		var button_id := "navy_" + str(mode)
		check(control(button_id).has_area(), "Кнопка приказа флоту " + button_id)
	var ships = s.fleet.filter(func(ship): return ship.f == app.me and not ship.trade)
	if check(ships.size() == 1, "Корабль вышел с новой верфи"):
		var point: Vector2 = app.sea.screen(ships[0].p)
		check(app.builder.ship_at(app, point) == ships[0], "Выбор видимого корабля в море")
	await click(app.sea.screen(port.launch))
	check(app.builder.picked == s.works.size() - 1, "Причал также открывает верфь")
	var original_options = app.options.duplicate()
	for variant in [[65, 90, "ru"], [110, 115, "en"]]:
		app.options.ui = variant[0]
		app.options.text = variant[1]
		app.options.language = variant[2]
		app.apply_options()
		await frame()
		controls_fit("Верфь %s, интерфейс %d%%" % [variant[2], variant[0]])
		check(
			control("alert" + str(home)).has_area() and control("close").has_area(),
			"Доступны обе кнопки осмотра"
		)
	app.options = original_options
	app.apply_options()
	await frame()
	await button("alert" + str(home))
	check(app.builder.picked < 0 and app.selected == home, "Кнопка ведёт в обслуживаемый город")
	await button("plus")
	var fort = s.works[2]
	var p: Vector2 = app.sea.screen(fort.pos - Vector2(0, 8))
	await click(p)
	if not check(
		app.builder.picked == 2 and app.selected < 0,
		"При приближении форт выбирается одним нажатием"
	):
		return false
	# Reproduce snapshots arriving in a different order, then a change of owner.
	var original: Array = s.works
	s.works = original.duplicate(true)
	s.works.reverse()
	await frame()
	var moved: int = s.works.size() - 3
	check(
		app.builder.picked == moved and s.works[moved].pos == fort.pos,
		"Перестановка сохраняет выбор"
	)
	s.works[moved].f = 1
	s.works[moved].home = -1
	await frame()
	check(
		app.builder.picked == moved and not control("alert" + str(home)).has_area()
		and control("close").has_area(),
		"Захваченное укрепление не ведёт к прежнему городу"
	)
	s.works.remove_at(moved)
	await frame()
	check(
		app.builder.picked < 0 and not control("close").has_area(),
		"Исчезнувшая постройка снята с выбора"
	)
	s.works = original
	await button("normal")
	return true


func buildings() -> bool:
	var g = app.game
	var home: int = g.capital(app.me)
	reserve_land(HOME, 87.)
	g.s.f[app.me].w = 100
	var before = await picture()
	var defence: int = g.defence(home)
	for kind in range(Works.MILL, Works.SHIPYARD + 1):
		if not await build(kind, LOTS[kind], home):
			return false
	await button("plan_tool_1")
	await rejected(INLAND, "works.already")
	await key(KEY_ESCAPE)
	if not await advance(g.s.works.back().end):
		return false
	var after = await picture()
	check(
		(
			g.s.who[town_id] == app.me
			and g.positions[town_id].distance_to(TOWN) < 1.
			and app.site_at(app.sea.screen(TOWN)) == town_id
		),
		"Город доступен для выбора там, где его заложили"
	)
	for b in g.s.works:
		var texture = app.sea.structures._buildings[b.kind]
		check(
			(
				Works.active(g, home, b.kind)
				and app.sea.visible_world.has_point(b.pos)
				and texture != null
				and texture.get_width() > 0
			),
			"Активная постройка на карте — " + app.L.t(Works.NAMES[b.kind])
		)
		if before and after:
			var transform = root.get_final_transform() * app.get_global_transform_with_canvas()
			var center = transform * app.sea.screen(b.pos - Vector2(0, 8))
			var bounds := Rect2i(Vector2i(center) - Vector2i(7, 7), Vector2i(14, 14))
			check(
				before.get_region(bounds).get_data() != after.get_region(bounds).get_data(),
				"Изображение участка изменилось"
			)
	var port = g.s.works.back()
	var grid = g.frontier.grid
	check(grid.site(grid.index_of(port.launch)) < 0, "Причал верфи выходит в воду")
	check(g.defence(home) == defence + 2, "Укрепление прибавило две единицы защиты")
	if not await inspect_finished(home):
		return false
	var landing := find_landing(home)
	if not check(landing.is_finite(), "Участок за проливом %s" % landing):
		return false
	await crossing(home, landing, 4, 12)
	if not await lose_land(home, landing, defence):
		return false
	reserve_land(TOWN, 62.)
	return await build(Works.MILL, Vector2(289, 147), town_id)


func lose_land(home: int, landing: Vector2, defence: int) -> bool:
	var g = app.game
	var grid = g.frontier.grid
	var income := building_yields()
	if not await inspect_work(0):
		return false
	for b in g.s.works:
		g.frontier.place(g.s, grid.index_of(b.pos), -1)
	g.s.land_rev += 1
	if not await advance(g.s.t + 1):
		return false
	check(
		(
			g.s.works.all(func(b): return b.f == -1 and b.home == -1)
			and g.defence(home) == defence
			and income - building_yields() == Vector2i(4, 3)
		),
		"Без земли пропадают бонусы верфи, мельницы, склада и укрепления"
	)
	check(
		app.builder.picked == 0 and not control("alert" + str(home)).has_area()
		and control("close").has_area(),
		"Нейтральная мельница остаётся открытой без перехода в город"
	)
	await key(KEY_ESCAPE)
	await crossing(home, landing, 6, 15)
	reserve_land(HOME, 87.)
	if not await advance(g.s.t + 1):
		return false
	return check(
		income == building_yields() and g.defence(home) == defence + 2,
		"Возврат земли восстанавливает эффекты"
	)


func _upgrade_fort():
	var g = app.game
	var s = g.s
	var player = s.f[app.me]
	var home: int = g.capital(app.me)
	var fort = s.works[2]
	# Found a third town just outside the original circle, inside level II.
	await button("construct")
	await click(app.sea.screen(INLAND))
	var offer: Dictionary = app.builder.offer
	if not check(offer and not offer.err, "Место для третьего города"):
		return
	var third: int = offer.b
	await button("plan_ok")
	if not await advance(g.job_at(third).end) or not await inspect_work(2):
		return
	var marks = app.builder.fort_sites(g, fort.pos, app.me, true)
	check(
		marks.size() == 2 and home in marks and town_id in marks and third not in marks
		and Works.fort_bonus(g, home) == 2 and Works.fort_bonus(g, third) == 0,
		"Радиус I закрывает два своих города"
	)
	var stock: int = player.w
	player.w = Works.UPGRADE_COST - 1
	await frame()
	check(not control("plan_upgrade").has_area(), "Нехватка одного дерева блокирует улучшение")
	player.w = stock
	await frame()
	controls_fit("Улучшение форта")
	if not check(control("plan_upgrade").has_area(), "Доступен переход на уровень II"):
		return
	player.gold = Works.KEEP_GOLD
	var before = await picture()
	await touch(control("plan_upgrade").get_center())
	await create_timer(.55).timeout
	if not check(
		fort.get("upgrade_end", 0) == s.t + 12 and player.w == stock - 9
		and not control("plan_upgrade").has_area() and app.builder.picked == 2,
		"Улучшение касанием стоит 9 дерева и занимает 12 с"
	):
		return
	if not await advance(fort.upgrade_end - 3):
		return
	check(
		Works.level(g, fort) == 1 and Works.fort_bonus(g, third) == 0
		and Works.fort_bonus(g, home) == 2 and not control("plan_upgrade").has_area(),
		"До завершения работает первый радиус без повторного списания"
	)
	if not await advance(fort.upgrade_end):
		return
	var after = await picture()
	marks = app.builder.fort_sites(g, fort.pos, app.me, true, Works.level(g, fort))
	check(
		Works.level(g, fort) == 2 and Works.fort_radius(g, 2) == Works.fort_radius(g) * 1.25
		and marks.size() == 3 and third in marks and Works.fort_bonus(g, third) == 3
		and Works.fort_bonus(g, home) == 3 and control("plan_upgrade").has_area(),
		"Уровень II защищает все три города и даёт +3 один раз"
	)
	if before and after:
		var transform = root.get_final_transform() * app.get_global_transform_with_canvas()
		var center = transform * app.sea.screen(fort.pos - Vector2(0, 25))
		var bounds := Rect2i(Vector2i(center) - Vector2i(5, 5), Vector2i(10, 10))
		check(
			before.get_region(bounds).get_data() != after.get_region(bounds).get_data(),
			"Новая башня возвышается над прежней стеной"
		)
	await button("close")
	await click(app.sea.screen(fort.pos - Vector2(0, 31)))
	check(app.builder.picked == 2, "Новая башня входит в область нажатия")
	player.gold = Works.KEEP_GOLD - 1
	await frame()
	check(not control("plan_upgrade").has_area(), "Для цитадели нужно золото")
	player.gold += 1
	await frame()
	var reserve: int = player.w
	await button("plan_upgrade")
	if not check(
		fort.get("keep_end") == s.t + Works.KEEP_TIME and player.gold == 0
		and player.w == reserve - Works.KEEP_COST and Works.level(g, fort) == 2,
		"При закладке цитадели списаны дерево и золото, до завершения сохраняется II"
	):
		return
	if not await advance(fort.keep_end):
		return
	check(
		Works.level(g, fort) == 3 and Works.fort_bonus(g, home) == 4
		and not control("plan_upgrade").has_area(),
		"Завершённая цитадель добавляет четыре единицы защиты"
	)
	await button("close")


func relocation_deadline():
	await key(KEY_ESCAPE)
	await button("leave")
	await button("home")
	await button("solo")
	if not await launch_match("play_solo"):
		return
	await key(KEY_SPACE)
	var g = app.game
	var home: int = g.capital(app.me)
	check(
		(
			g.s.works.is_empty()
			and g.positions[home] == g.map_data.sites[home]
			and not g.plot(app.me, HOME, home).err
		),
		"Новая игра начинается без построек и с правом переноса столицы"
	)
	if not await advance(30) or not await advance(60):
		return
	await button("home")
	check(
		(
			g.s.t >= 60
			and app.selected == home
			and not control("relocate_home").has_area()
			and g.plot(app.me, g.positions[home], home).err == app.L.t("plot.home_late")
		),
		"После первой минуты нельзя перенести даже нетронутую столицу"
	)


func _overview_plan():
	await button("construct")
	await click(app.sea.screen(TOWN))
	app.game.draw(app.me)
	await key(KEY_C)
	check(
		app.popup == "draft" and app.builder.point.is_finite() and not app.builder.active,
		"Уходим из партии с незавершённым выбором под карточками"
	)
	await button("menu")
	await button("leave")
	await button("home")
	await button("solo")
	await button("world_size_3")
	if not await launch_match("play_solo"):
		return
	await key(KEY_SPACE)
	var g = app.game
	var plan = app.builder
	var home: int = g.capital(app.me)
	check(not plan.active and not plan.point.is_finite(), "В новой партии нет прежнего плана")
	await button("home")
	await button("close")
	g.s.f[app.me].w = 30
	var budget := wallet()
	var lot := Works.suggest(g, app.me, home, Works.FORT)
	if not check(lot.is_finite(), "Есть участок для форта на большой карте"):
		return
	await button("plan_tool_3")
	await click(app.sea.screen(lot))
	var spot: Vector2 = plan.point
	if not check(control("plan_ok").has_area(), "Подтверждение форта открыто"):
		return
	await key(KEY_0)
	await key(KEY_ENTER)
	check(
		app.sea.overview and plan.point == spot and not control("plan_ok").has_area()
		and control("plan_locate").has_area() and not g.s.works and wallet() == budget,
		"Обзор оставляет метку и не принимает Enter"
	)
	await key(KEY_F)
	check(not app.sea.overview and plan.point == spot and control("plan_ok").has_area()
		and not control("plan_locate").has_area() and not g.s.works and wallet() == budget,
		"F возвращает камеру к выбранному игроком участку")
	await key(KEY_0)
	await touch(app.sea.screen(spot) + Vector2(16, 0))
	await create_timer(.55).timeout
	check(
		not app.sea.overview and plan.kind == Works.FORT and plan.point == spot
		and control("plan_ok").has_area(), "Касание в обзоре приближает, не переносит форт"
	)
	g.draw(app.me)
	await key(KEY_C)
	await button("book")
	await button("cards")
	await key(KEY_ENTER)
	check(app.popup == "draft" and not g.s.works and wallet() == budget, "Раздача защищает от Enter")
	await key(KEY_2)
	check(
		app.popup == "" and plan.kind == Works.FORT and plan.point == spot
		and control("plan_ok").has_area() and not g.s.works,
		"Выбор карточки возвращает форт в прежней точке"
	)
	await button("plan_tool_1")
	await key(KEY_ENTER)
	check(
		plan.kind == Works.MILL and not plan.point.is_finite()
		and not control("plan_ok").has_area() and not g.s.works,
		"Смена инструмента отменяет старую точку"
	)
	await click(app.sea.screen(spot))
	await key(KEY_A)
	await button("home")
	await button("close")
	check(not plan.active and not plan.point.is_finite(), "Переход к городу отменяет скрытый план")


func run():
	if not isolate_profile():
		quit(1)
		return
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(960, 540)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	if DisplayServer.get_name() != "headless":
		# Wait for the window manager to deliver its initial resize and focus events.
		await RenderingServer.frame_post_draw
		await frame()
		check(root.size == Vector2i(960, 540), "Окно минимального размера")
	await _placement_hint()
	if not await start_classic():
		return finish()
	await key(KEY_SPACE)
	await _shelf_input()
	if await relocate() and await charter() and await buildings():
		await _upgrade_fort()
		await relocation_deadline()
		await _overview_plan()
	finish()
