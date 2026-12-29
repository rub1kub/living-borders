extends RefCounted
## Menus draw directly over the living archipelago.
var app
var back_to = "title"
var leave_back = "pause"
var field_ready = false
var settings_back = "title"
const ADJUST = {
	"ui": ["Масштаб интерфейса", 65, 110, 5],
	"text": ["Размер текста", 90, 115, 5],
	"volume": ["Громкость", 0, 100, 10],
	"soft": ["Мягкость картинки", 0, 100, 5]
}
const SWITCH = {
	"names": "Названия на карте",
	"resources": "Ресурсы свободных земель",
	"hints": "Подсказки",
	"notices": "Сводки и события",
	"day": "Смена времени суток",
	"life": "Животные и птицы"
}


func _fog(a, b, left, right):
	var h = app.size.y
	var points = PackedVector2Array([Vector2(a, 0), Vector2(b, 0), Vector2(b, h), Vector2(a, h)])
	app.draw_polygon(points, PackedColorArray([left, right, right, left]))


func _emblem(x, y):
	for side in [-1, 1]:
		var a = Vector2(x + side * 50, y)
		var b = Vector2(x + side * 143, y)
		app.draw_line(a, b, app.LINE, 1)
		app.draw_line(a + Vector2(0, 5), a + Vector2(side * 51, 5), app.LINE, 1)
		app.diamond(b, 3, app.GOLD)
	app.icon("banner", x, y, 72)


func _text_button(x, y, w, key, caption):
	var r = Rect2(x - w / 2.0, y - 28, w, 56)
	var active = app.target(r, key)
	var c = app.GOLD if active else app.BONE
	if active:
		var dx = app.head.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x / 2 + 13
		for sign_x in [-1, 1]:
			app.diamond(Vector2(x + sign_x * dx, y), 4, c)
	app.center(x, y + 9, caption, 29, c, app.head, w - 20, 2)


func _audio_button(x, y):
	var on = app.audible
	var c = app.GOLD if app.target(Rect2(x - 83, y - 24, 166, 48), "sound") else app.LOW
	var v = Vector2(x - 64, y)
	app.draw_colored_polygon(
		PackedVector2Array(
			[
				v + Vector2(-9, -4),
				v + Vector2(-5, -4),
				v + Vector2(1, -9),
				v + Vector2(1, 9),
				v + Vector2(-5, 4),
				v + Vector2(-9, 4)
			]
		),
		c
	)
	if on:
		for radius in [7, 11]:
			app.draw_arc(v, radius, -.72, .72, 12, c, 1.65, true)
	else:
		for sign_y in [-1, 1]:
			app.draw_line(v + Vector2(5, 4 * sign_y), v + Vector2(13, -4 * sign_y), c, 1.7, true)
	app.text_at(x - 41, y + 6, "Звук вкл." if on else "Звук выкл.", 18, c, app.bold)


func _title():
	var x = round(clampf(app.size.x * .211, 272., 421.))
	var y = round(app.size.y * .50) - 23
	var edge = Color("081c24")
	_fog(0, x, edge, Color("091f29f7"))
	_fog(x, x + 170, Color("091f29f7"), Color("0b222cd8"))
	_fog(x + 170, x + 455, Color("0b222cd8"), Color("10263100"))
	_emblem(x, y - 226)
	app.center(x, y - 84, "Прилив", 111, Color("fff0c9"), app.head, 451, 4)
	app.bar(x, y - 46, 295)
	var first = Rect2(x - 170, y + 4, 340, 68)
	app.btn(first, "solo", "Начать игру", true, 25)
	for i in [-1, 1]:
		app.diamond(Vector2(x + i * 144, y + 38), 4, Color("8d5b26"))
	_text_button(x, y + 117, 330, "online", "Сетевая игра")
	_text_button(x, y + 174, 330, "rules", "Как играть")
	_text_button(x, y + 231, 330, "settings", "Настройки")
	var bottom = y + 313
	_audio_button(x - 87, bottom)
	app.diamond(Vector2(x + 6, bottom), 3, app.LINE)
	var c = app.GOLD if app.target(Rect2(x + 37, bottom - 24, 133, 48), "quit") else app.LOW
	app.center(x + 96, bottom + 6, "Выйти", 18, c, app.bold)


