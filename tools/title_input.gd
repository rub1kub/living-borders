extends "first_input.gd"
## godot --headless --fixed-fps 10 --path prototype --script ../tools/title_input.gd -- --silent
## Fixed-rate frames let the four bots finish a real match without editing the clock or winner.
## Append --watch-cycle to stay in the spectator view until the next demonstration.


func spectating(page: String) -> bool:
	return app.page == page and not app.running and app.net.mode == app.net.SOLO


func live_title() -> bool:
	var g = app.game
	if not check(
		not app.buttons.any(func(b): return b[1] in ["sound", "toggle_sound", "watch", "watch_map"]),
		"На титуле нет кнопок звука и входа в наблюдение"
	):
		return false
	return check(
		(
			spectating("title")
			and g.map_data.classic
			and g.seats == 4
			and g.s.t > 0
			and g.s.winner < 0
			and app.sea.map_data == g.map_data
		),
		"В меню идёт отдельная партия четырёх ботов в Бухте, время %d с" % g.s.t
	)


func advances(game) -> bool:
	var before: int = game.s.t
	var until := Time.get_ticks_msec() + 5000
	while app.game == game and game.s.t == before and Time.get_ticks_msec() < until:
		await process_frame
	return check(app.game == game and game.s.t > before, "Часы демонстрации идут")


func wheel_up(point: Vector2):
	var pos = root.get_final_transform() * app.get_global_transform_with_canvas() * point
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_UP
		event.pressed = pressed
		event.position = pos
		event.global_position = pos
		Input.parse_input_event(event)
		await frame()


func inspect_town(game):
	var area := Rect2(Vector2.ZERO, app.size).grow(-72)
	for id in game.map_data.capitals:
		var p: Vector2 = app.sea.screen(game.map_data.sites[id])
		if game.s.who[id] < 0 or not area.has_point(p) or app.hit(p) != "":
			continue
		await click(p)
		check(spectating("watch") and app.demo.site == id, "Открыта карточка города %d" % id)
		return
	check(false, "Для осмотра доступен хотя бы один обитаемый город")


func enter_by_map(game) -> bool:
	var point: Vector2 = app.size * Vector2(.77, .48)
	if not check(app.hit(point) == "watch_map", "Карта справа остаётся интерактивной"):
		return false
	await click(point)
	return check(spectating("watch") and app.game == game, "Клик на карте открывает ту же партию")


func watch_controls(game) -> bool:
	if not await enter_by_map(game):
		return false
	await button("watch_pause")
	var frozen: Dictionary = game.s.duplicate(true)
	await create_timer(1.5).timeout
	check(game.s.t == frozen.t, "Пауза замораживает игровые часы")
	var center: Vector2 = app.size * .5
	await wheel_up(center)
	check(app.sea.zoom > 1., "Колесо приближает карту зрителя")
	var origin: Vector2 = app.sea.focus
	await drag_path(PackedVector2Array([center, center + Vector2(75, -10), center + Vector2(120, 27)]))
	check(
		spectating("watch") and app.sea.focus != origin and not app.quote and not app.line_points,
		"Мышь перемещает камеру зрителя без рисования захватов"
	)
	await button("watch_fit")
	check(app.sea.zoom == 1., "Кнопка обзора возвращает всю Бухту")
	await wheel_up(center)
	await inspect_town(game)
	check(
		game.s == frozen and app.quote.is_empty() and app.line_points.is_empty(),
		"Осмотр города на паузе не меняет ход партии и не отдаёт приказов"
	)
	await key(KEY_ESCAPE)
	if not check(
		spectating("title") and app.game == game and app.sea.zoom == 1. and game.s.t >= frozen.t,
		"Один Esc из карточки возвращает меню и сбрасывает масштаб без перезапуска"
	):
		return false
	return await advances(game)


func watch_map(game) -> bool:
	if not await enter_by_map(game):
		return false
	var start: int = game.s.t
	await create_timer(3.).timeout
	var initial: int = game.s.t - start
	await button("watch_speed")
	start = game.s.t
	await create_timer(3.).timeout
	var changed: int = game.s.t - start
	check(
		initial > 0 and changed > 0 and initial != changed,
		"Скорость меняет ход часов за три секунды с %d до %d" % [initial, changed]
	)
	await button("watch_back")
	if not check(spectating("title") and app.game == game, "Возврат кнопкой продолжает ту же партию"):
		return false
	var city: int = game.capital(1)
	await click(app.sea.screen(game.map_data.sites[city]))
	if not check(
		spectating("watch") and app.demo.site == city and app.sea.zoom > 1.,
		"Прямой щелчок по столице в главном меню сразу показывает её карточку"
	):
		return false
	await button("watch_close")
	check(app.demo.site < 0 and spectating("watch"), "Крестик закрывает только карточку города")
	await button("watch_back")
	return check(
		spectating("title") and app.game == game and app.sea.zoom == 1., "Меню восстановило обзор Бухты"
	)


func automatic_restart(game) -> bool:
	var page := "title"
	if OS.get_cmdline_user_args().has("--watch-cycle"):
		if not await enter_by_map(game):
			return false
		await button("watch_speed")
		await button("watch_speed")
		page = "watch"
	var until := Time.get_ticks_msec() + (90000 if "--fixed-fps" in OS.get_cmdline_args() else 900000)
	while app.game == game and spectating(page) and game.s.winner < 0:
		if Time.get_ticks_msec() >= until:
			break
		await process_frame
	if not check(
		game.s.winner >= 0 and spectating(page),
		"Бот %d победил на %d с без экрана результатов" % [game.s.winner, game.s.t]
	):
		return false
	check(game.s.f.all(func(p): return p.cards.max() > 0), "Все четыре страны сами выбирали карточки")
	var victory_time: float = app.time
	while app.game == game and spectating(page) and app.time - victory_time < 15.:
		await process_frame
	if not check(
		app.game != game and spectating(page),
		"Следующая демонстрация началась сама через %.1f с" % (app.time - victory_time)
	):
		return false
	if page == "watch":
		await button("watch_back")
	return await advances(app.game) and live_title()


func initial_resources(p) -> bool:
	return p.g == 9 and p.w == 9 and p.u == 3 and p.hand.is_empty() and p.cards.max() == 0


func new_match() -> bool:
	var preview = app.game
	if not await start_classic():
		return false
	await key(KEY_SPACE)
	var state = app.game.s
	return check(
		(
			app.game != preview
			and not is_same(state, preview.s)
			and app.paused
			and app.running
			and app.net.mode == app.net.SOLO
			and app.speed == 1
			and state.t <= 1
			and state.deal == 0
			and state.next == app.game.FIRST
			and state.winner == -1
			and state.jobs.is_empty()
			and state.claims.is_empty()
			and state.log.is_empty()
			and state.who.count(-1) == 17
			and state.build.max() == 0
			and state.f.all(initial_resources)
		),
		"Новая партия в Бухте начинается с чистыми владениями, запасами и колодой"
	)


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
	var game = app.game
	if not live_title() or not await advances(game):
		return finish()
	if not await watch_controls(game) or not await watch_map(game):
		return finish()
	if not await automatic_restart(game):
		return finish()
	if await new_match():
		await button("menu")
		check(
			app.page == "pause" and not app.buttons.any(func(b): return b[1] in ["sound", "toggle_sound"]),
			"В меню паузы нет отдельной кнопки звука"
		)
		await button("leave")
		await button("home")
		if live_title():
			await advances(app.game)
	finish()
