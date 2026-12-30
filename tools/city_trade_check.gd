extends "first_input.gd"
## godot --headless --path prototype --script ../tools/city_trade_check.gd -- --silent
## For offscreen GPU captures, omit --headless and set CITY_TRADE_FRAMES to a private folder.
const Game = preload("res://game.gd")
const SIZE := Vector2i(960, 540)
var home: int


func control(id: String) -> Rect2:
	for entry in app.buttons:
		if entry[1] == id and app.hit(entry[0].get_center()) == id:
			return entry[0]
	return Rect2()


func refresh():
	app.queue_redraw()
	await frame()


func capture(label: String):
	var folder := OS.get_environment("CITY_TRADE_FRAMES")
	if DisplayServer.get_name() == "headless" or not folder:
		return
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	check(shot.get_size() == SIZE and shot.save_png(folder.path_join(label + ".png")) == OK, label)


func choose(id: String):
	var b := control(id)
	if check(b.has_area(), "Доступна кнопка " + id):
		check(app.inspector.handle(app, app.hit(b.get_center())), "Обработан выбор " + id)
		await refresh()


func layout_cases():
	var g = app.game
	var offer: Dictionary = g.rate(app.me, home, Game.BUILD, 1)
	var initial: Dictionary = g.s.duplicate(true)
	for language in ["ru", "en"]:
		for ui in [65, 110]:
			for font in [90, 115]:
				var label := "%s_%d_%d" % [language, ui, font]
				app.options.language = language
				app.options.ui = ui
				app.options.text = font
				app.apply_options()
				await refresh()
				var bounds: Rect2 = app.inspector._panel(app)
				var panel: Rect2 = app.inspector.box(bounds)
				var close: Rect2 = app.inspector.box(Rect2(
					bounds.get_center().x + 360, bounds.position.y + 10, 44, 40
				))
				check(bounds.size == Vector2(832, 166) and Rect2(Vector2.ZERO, app.size).encloses(panel)
					and panel.end.y < app.builder.shelf_top(app), "Положение панели " + label)
				check(control("close").is_equal_approx(close) and control("relocate_home").has_area(),
					"Закрытие и перенос столицы " + label)
				check(app.inspector._price(offer) == app.L.t("city_trade.price") % [offer.w, offer.time],
					"Цена и срок из игры " + label)
				var choices: Array[Rect2] = []
				for action in ["build1", "build2", "build3"]:
					check(panel.encloses(control(action)) and control(action).has_area(), action + " " + label)
					choices.append(control(action))
				await capture(label + "_city")
				await choose("build1")
				check(control("specialize_1").has_area() and control("close").is_equal_approx(close)
					and not control("build1").has_area(), "Подтверждение " + label)
				check(app.hotkeys._target(app, "specialize_", true) == "specialize_1",
					"Горячей клавише доступно только подтверждение " + label)
				for b in choices:
					check(not b.intersects(control("specialize_1")), "Двойное нажатие безопасно " + label)
				await capture(label + "_confirm")
				if font == 90:
					await choose("specialize_back")
				else:
					check(app.inspector.handle(app, "esc"), "Esc возвращает к вариантам")
					await refresh()
				check(g.s == initial and app.selected == home and control("build1").has_area()
					and not app.hotkeys._target(app, "specialize_", true) and not app.inspector.handle(app, "esc"),
					"Просмотр и возврат без расходов " + label)