func _frame(w, h, title, sub = ""):
	var x = round(app.size.x * .5)
	var y = round((app.size.y - h) * .5)
	app.draw_rect(Rect2(Vector2.ZERO, app.size), Color("05141bb0"))
	var b = Rect2(x - w * .5, y, w, h)
	app.panel(b, Color("10252eff"), app.LINE, 12)
	app.stroke(b.grow(-6), Color("354747"), 8)
	app.center(x, y + 64, title, 43, app.BONE, app.head, w - 70)
	app.bar(x, y + 86, 238)
	if sub != "":
		app.center(x, y + 125, sub, 19, app.LOW, app.body, w - 64)
	return Vector2(x, y)


func _action(pos, key, caption, dy, focus = false, blocked = false):
	app.btn(Rect2(pos.x - 178, pos.y + dy, 356, 54), key, caption, focus, 20, blocked)


func _pause():
	var live = app.net.mode != 0
	var p = _frame(
		482, 514, "Меню" if live else "Пауза", "Сетевая партия продолжается" if live else "Время остановлено"
	)
	_action(p, "resume", "Продолжить", 154, true)
	_action(p, "rules", "Как играть", 222)
	_action(p, "settings", "Настройки", 290)
	_action(p, "leave", "Покинуть партию", 358)
	_audio_button(p.x + 11, p.y + 460)


func _settings():
	var width = 492
	var x = round(
		app.size.x - width - 30 if app.running else clampf(app.size.x * .211, 272., 421.) - width * .5
	)
	var y = round((app.size.y - 680) * .5)
	if not app.running:
		_fog(0, x + width, Color("081c24e0"), Color("081c2480"))
		_fog(x + width, x + width + 276, Color("081c2480"), Color("081c2400"))
	app.target(Rect2(Vector2.ZERO, app.size), "block")
	var b = Rect2(x, y, width, 680)
	app.panel(b, Color("10252efc"), app.LINE, 10)
	app.stroke(b.grow(-5), Color("354747"), 7)
	app.text_at(x + 30, y + 55, "Настройки", 37, app.BONE, app.head)
	app.btn(Rect2(x + width - 72, y + 18, 46, 42), "esc", "×", false, 23)
	app.draw_line(Vector2(x + 30, y + 79), Vector2(x + width - 30, y + 79), app.LINE, 1)
	var cy = y + 113
	for k in ADJUST:
		var row = ADJUST[k]
		var value = int(app.options[k])
		app.text_at(x + 30, cy + 7, row[0], 18, app.BONE, app.body, 0, 242)
		app.btn(Rect2(x + 279, cy - 21, 46, 42), "less_" + k, "−", false, 22, value <= row[1])
		app.center(x + 371, cy + 7, str(value) + "%", 19, app.GOLD, app.bold, 81)
		app.btn(Rect2(x + 417, cy - 21, 46, 42), "more_" + k, "+", false, 22, value >= row[2])
		cy += 50
	app.draw_line(Vector2(x + 30, y + 296), Vector2(x + width - 30, y + 296), app.LINE, 1)
	cy = y + 325
	for k in SWITCH:
		var on = app.options[k]
		var hover = app.target(Rect2(x + 23, cy - 22, width - 46, 44), "toggle_" + k)
		app.text_at(x + 30, cy + 7, SWITCH[k], 18, app.GOLD if hover else app.BONE, app.body, 0, 306)
		app.text_at(x + 395, cy + 6, "Вкл." if on else "Выкл.", 16, app.LOW, app.body, 2)
		var rim = app.GOLD if hover else app.LINE if on else Color("465f64")
		app.panel(Rect2(x + 408, cy - 12, 54, 24), Color("574a33") if on else app.DARK, rim, 4, false)
		app.draw_rect(Rect2(x + (436 if on else 412), cy - 8, 22, 16), app.GOLD if on else app.DIM)
		cy += 45
	app.draw_line(Vector2(x + 30, y + 578), Vector2(x + width - 30, y + 578), app.LINE, 1)
	app.btn(Rect2(x + 29, y + 602, 202, 49), "reset_options", "Сбросить", false, 18)
	app.btn(Rect2(x + 243, y + 602, 220, 49), "esc", "Готово", true, 18)


