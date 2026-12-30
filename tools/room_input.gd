extends "first_input.gd"
## godot --headless --path prototype --script ../tools/room_input.gd -- --silent
## Network setup only. No hosting, no connections. Loading is tested in solo.

var steppers := {}


func active(id: String) -> bool:
	return app.buttons.any(func(entry): return entry[1] == id)


func server_list() -> bool:
	return check(
		app.page == "servers" and app.net.mode == app.net.SOLO and not app.running
		and not app.directory.online and not app.directory.busy and not app.addr.visible
		and active("server_create") and active("join_page") and not active("host"),
		"Список серверов предлагает создать комнату или войти по адресу"
	)


func rules_controls(online: bool, label: String):
	controls_fit(label)
	var r = app.room
	var tab := Rect2()
	for row in app.buttons:
		if row[1] == "match_rules":
			tab = row[0]
	var field: Rect2 = app.profile.field.get_rect()
	check(tab.has_area() and tab.end.x <= field.position.x - 259 * r._ui.scale,
		label + " Кнопка правил оставляет место подписи к нику")
	check(active("host" if online else "play_solo") and active("atlas") and active("world_size_9")
		and active("esc") and active("match_easy") == (online and r.rules_open)
		and active("difficulty_normal") == (not online and not r.rules_open)
		and active("team_0") != r.rules_open, label + " Карта, профиль и запуск остаются на своих местах")
	if r.rules_open:
		for value in r.Rules.DRAW_INTERVALS:
			check(active("match_draw_" + str(value)), label + " Интервал " + str(value))
		for value in r.Rules.PEACE_TIMES:
			check(active("match_peace_" + str(value)), label + " Защита " + str(value))


func host_rules():
	var r = app.room
	var starts: Array = r.capitals.duplicate()
	check(not r.rules_open and not r.easy_online and not r.custom_rules(), "Сетевые боты по умолчанию обычные")
	for choice in [["ru", 110], ["en", 65]]:
		var label := "Host " + str(choice[0])
		app.options.language = choice[0]
		app.options.ui = choice[1]
		app.options.text = 115
		app.apply_options()
		await frame()
		rules_controls(true, label)
		await button("match_rules")
		await button("match_draw_150")
		await button("match_peace_180")
		await button("match_easy")
		rules_controls(true, label)
		check(r.draw_interval == 150 and r.peace_until == 180 and r.easy_online and not app.options.gentle_bots,
			"Сетевые правила и лёгкие боты не меняют профиль соло")
		await capture_frame("room_rules_host_" + str(choice[0]))
		await key(KEY_ESCAPE)
		check(app.page == "network" and not r.rules_open and r.custom_rules() and active("host"),
			"Esc показывает состав комнаты, изменённые правила сохранены")
		await button("match_rules")
		await button("match_reset")
		check(not r.custom_rules() and r.draw_interval == 90 and r.peace_until == 50 and not r.easy_online
			and r.capitals == starts and app.net.mode == 0, "Сброс не заменяет карту и не создаёт комнату")
		await button("match_easy")
		await button("match_normal")
		check(not r.easy_online and not r.custom_rules(), "Обычная сложность возвращает стандартные правила")
		await button("match_rules")
	# Leave a host-only preference to check that solo does not inherit it.
	await button("match_rules")
	await button("match_easy")
	await button("match_rules")
	app.options.language = "ru"
	app.options.ui = 80
	app.options.text = 100
	app.apply_options()
	await frame()