func transactions():
	var g = app.game
	var p: Dictionary = g.s.f[app.me]
	var v: Dictionary = g.s.villages[home]
	var price: Dictionary = g.rate(app.me, home, Game.BUILD, 2)
	var budget: int = p.w
	await choose("build3")
	check(not app.inspector.handle(app, "close"), "Крестик передаёт закрытие общей панели")
	app.inspector.handle(app, "specialize_3")
	check(not g.s.jobs and p.w == budget, "Закрытый заказ недействителен")
	app.inspector.handle(app, "specialize_1")
	app.inspector.handle(app, "build2")
	app.inspector.handle(app, "specialize_2")
	check(not g.s.jobs and p.w == budget, "До показа подтверждения приказ невозможен")
	await refresh()
	app.inspector.handle(app, "specialize_1")
	p.w = price.w - 1
	app.inspector.handle(app, "specialize_2")
	await refresh()
	check(not g.s.jobs and not control("specialize_2").has_area()
		and not app.hotkeys._target(app, "specialize_", true), "Повторная проверка бюджета")
	await capture("shortfall")
	await choose("specialize_back")
	check(not control("build1").has_area(), "При нехватке ресурсов показаны только цены")
	p.w = budget
	await refresh()
	await choose("build2")
	v.saved = Game.Hearth.STAGE_DELIVERIES[1]
	v.auto_build = Game.Works.FORT
	g.s.build[home] = v.auto_build
	app.inspector.handle(app, "specialize_2")
	await refresh()
	check(not g.s.jobs and p.w == budget and not control("build3").has_area()
		and control("build2").has_area(), "Жители выбрали оборону, старое подтверждение сброшено")
	await capture("residents_defense")
	v.auto_build = Game.Works.MILL
	g.s.build[home] = v.auto_build
	await refresh()
	await capture("residents_farming")
	await choose("build1")
	await capture("upgrade")
	await choose("specialize_back")
	await choose("build2")
	await capture("replace")
	await choose("specialize_2")
	app.inspector.handle(app, "specialize_2")
	var job: Dictionary = g.job_at(home)
	if not check(job.get("opt") == 2 and job.end == g.s.t + price.time
		and p.w == budget - price.w and g.s.jobs.size() == 1, "Один приказ по цене и сроку Game.rate"):
		return
	app.look_at_site(home)
	await refresh()
	check(not control("build1").has_area(), "Во время заказа нельзя сменить выбор")
	await capture("pending")
	for second in price.time:
		g.tick([])
	await refresh()
	check(g.s.build[home] == 2 and not v.auto_build and not control("build1").has_area()
		and g.rate(app.me, home, Game.BUILD, 1).err, "Ручная специализация окончательна")
	await capture("permanent")
	v.saved = Game.Hearth.STAGE_DELIVERIES[-1]
	await refresh()
	await capture("max_stage")


func disconnected():
	var g = app.game
	for i in g.s.who.size():
		if g.s.who[i] >= 0 or i == Game.BEACON or i in g.adj[home]:
			continue
		g.s.who[i] = app.me
		g.s.f[app.me].move = 1
		app.look_at_site(i)
		await refresh()
		check(not g._network(app.me).linked[i] and control("move").has_area(), "Перенос отрезанного города")
		await capture("cut_off")
		await choose("build1")
		app.selected = home
		app.inspector.handle(app, "specialize_1")
		check(not g.s.jobs, "При смене города подтверждение не переносится")
		app.look_at_site(i)
		await refresh()
		await choose("build3")
		g.s.who[i] = 1
		app.inspector.handle(app, "specialize_3")
		check(not g.job_at(i), "Захват города отменяет подтверждение")
		return
	check(false, "Нужен удалённый город")


