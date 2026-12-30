extends "first_input.gd"
## godot --headless --path prototype --script ../tools/overview_input.gd -- --silent [--full]
## --full also raises the HUD and font to their largest settings and fills all seats.
## --shots [--desktop] saves 960x540 [1440x840] captures with a graphical renderer.


func right_mouse(from: Vector2, to: Vector2):
	var transform = root.get_final_transform() * app.get_global_transform_with_canvas()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_RIGHT if pressed else 0
		event.position = transform * (from if pressed else to)
		event.global_position = event.position
		Input.parse_input_event(event)
		await frame()
		if pressed and from != to:
			var move := InputEventMouseMotion.new()
			move.button_mask = MOUSE_BUTTON_MASK_RIGHT
			move.position = transform * to
			move.global_position = move.position
			move.relative = move.position - event.position
			Input.parse_input_event(move)
			await frame()


func visible_site(id: int) -> bool:
	var point = app.sea.screen(app.game.map_data.sites[id])
	return (
		Rect2(Vector2.ZERO, app.size).grow(-10).has_point(point)
		and id in app.sea.visible_sites
		and app.hit(point) == ""
	)


func selected_in_detail(id: int) -> bool:
	return app.page == "" and not app.sea.overview and app.selected == id and visible_site(id)


func overview() -> bool:
	return (
		app.page == ""
		and app.sea.overview
		and app.sea.zoom == 1.
		and app.sea.focus == app.sea.world_size * .5
	)


func visit(point: Vector2, id: int, description: String):
	await click(point)
	check(
		selected_in_detail(id),
		"%s %d → выбор %d, масштаб %.2f" % [description, id, app.selected, app.sea.zoom]
	)
	if app.selected >= 0:
		await key(KEY_ESCAPE)
		check(app.selected == -1 and app.page == "" and app.paused, "Esc закрывает только сведения")
	await key(KEY_0)


func visit_markers():
	var ids = app.game.map_data.capitals.duplicate()
	if app.game.s.beacon:
		ids.append(app.game.BEACON)
	var area := Rect2(Vector2.ZERO, app.size)
	check(
		area.encloses(
			Rect2(
				app.sea.screen(Vector2.ZERO),
				app.sea.screen(app.sea.world_size) - app.sea.screen(Vector2.ZERO)
			)
		),
		"Вся карта внутри окна"
	)
	for id in ids:
		var p = app.sea.screen(app.game.map_data.sites[id])
		check(not app.overview.hint_area.has_point(p)
			and not app.overview.hint_area.intersects(app.sea.marker_flag(p)), "Подсказка оставляет цель видимой")
		if check(overview() and visible_site(id), "Виден маркер %d в точке %s" % [id, p]):
			await visit(p, id, "Маркер")
	var targets: Array = app.overview.targets.duplicate()
	var boxes: Array = app.overview.boxes.duplicate()
	var caption: Dictionary = app.overview.caption(app, app.game.country(0), 17, app.C[0])
	check(roundi(caption.height * app.get_viewport_transform().get_scale().y) >= 12,
		"Страна на обзоре подписана кеглем от 12 экранных пикселей")
	var separate := true
	for i in boxes.size():
		for j in i:
			if boxes[i].intersects(boxes[j]):
				separate = false
	check(separate, "Подписи стран не заслоняют друг друга")
	check(
		(app.game.BEACON in targets) == app.game.s.beacon and app.game.capital(app.me) in targets,
		"Подписи соответствуют цели партии, всего подписей %d" % targets.size()
	)
	for i in targets.size():
		var box: Rect2 = boxes[i]
		if check(area.encloses(box) and app.hit(box.get_center()) == "", "Подпись внутри окна"):
			await visit(box.get_center(), targets[i], "Подпись")


func edges_and_touch():
	var sea = app.sea
	await key(KEY_0)
	var center: Vector2 = app.size * .5
	await right_mouse(center, center + Vector2(64, 25))
	check(overview() and not app.quote, "Перетаскивание ПКМ не уводит полный обзор за край мира")
	for corner in [Vector2.ZERO, sea.world_size, Vector2(0, sea.world_size.y), Vector2(sea.world_size.x, 0)]:
		var p: Vector2 = sea.screen(corner)
		var inside := p + p.direction_to(center) * 7
		for offset in [Vector2(0, 16), Vector2(0, 32), Vector2(16, 0), Vector2(32, 0)]:
			if app.overview.pick(inside) < 0:
				break
			inside = p + offset * (center - p).sign()
		var destination: Vector2 = sea.world(inside)
		await click(inside)
		var edge: Vector2 = sea.screen(corner)
		var exact: Vector2 = sea.screen(destination)
		check(
			(
				not sea.overview
				and app.selected == -1
				and Rect2(Vector2.ZERO, app.size).grow(2).has_point(edge)
				and app.hit(exact) == ""
				and app.page == ""
				and not app.quote
			),
			"Прыжок к краю карты %s, цель %s, перекрытие «%s»" % [edge, exact, app.hit(exact)]
		)
		await key(KEY_0)
	var site: int = app.game.BEACON if app.game.s.beacon else app.game.capital(1)
	var point = (
		root.get_final_transform() * app.get_global_transform_with_canvas() * sea.screen(sea.sites[site])
	)
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 0
		touch.position = point
		touch.pressed = pressed
		Input.parse_input_event(touch)
		await frame()
	check(selected_in_detail(site) and app.fingers.is_empty(), "Касание цели без мыши")