func difficulty():
	await button("solo")
	check(app.options.gentle_bots and active("difficulty_easy") and active("difficulty_normal"),
		"Новый профиль начинает с лёгкими ботами")
	for choice in [["ru", 65], ["en", 110]]:
		app.options.language = choice[0]
		app.options.ui = choice[1]
		app.options.text = 115
		app.apply_options()
		await frame()
		rules_controls(false, "Solo difficulty " + choice[0])
		await button("match_rules")
		await button("match_draw_60")
		await button("match_peace_120")
		rules_controls(false, "Solo " + choice[0])
		check(app.room.draw_interval == 60 and app.room.peace_until == 120 and app.room.custom_rules(),
			"Интервал и защита независимы")
		await capture_frame("room_rules_solo_" + str(choice[0]))
		await button("match_rules")
		check(not app.room.rules_open and app.room.custom_rules() and active("difficulty_easy"),
			"Повторное нажатие возвращает к настройкам соло")
		await button("match_rules")
		await button("match_reset")
		check(app.options.gentle_bots and not app.room.custom_rules(), "Сброс не меняет сложность соло")
		await key(KEY_ESCAPE)
	app.options.language = "ru"
	app.options.ui = 80
	app.options.text = 100
	app.apply_options()
	await frame()
	await button("difficulty_normal")
	check(not app.options.gentle_bots and persisted(), "Обычная сложность сохранена в профиле")
	app.options.gentle_bots = true
	app.load_options()
	check(not app.options.gentle_bots and not app.demo.match_game.planner.gentle,
		"Повторная загрузка возвращает обычный уровень, демо остаётся отдельным")
	await key(KEY_ESCAPE)


func open_setup() -> bool:
	await button("online")
	if not server_list():
		return false
	await button("server_create")
	return check(
		app.page == "network" and active("host") and not active("join_page")
		and not app.directory.online and not active("difficulty_easy") and not active("difficulty_normal"),
		"Создание локальной комнаты без подключения к каталогу"
	)


func roster(scale: int, people: int, bots: int) -> bool:
	var r = app.room
	return check(
		(
			app.page == "network"
			and app.net.mode == 0
			and r.online
			and not app.running
			and r.size_scale == scale
			and r.players == people
			and r.bots == bots
			and r.capitals.size() == people + bots
			and active("host")
		),
		(
			"Размер ×%d, игроков %d, ботов %d. На экране ×%d, %d + %d"
			% [scale, people, bots, r.size_scale, r.players, r.bots]
		)
	)


func disabled(id: String):
	# Disabled controls are drawn as "block". Click the centre recorded while enabled.
	var p: Vector2 = steppers[id]
	if not check(not active(id) and app.hit(p) == "block", "Недоступна кнопка " + id):
		return
	var previous := [app.room.players, app.room.bots]
	await click(p)
	check(
		previous == [app.room.players, app.room.bots] and app.page == "network",
		"Щелчок на пределе не меняет состав"
	)


func change(id: String, count: int):
	for i in count:
		if not active(id):
			check(false, "Недоступна ожидаемая кнопка " + id)
			return
		await button(id)


func limits() -> bool:
	if not await open_setup() or not roster(9, 2, 2):
		return false
	await host_rules()
	await button("players_more")
	for entry in app.buttons:
		if entry[1] in ["players_less", "players_more", "bots_less", "bots_more"]:
			steppers[entry[1]] = entry[0].get_center()
	if not check(steppers.size() == 4, "Доступны все четыре кнопки изменения состава"):
		return false
	await button("players_less")
	await change("bots_less", 2)
	await disabled("players_less")
	await disabled("bots_less")
	if not roster(9, 2, 0):
		return false
	await change("players_more", 14)
	if not roster(9, 16, 0):
		return false
	var starts: Array = app.room.capitals.duplicate()
	await disabled("players_more")
	await disabled("bots_more")
	await button("world_size_1")
	if not roster(1, 4, 0):
		return false
	await disabled("players_more")
	await disabled("bots_more")
	await button("world_size_9")
	return roster(9, 16, 0) and check(
		starts == app.room.capitals, "Восстановлены 16 стартовых позиций"
	)


func choose_map(kind: String, apply: bool = true) -> bool:
	var room = app.room
	var size_before: int = room.size_scale
	var previous: String = room.kind
	await button("atlas")
	if not check(app.page == "atlas" and not active("play_map"), "Атлас открыт в сетевом режиме"):
		return false
	await button("map_" + kind)
	var preview: Array = app.atlas.capitals.duplicate()
	check(
		(
			app.atlas.kind == kind
			and app.atlas.size_scale == size_before
			and app.atlas.spots.size() == {1: 21, 3: 61, 6: 241, 9: 541}[size_before]
			and room.kind == previous
		),
		"Предпросмотр %s сохраняет размер и не меняет выбранный мир" % kind
	)
	if apply:
		await button("use_map")
	else:
		await key(KEY_ESCAPE)
	return check(
		(
			app.page == "network"
			and room.size_scale == size_before
			and room.online
			and room.kind == (kind if apply else previous)
			and (not apply or room.capitals == preview)
		),
		"После выхода из атласа выбрана карта «%s»" % room.map_title()
	)