func _help():
	var p = _frame(730, 686, "Как играть", "Приблизь посёлок и нажми на жителя, чтобы узнать, чем он занят.")
	var x = p.x - 302
	var y = p.y + 167
	var rows = [
		[
			"flag",
			"Нарисуй границу",
			"Зажми левую кнопку мыши и обведи землю у своей границы. Отпусти кнопку и подтверди захват."
		],
		[
			"food",
			"Основывай посёлки",
			"Чтобы основать посёлок, обведи знак ресурса. Поля дают еду, леса — дерево."
		],
		[
			"cards",
			"Собирай наборы",
			"Нажми C. Три разные карточки одной семьи дают бонус. Копии усиливают эффект."
		],
		[
			"guard",
			"Защищай столицу",
			"При нападении созови ополчение. Кто потерял столицу, выбывает. Последняя страна побеждает."
		],
		[
			"lamp",
			"Займи Маяк",
			(
				"С "
				+ app.fmt(app.game.OPEN)
				+ " удерживай остров "
				+ str(app.game.HOLD)
				+ " с и сохрани путь до столицы. С "
				+ app.fmt(app.game.CUMULATIVE)
				+ " время у Маяка накапливается."
			)
		]
	]
	for row in rows:
		app.icon(row[0], x + 4, y + 16, 42)
		app.text_at(x + 44, y, row[1], 22, app.GOLD, app.head)
		app.wrap_text(x + 44, y + 24, row[2], 556, 17, app.BONE, 21)
		y += 84
	app.center(
		p.x,
		p.y + 592,
		"Тяни карту правой или средней кнопкой мыши   ·   Колесо — масштаб",
		16,
		app.LOW,
		app.body,
		656
	)
	var pause_hint = "Пробел — пауза  ·  " if app.net.mode == 0 else ""
	app.center(
		p.x,
		p.y + 616,
		pause_hint + "Esc — назад  ·  F2 — интерфейс  ·  F11 — полный экран",
		16,
		app.LOW,
		app.body,
		656
	)
	app.btn(Rect2(p.x - 105, p.y + 630, 210, 39), "esc", "Назад", true, 18)


func _network():
	var p = _frame(536, 421, "Сетевая игра", "2–4 игрока по IP. Свободные места займут боты.")
	_action(p, "host", "Создать комнату", 166, true)
	_action(p, "join_page", "Подключиться по IP", 236)
	_action(p, "esc", "Назад", 330)


func _join():
	var p = _frame(530, 393, "Войти в комнату", "Введи IP-адрес ведущего")
	app.addr.position = p + Vector2(-178, 148)
	app.addr.size = Vector2(356, 52)
	if not field_ready:
		field_ready = true
		app.addr.text_submitted.connect(
			func(_t):
				if app.page == "join":
					handle("join_now")
		)
		var box = StyleBoxFlat.new()
		box.bg_color = app.DARK
		box.set_border_width_all(1)
		box.border_color = app.LINE
		app.addr.add_theme_stylebox_override("normal", box)
		var focus_box = box.duplicate()
		focus_box.border_color = app.GOLD
		app.addr.add_theme_stylebox_override("focus", focus_box)
	_action(p, "join_now", "Подключиться", 222, true)
	_action(p, "esc", "Назад", 296)


