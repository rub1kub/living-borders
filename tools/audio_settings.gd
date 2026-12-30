extends "first_input.gd"
## godot --headless --path prototype --script ../tools/audio_settings.gd -- --silent


func control(id: String) -> Rect2:
	for entry in app.buttons:
		if entry[1] == id:
			return entry[0]
	return Rect2()


func adjust(channel: String, step: int):
	var track := control("level_" + channel)
	if not check(track.has_area(), "Доступен регулятор " + channel):
		return
	var y := track.get_center().y
	var left := Vector2(track.position.x + 2, y)
	var right := Vector2(track.end.x - 2, y)
	await click(left)
	check(
		app.options[channel] == 0 and not control("less_" + channel).has_area(),
		"Нулевая громкость " + channel
	)
	await button("more_" + channel)
	check(app.options[channel] == step, "Точный шаг " + channel)
	await click(track.get_center())
	check(app.options[channel] == 50, "Щелчок в середине " + channel)
	await drag_path(PackedVector2Array([left, track.get_center(), right + Vector2(10, 32)]))
	check(
		app.options[channel] == 100 and not control("more_" + channel).has_area(),
		"Перетаскивание за край " + channel
	)
	await drag_path(PackedVector2Array([right, track.get_center(), left]))
	check(app.options[channel] == 0 and persisted(), "Сохранение нуля " + channel)


func touch_level():
	var track := control("level_music")
	var transform = root.get_final_transform() * app.get_global_transform_with_canvas()
	var touch := InputEventScreenTouch.new()
	touch.position = transform * track.get_center()
	touch.pressed = true
	Input.parse_input_event(touch)
	await frame()
	var swipe := InputEventScreenDrag.new()
	swipe.position = transform * Vector2(track.end.x - 2, track.get_center().y)
	Input.parse_input_event(swipe)
	await frame()
	check(app.options.music == 0, "Перетаскивание не записывает промежуточные уровни")
	var release := InputEventScreenTouch.new()
	release.position = swipe.position
	release.pressed = false
	Input.parse_input_event(release)
	await frame()
	check(app.options.music == 100 and persisted(), "Уровень музыки сохраняется при отпускании пальца")
	await create_timer(.55).timeout


func run():
	if not isolate_profile():
		quit(1)
		return
	root.size = Vector2i(960, 540)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	var defaults: Dictionary = app.options.duplicate()
	await button("settings")
	check(not control("toggle_sound").has_area(), "Звук вынесен в отдельную вкладку")
	await button("toggle_floaters")
	check(not app.options.floaters and persisted(), "Всплывающие доходы можно отключить")
	await button("settings_audio")
	controls_fit("Звук")
	check(app.options.spaced_music, "Длинные паузы по умолчанию")
	await button("toggle_spaced_music")
	check(not app.options.spaced_music and persisted(), "Частота музыки сохраняется")
	await capture_frame("spaced_music")
	await button("toggle_sound")
	check(not app.options.sound and persisted(), "Общее отключение звука")
	for k in ["volume", "effects", "music", "ambience"]:
		await adjust(k, 10 if k == "volume" else 5)
	await button("toggle_sound")
	check(app.options.sound and app.options.music == 0, "Общий выключатель сохраняет уровни")
	await touch_level()
	await button("language")
	controls_fit("Audio")
	await button("settings_game")
	check(not app.options.floaters and control("more_ui").has_area(), "Возврат к игровым настройкам")
	await button("settings_audio")
	await button("reset_options")
	check(defaults == app.options and persisted(), "Сброс возвращает исходные настройки всех вкладок")
	await key(KEY_ESCAPE)
	await button("settings")
	check(app.page == "settings" and control("more_ui").has_area(), "По умолчанию открывается игра")
	await key(KEY_ESCAPE)
	if await start_classic():
		await button("menu")
		await button("settings")
		await button("settings_audio")
		controls_fit("Звук в паузе")
		await click(control("level_effects").get_center())
		check(app.paused and app.options.effects == 50, "Настройка эффектов без снятия паузы")
		await key(KEY_ESCAPE)
		check(app.page == "pause" and app.paused, "Настройки возвращают в меню паузы")
	finish()