func generated_map():
	await button("atlas")
	await button("den_plus")
	await button("new_seed")
	var atlas = app.atlas
	var seed_before: int = atlas.world_seed
	var tiles: PackedByteArray = atlas.canvas.tiles.duplicate()
	await button("use_map")
	await button("atlas")
	check(
		atlas.density == 60 and atlas.world_seed == seed_before and atlas.canvas.tiles == tiles,
		"При повторном открытии атласа сохранены зерно и доля суши"
	)
	await button("map_random")
	check(
		atlas.density == 60 and atlas.world_seed == seed_before and atlas.canvas.tiles == tiles,
		(
			"Повторный клик на «Материки» сохраняет зерно %d → %d, суша 60 → %d"
			% [seed_before, atlas.world_seed, atlas.density]
		)
	)
	await key(KEY_ESCAPE)
	check(
		app.room.tiles == tiles and app.room.seed_value == seed_before and app.room.density == 60,
		"Отмена сохранила исходный рельеф лобби"
	)


func mixed() -> bool:
	await change("players_less", 13)
	await change("bots_more", 13)
	if not roster(9, 3, 13):
		return false
	await disabled("players_more")
	await disabled("bots_more")
	for pair in [[1, 1], [3, 9], [6, 13], [9, 13]]:
		await button("world_size_" + str(pair[0]))
		if not roster(pair[0], 3, pair[1]):
			return false
	return true


func map_changes() -> bool:
	await generated_map()
	if not await choose_map("classic") or not roster(9, 3, 13):
		return false
	await button("world_size_3")
	if not await choose_map("world") or not roster(3, 3, 9):
		return false
	await button("world_size_9")
	if not roster(9, 3, 13) or not await choose_map("classic", false):
		return false
	await button("world_size_1")
	await button("bots_less")
	await button("world_size_9")
	if not roster(9, 3, 0):
		return false
	await change("bots_more", 5)
	return await _check_join_round_trip()


func _check_join_round_trip() -> bool:
	await key(KEY_ESCAPE)
	if not server_list():
		return false
	await button("join_page")
	check(app.page == "join" and app.net.mode == 0, "Страница ввода адреса без подключения")
	await key(KEY_ESCAPE)
	if not server_list():
		return false
	await button("server_create")
	return roster(9, 3, 5)


func resume_then_change(old_world) -> bool:
	if not check(active("play_solo"), "Неизменённый мир можно запустить сразу"):
		return false
	var first_worker = app.room.worker
	await button("play_solo")
	if not check(
		app.page == "loading" and first_worker != null and app.room.worker == first_worker,
		"Продолжена та же загрузка без повторной генерации"
	):
		return false
	await button("esc")
	await button("bots_more")
	check(app.room.solo_bots == 9 and app.page == "setup", "После второй отмены изменён состав")
	if app.room.worker != null:
		check(not active("play_solo"), "Для другого состава кнопка ждёт завершения отмены")
	var since := Time.get_ticks_msec()
	while not active("play_solo") and Time.get_ticks_msec() - since < 30000:
		await process_frame
	return check(
		(
			active("play_solo") and app.page == "setup"
			and app.game.map_data == old_world and not app.running
		),
		(
			"Для другого состава запуск доступен через %d мс, отменённый мир не запустился"
			% (Time.get_ticks_msec() - since)
		)
	)


