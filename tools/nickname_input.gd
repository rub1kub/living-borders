extends "first_input.gd"
## godot --headless --path prototype --script ../tools/nickname_input.gd -- --silent


func type_name(value: String):
	for i in value.length():
		for pressed in [true, false]:
			var event := InputEventKey.new()
			event.unicode = value.unicode_at(i)
			event.keycode = event.unicode
			event.physical_keycode = event.unicode
			event.pressed = pressed
			Input.parse_input_event(event)
		await process_frame
	await frame()


func run():
	if not isolate_profile():
		quit(1)
		return
	root.size = Vector2i(960, 540)
	var scene: PackedScene = load("res://main.tscn")
	app = scene.instantiate()
	root.add_child(app)
	await frame()
	app.directory.configure("")
	var field: LineEdit = app.profile.field
	check(not field.visible, "Название страны скрыто в главном меню")
	await button("online")
	check(app.page == "servers" and not field.visible, "Имя не перекрывает список серверов")
	await button("server_create")
	check(
		app.page == "network" and field.visible and not field.placeholder_text.is_empty(),
		"В комнате можно ввести ник"
	)
	await click(field.get_rect().get_center())
	if not check(field.has_focus(), "Клик открывает редактор ника"):
		return finish()
	await type_name(" Ёж 42 ")
	check(field.text == " Ёж 42 " and field.has_focus(), "Кириллица и цифры остаются при перерисовке")
	await key(KEY_ENTER)
	check(app.nickname == "Ёж 42" and persisted(), "Enter сохраняет название без пробелов по краям")
	await key(KEY_ESCAPE)
	check(app.page == "servers" and not field.visible, "Выход из создания комнаты скрывает редактор")
	await button("join_page")
	check(
		app.page == "join" and app.addr.has_focus() and field.visible and field.text == "Ёж 42",
		"При подключении фокус на адресе, ник перенесён из создания комнаты"
	)
	await key(KEY_TAB)
	if not check(field.has_focus(), "Tab переводит фокус на ник"):
		return finish()
	await type_name("Evergreen")
	await key(KEY_TAB)
	check(app.addr.has_focus() and app.nickname == "Evergreen", "Ник редактируется до подключения")
	await key(KEY_ESCAPE)
	check(
		app.page == "servers" and not field.visible and not app.addr.visible and not app.addr.has_focus(),
		"При возврате к списку скрыты оба поля"
	)
	await button("server_create")
	check(app.page == "network" and field.text == "Evergreen", "Сохраняется при возврате в комнату")
	await button("atlas")
	check(not field.visible, "Имя не перекрывает атлас")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	await button("esc")
	await button("solo")
	check(field.visible and field.text == "Evergreen", "Один ник для сетевой и одиночной игры")
	await button("world_size_1")
	await click(field.get_rect().get_center())
	await type_name("Север 12345678901")
	check(field.text == "Север 1234567890", "Ограничение в 16 символов")
	if not await launch_match("play_solo"):
		return finish()
	check(not field.visible and not field.has_focus(), "В матче редактор скрыт и без фокуса")
	check(
		app.game.country(app.me) == "Север 1234567890" and persisted(),
		"Запуск сразу после ввода применяет весь ник"
	)
	await key(KEY_ESCAPE)
	check(app.page == "pause", "Горячие клавиши игры работают")
	app.queue_free()
	await frame()
	app = scene.instantiate()
	root.add_child(app)
	await frame()
	await button("solo")
	check(app.profile.field.text == "Север 1234567890", "Ник сохранился после перезапуска")
	finish()