func repeated_visits():
	var home: int = app.game.capital(app.me)
	await button("home")
	check(selected_in_detail(home), "Герб возвращает к своей столице")
	controls_fit("Столица")
	await button("close")
	await button("normal")
	await key(KEY_HOME)
	check(selected_in_detail(home), "Home возвращает к своей столице")
	await key(KEY_0)
	var hidden := []
	for id in app.game.map_data.capitals:
		if not visible_site(id):
			hidden.append(id)
	check(hidden.is_empty(), "После Home → 0 панель не закрывает столицы %s" % [hidden])
	await click(app.sea.screen(app.game.map_data.sites[home]))
	check(selected_in_detail(home), "Из обзора повторно доступна та же столица")
	if app.selected >= 0:
		await key(KEY_ESCAPE)
	await key(KEY_0)
	await button("focus" if app.game.s.beacon else "home")
	for step in 8:
		if app.sea.overview:
			break
		await button("minus")
	var beacon: int = app.game.BEACON if app.game.s.beacon else home
	await click(app.sea.screen(app.game.map_data.sites[beacon]))
	check(selected_in_detail(beacon), "После отдаления кнопкой минус можно снова приблизить цель")
	if app.selected >= 0:
		await key(KEY_ESCAPE)
	await key(KEY_0)


func overview_drag():
	var center: Vector2 = app.size * .5
	var delta := Vector2(73, 54)
	var path := PackedVector2Array([center, center + Vector2(52, 9), center + delta])
	await drag_path(path)
	check(
		overview() and not app.quote.is_empty() and not app.sketching and app.line_points.size() >= 2,
		"ЛКМ рисует границу и ждёт подтверждения в полном обзоре"
	)
	if app.quote:
		await key(KEY_ESCAPE)
	await button("plus")
	await button("plus")
	var sea = app.sea
	var before: Vector2 = sea.focus
	check(sea.overview and sea.zoom > 1, "Промежуточный масштаб обзора")
	await drag_path(path)
	check(
		(
			sea.overview
			and sea.screen(before).distance_to(center) <= 2
			and not app.quote.is_empty()
			and app.line_points.size() >= 2
			and not app.sketching
		),
		"Независимо от масштаба ЛКМ рисует, не двигая камеру"
	)
	await key(KEY_ESCAPE)
	await right_mouse(center, center + delta)
	check((sea.screen(before) - center).distance_to(delta) <= 2, "ПКМ перемещает обзор")
	await right_mouse(center + delta, center)
	check(
		sea.overview and sea.screen(before).distance_to(center) <= 2 and app.page == "",
		"ПКМ возвращает карту в исходную точку без открытия меню"
	)


func navigate():
	var center: Vector2 = app.size * .5
	await button("normal")
	if not check(overview(), "Кнопка масштаба открывает обзор"):
		return
	controls_fit("Обзор")
	await capture_frame("overview")
	await visit_markers()
	if app.game.s.beacon:
		await button("focus")
		check(selected_in_detail(app.game.BEACON), "Переход к Маяку из обзора верхней кнопкой")
	else:
		check(not app.buttons.any(func(b): return b[1] == "focus"), "В обычном матче нет перехода к Маяку")
		await button("home")
		check(selected_in_detail(app.game.capital(app.me)), "Переход к столице из обзора")
	await capture_frame("overview_focus")
	await right_mouse(center, center)
	check(app.selected == -1 and app.page == "" and app.paused, "ПКМ закрывает сведения")
	var before: Vector2 = app.sea.focus
	var delta := Vector2(152, 69)
	await right_mouse(center, center + delta)
	check(
		(app.sea.screen(before) - center).distance_to(delta) <= 2 and app.page == "" and app.quote.is_empty(),
		"Перетаскивание ПКМ двигает карту на длину жеста без меню или захвата"
	)
	await key(KEY_0)
	check(overview(), "Клавиша 0 возвращает обзор")
	var p := center + Vector2(115, -93)
	var location: Vector2 = app.sea.world(p)
	await click(p)
	check(
		not app.sea.overview and app.selected == -1 and app.sea.focus.distance_to(location) < 5,
		"Щелчок по свободному месту центрирует камеру"
	)
	await key(KEY_0)
	await repeated_visits()
	await overview_drag()
	await edges_and_touch()


func run():
	if not isolate_profile():
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1440, 840) if "--desktop" in OS.get_cmdline_user_args() else Vector2i(960, 540)
	await frame()
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	if not app.get_script() or not app.get_script().can_instantiate():
		printerr("Не удалось запустить main.gd")
		failed += 1
		return finish()
	if not check(
		ProjectSettings.globalize_path(app.PREFS) == profile.path_join("interface.cfg"), "Изоляция профиля"
	):
		return finish()
	var full := OS.get_cmdline_user_args().has("--full")
	if full:
		await button("settings")
		for i in 6:
			await button("more_ui")
		for i in 3:
			await button("more_text")
		await button("esc")
		check(app.options.ui == 110 and app.options.text == 115, "Максимальный интерфейс и текст")
	print("Окно ", root.size, ", интерфейс ", app.size, ", масштаб ", root.get_final_transform())
	await button("online")
	controls_fit("Настройка сетевой игры")
	await button("esc")
	check(app.page == "title" and not app.running, "Выход из настроек сетевой игры до запуска")
	await button("solo")
	check(not app.room.beacon, "По умолчанию побеждает последняя столица")
	if full:
		await button("goal_beacon")
		for i in 8:
			await button("bots_more")
	controls_fit("Подготовка")
	if not await launch_match("play_solo"):
		return finish()
	await button("pause")
	if not check(
		app.paused and app.game.seats == (16 if full else 8) and app.game.map_data.scale == 9,
		"Огромный мир на паузе"
	):
		return finish()
	var initial = app.game.s.t
	await navigate()
	check(app.game.s.t == initial and app.game.s.jobs.is_empty(), "Время и приказы не изменились")
	finish()