func cancel_and_restart():
	var old_world = app.game.map_data
	await key(KEY_ESCAPE)
	if not server_list():
		return
	await button("esc")
	await button("solo")
	if not check(
		app.page == "setup" and app.room.solo_bots == 7 and app.room.kind == "world",
		"Состав одиночной игры хранится отдельно, карта сохранена"
	):
		return
	check(not app.options.gentle_bots and app.room.easy_online and not app.room.custom_rules(),
		"Сетевая сложность сохранена и не учитывается в соло")
	await button("difficulty_easy")
	check(app.options.gentle_bots and persisted(), "Лёгкая сложность сохранена")
	await button("bots_more")
	var starts: Array = app.room.capitals.duplicate()
	await button("play_solo")
	if not check(app.page == "loading" and not app.running, "Показана загрузка"):
		return
	await key(KEY_ESCAPE)
	if not check(
		(
			app.page == "setup"
			and not app.running
			and app.room.capitals == starts
			and app.room.solo_bots == 8
			and app.room.kind == "world"
			and app.room.size_scale == 9
		),
		"Esc отменяет загрузку без потери карты и состава"
	):
		return
	if not await resume_then_change(old_world):
		return
	await _restart_from_title()


func _restart_from_title():
	var starts: Array = app.room.capitals.duplicate()
	await key(KEY_ESCAPE)
	if not await open_setup() or not roster(9, 3, 5):
		return
	await button("esc")
	if not server_list():
		return
	await key(KEY_ESCAPE)
	await button("solo")
	controls_fit("Solo map")
	check(not active("deploy_7") and not active("deploy_auto"), "Место выбирают после запуска")
	app.options.color = 6
	app.options.flag = "0109".repeat(120)
	await button("match_rules")
	await button("match_draw_60")
	await button("match_peace_120")
	if not await launch_match("play_solo"):
		return
	var world = app.game.map_data
	check(app.game.s.next == 45 and app.game.draw_interval == 60 and app.game.peace_until == 120,
		"Запуск с вкладки правил сохраняет первый выбор в 00:45")
	check(app.game.planner.gentle and not app.demo.match_game.planner.gentle,
		"При отмене загрузки уровень соло сохранён, демо не изменилось")
	check(app.game.s.colors[0] == 6 and app.game.s.colors[6] == 0, "Цвет игрока имеет приоритет перед ботом")
	check(app.game.s.flags[0] == app.options.flag.hex_decode(), "Нарисованный флаг в одиночной игре")
	check(
		(
			app.net.mode == 0
			and app.game.seats == 10
			and world.kind == "world"
			and world.scale == 9
			and world.capitals == starts
			and app.game.capital(0) == starts[0] and not app.net.placement.active
			and app.game.s.who[starts[0]] == 0
			and world == app.chosen_world
		),
		"Повторный запуск с девятью ботами и обновлёнными стартовыми позициями"
	)
	var original = app.game
	app.game.s.winner = app.me
	app.game.s.reason = "event.last_capital"
	await frame()
	if check(app.page == "result" and active("solo"), "Доступно «Играть ещё»"):
		await button("solo")
		check(app.game != original and app.game.map_data == world and app.game.planner.gentle,
			"Новая игра на прежней карте сохранила лёгких ботов")
		check(app.game.draw_interval == 60 and app.game.peace_until == 120, "Реванш сохраняет правила сессии")
		await key(KEY_ESCAPE)
		await button("leave")
		await button("home")
		check(app.game == app.demo.match_game and not app.game.planner.gentle, "В меню вернулась обычная демонстрация")
		await button("solo")
		await button("difficulty_normal")
		await button("world_size_1")
		await button("match_rules")
		await button("match_reset")
		await key(KEY_ESCAPE)
		if await launch_match("play_solo"):
			check(not app.game.planner.gentle and app.room.easy_online and app.game.draw_interval == 90
				and app.game.peace_until == 50, "Обычный соло-матч сохраняет отдельный сетевой выбор")


func run():
	if not isolate_profile():
		quit(1)
		return
	root.size = Vector2i(960, 540)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	if not app.get_script() or not app.get_script().can_instantiate():
		printerr("Не удалось запустить main.gd")
		failed += 1
		return finish()
	app.directory.configure("")
	await difficulty()
	if await limits() and await mixed() and await map_changes():
		await cancel_and_restart()
	finish()
