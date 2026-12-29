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
	await button("plan_cancel")
	check(
		(
			not app.builder.active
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
		and not app.citizen and app.popup == "" and control("close").has_area()
		and control("alert" + str(b.home)).has_area() and not control("construct").has_area()
		and wallet() == budget,
		"Выбрана постройка %s, привязка к городу %d" % [app.L.t(Works.NAMES[b.kind]), b.home]
	)


func build(kind: int, pos: Vector2, home: int) -> bool:
	var s = app.game.s
	var count: int = s.works.size()
	var budget := wallet()
	await button("construct")
	await button("plan_tool_" + str(kind))
	if kind == Works.SHIPYARD:
		await rejected(INLAND, "works.shore")
	await click(app.sea.screen(pos))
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


func yields_without_land() -> Vector2i:
	var g = app.game
	var result = g.income(app.me)
	for k in 2:
		var area: int = g.s.f[app.me].harvest[k] + g.s.area[app.me][k]
		result[k] -= floori(float(area) / g.frontier.harvest_threshold)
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
	for idx in s.works.size():
		if not await inspect_work(idx):
			return false
	controls_fit("Осмотр верфи")
	var port = s.works.back()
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
	var near: Vector2 = app.sea.world(p + Vector2(2., 0.)) + Vector2(0, 5)
	# Place a citizen directly behind the fort on the same input frame.
	app.sea.parish.actors.append([near, 0, 0, false, home, 0, 0])
	check(app.sea.detail >= 1.5 and app.sea.parish.nearby(app.sea.world(p)), "Житель у стены")
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = root.get_final_transform() * app.get_global_transform_with_canvas() * p
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	await frame()
	if not check(
		app.builder.picked == 2 and not app.citizen and app.selected < 0,
		"Укрепление имеет приоритет над жителем"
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
	await button("construct")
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
	var income := yields_without_land()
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
			and income - yields_without_land() == Vector2i(4, 3)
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
		income == yields_without_land() and g.defence(home) == defence + 2,
		"Возврат земли восстанавливает эффекты"
	)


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


func run():
	# The renderer opens its shader cache at startup. Keep its original path
	# when the caller has already supplied a clean temporary profile.
	var temp := OS.get_environment("TEMP").replace("\\", "/").trim_suffix("/")
	var prefs := ProjectSettings.globalize_path("user://interface.cfg")
	if not temp.is_empty() and prefs.begins_with(temp + "/") and not FileAccess.file_exists(prefs):
		profile = prefs.get_base_dir()
	elif not isolate_profile():
		quit(1)
		return
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(960, 540)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	if DisplayServer.get_name() != "headless":
		check(root.size == Vector2i(960, 540), "Окно минимального размера")
	if not await start_classic():
		return finish()
	await key(KEY_SPACE)
	if await relocate() and await charter() and await buildings():
		await relocation_deadline()
	finish()