func _lobby():
	var host = app.net.mode == 1
	var p = _frame(554, 435, "Комната", app.net.status)
	if host:
		app.center(p.x, p.y + 170, "Сообщи свой IP друзьям. Порт UDP 28741.", 18, app.BONE)
		app.center(
			p.x, p.y + 201, "Ждём второго игрока" if app.net.humans < 2 else "Можно начинать", 18, app.GOLD
		)
		_action(p, "begin", "Начать партию", 247, true, app.net.humans < 2)
	else:
		app.icon("flag", p.x, p.y + 204, 55)
		app.center(p.x, p.y + 278, "Ведущий запустит партию", 20, app.BONE)
	_action(p, "esc", "Покинуть комнату", 330)


func _result():
	var s = app.game.s
	var victory = s.winner == app.me
	var name = "Победа" if victory else "Поражение"
	var sub = s.reason if victory else "Столица потеряна"
	if not victory and s.winner >= 0:
		sub = "Победитель — " + app.game.title(s.winner * 5)
	var p = _frame(526, 460, name, sub)
	app.icon("banner", p.x, p.y + 193, 62)
	app.center(p.x, p.y + 275, "Время партии   " + app.fmt(s.t), 20, app.BONE)
	if app.net.mode == 0:
		_action(p, "solo", "Сыграть ещё", 302, true)
	elif s.winner < 0:
		app.center(p.x, p.y + 341, "У других игроков партия продолжается.", 17, app.LOW)
	_action(
		p, "leave" if app.net.mode == 1 and s.winner < 0 else "home", "Главное меню", 376, app.net.mode != 0
	)


func _leave():
	var label = (
		"Все участники потеряют связь с комнатой."
		if app.net.mode == 1
		else "Вернуться в эту партию уже не получится."
	)
	var p = _frame(535, 325, "Покинуть партию?", label)
	_action(p, "esc", "Остаться", 161, true)
	_action(p, "home", "В главное меню", 231)


func draw():
	match app.page:
		"title":
			_title()
		"pause":
			_pause()
		"settings":
			_settings()
		"help":
			_help()
		"network":
			_network()
		"join":
			_join()
		"lobby":
			_lobby()
		"result":
			_result()
		"leave":
			_leave()


func handle(key: String):
	if app.page == "settings":
		if key == "esc":
			app.open_menu(settings_back)
		elif key == "reset_options":
			app.restore_options()
		elif key.begins_with("toggle_"):
			var k = key.trim_prefix("toggle_")
			if SWITCH.has(k):
				app.set_option(k, not app.options[k])
		elif key.begins_with("less_") or key.begins_with("more_"):
			var k = key.substr(5)
			if ADJUST.has(k):
				var row = ADJUST[k]
				var step = row[3] if key.begins_with("more_") else -row[3]
				app.set_option(k, clampi(int(app.options[k]) + step, row[1], row[2]))
		return
	match key:
		"solo":
			app.start_solo()
		"online":
			app.open_menu("network")
		"rules":
			back_to = app.page
			app.open_menu("help")
		"settings":
			settings_back = app.page
			app.open_menu("settings")
		"sound":
			app.set_option("sound", not app.audible)
		"resume":
			app.close_menu()
		"leave":
			leave_back = app.page
			app.open_menu("leave")
		"home":
			app.home()
		"quit":
			app.get_tree().quit()
		"join_page":
			app.open_menu("join")
			app.addr.call_deferred("grab_focus")
		"host", "join_now":
			app.net.leave()
			app.reset()
			var ok = app.net.host() if key == "host" else app.net.join(app.addr.text)
			if ok:
				app.open_menu("lobby")
			else:
				app.toast(app.net.status)
		"begin":
			app.net.start_game()
		"esc":
			match app.page:
				"pause":
					app.close_menu()
				"help":
					app.open_menu(back_to)
				"leave":
					app.open_menu(leave_back)
				"join":
					app.open_menu("network")
				"lobby":
					app.net.leave()
					app.open_menu("network")
				"network":
					app.home()
				"result":
					if app.net.mode == 1 and app.game.s.winner < 0:
						handle("leave")
					else:
						app.home()