func crossings():
	# A single cut separates the capital from 7, 8 and 13.
	# Test the whole district. Never suggest attacking an ally.
	app.game = Game.new(623)
	var g = app.game
	var supply = app.layers.supply
	app.sea.sync_plots(g)
	g.s.t = 61
	g.s.who[3] = 1
	for site in [7, 8, 13]:
		g.s.who[site] = 0
	app.look_at_site(7)
	await refresh()
	check(supply.cut == 3 and supply.restored(g, 0, 3) == 3 and supply.crossing(g, 0, 7) == 3,
		"Весь отрезанный район получает связь через один город")
	check(control("restore_3").has_area() and g.route(0, 3) == 0, "Доступен переход к месту разрыва")
	await capture("restore_link")
	var original: Dictionary = g.s.duplicate(true)
	await key(KEY_Z)
	check(app.selected == 3 and original == g.s and app.war_prompt < 0 and not g.at_war(0, 1), "Z показывает переход без войны и расходов")
	check(app.combat._stakes(app, 3, 0).contains("3"), "Подсказка перед походом учитывает снабжение")
	await capture("restore_target")
	app.look_at_site(7)
	await refresh()
	g.s.truce[g.edge(0, 1)] = 110
	app.inspector.handle(app, "restore_3")
	check(app.selected == 7 and supply.crossing(g, 0, 7) == -1, "Договор отменяет подсказку без смены города")
	await refresh()
	await choose("restore_-1")
	check(app.layers.mode == app.layers.SUPPLY and app.selected < 0, "Без прямой цели откроется карта снабжения")
	g.s.truce.clear()
	check(g.act(0, Game.TREATY, 1, g.treaties.WAR), "Объявлена война")
	await refresh()
	await capture("supply_layer")
	app.look_at_site(7)
	await refresh()
	var jobs: int = g.s.jobs.size()
	await click(control("restore_3").get_center())
	check(app.selected == 3 and g.s.jobs.size() == jobs, "Переход на вражеский город во время войны не отправляет войска")
	g.s.f[0].u = 8
	g.s.f[0].g = 20
	g.s.f[0].w = 20
	g.s.f[1].guard = false
	var order: bool = g.act(0, Game.ATTACK, 3, g.suggest_attack(0, 3))
	if check(order, "Начало настоящего похода на связующий город"):
		var end: int = g.job_at(3).end
		while g.s.t < end and g.s.winner < 0:
			g.tick([])
		supply.sync(g, 0)
		check(g.s.who[3] == 0 and supply.cut == 0 and g._network(0).linked[7] and
			g._network(0).linked[8] and g._network(0).linked[13], "После захвата восстановлены именно три города")
		app.look_at_site(7)
		await refresh()
		check(not control("restore_3").has_area() and control("march_choose").has_area(), "Путь восстановлен, доступны походы")
		await capture("after_link")
	# A single road can touch both banks and still restore each town once.
	g.s.who[3] = 1
	g.s.who[2] = 0
	check(supply.restored(g, 0, 3) == 0, "Есть другая дорога через город 2")
	g.s.who[2] = 1
	g.s.who[8] = 1
	check(supply.restored(g, 0, 2) == 1 and supply.crossing(g, 0, 13) < 0,
		"Не обещаем снабжение за захват одного из двух недостающих городов")

	# A fork around 8 connects three separate groups. The shortest path
	# to 7 alone runs through 2, already at war with us.
	g.s.who[3] = 0
	g.s.who[8] = 2
	g.s.who[9] = 0
	g.s.who[g.BEACON] = 2
	check(supply.restored(g, 0, 8) == 3 and supply.restored(g, 0, g.BEACON) == 0,
		"Одна победа вернёт три отдельные группы, Маяк путь не заменит")
	check(supply.crossing(g, 0, 7) == 2, "Без необходимости не открываем второй фронт")
	check(g.act(0, Game.TREATY, 2, g.treaties.WAR), "Вторая война")
	check(supply.crossing(g, 0, 7) == 8, "Из двух врагов подсказка выбирает дорогу к большему числу городов")
	check(app.combat._stakes(app, 8, 1) == app.L.t("combat.district"), "Вражеский поход не обещает восстановить наши дороги")
	for lang in ["en", "ru"]:
		app.L.select(lang)
		var form := "3 города" if lang == "ru" else "3 towns"
		check(app.combat._stakes(app, 8, 0).contains(form), "Количество возвращённых городов " + lang)


func run():
	var clean := OS.get_environment("TIDE_QA_USER").replace("\\", "/")
	var location := ProjectSettings.globalize_path("user://").replace("\\", "/")
	if "--silent" not in OS.get_cmdline_user_args() or (
		not (clean and location.begins_with(clean + "/")) and not isolate_profile()
	):
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = SIZE
	if DisplayServer.get_name() != "headless":
		root.position = Vector2i(-24000, -24000)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.directory.configure("")
	app.reset()
	app.running = true
	app.paused = true
	app.page = ""
	home = app.game.capital(app.me)
	app.game.s.f[app.me].w = 15
	app.look_at_site(home)
	await refresh()
	await layout_cases()
	app.options.language = "ru"
	app.apply_options()
	await refresh()
	await transactions()
	await disconnected()
	await crossings()
	finish()
