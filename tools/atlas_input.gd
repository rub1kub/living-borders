extends "first_input.gd"
## godot --headless --path prototype --script ../tools/atlas_input.gd -- --silent

const GRID := Vector2i(280, 160)
var saved_id := ""


func finish():
	# Only the single file generated in this run and its empty directory.
	var folder = DirAccess.open(profile)
	if folder != null and folder.dir_exists("worlds") and not folder.is_link("worlds"):
		if saved_id.length() == 32 and saved_id.is_valid_hex_number(false):
			var path = "worlds/" + saved_id + ".json"
			if folder.file_exists(path) and not folder.is_link(path):
				check(folder.remove(path) == OK, "Тестовая карта удалена")
		check(folder.remove("worlds") == OK, "Пустая папка тестовых карт удалена")
	folder = null
	super.finish()


func paint_stroke(area: Rect2, before: PackedByteArray) -> bool:
	var center := Vector2i(140, 80)
	var brush := 5 if before[center.y * GRID.x + center.x] != 5 else 2
	await button("brush_" + str(brush))
	var stroke := PackedVector2Array()
	for cell in [Vector2i(124, 68), center, Vector2i(156, 68)]:
		var uv = (Vector2(cell) + Vector2(0.5, 0.5)) / Vector2(GRID)
		stroke.append(area.position + uv * area.size)
	await drag_path(stroke)
	var after: PackedByteArray = app.atlas.canvas.tiles
	return check(
		(
			not app.atlas.painting
			and after != before
			and after[center.y * GRID.x + center.x] == brush
			and after[68 * GRID.x + 124] == brush
			and after[68 * GRID.x + 156] == brush
		),
		"Мазок кисти проходит через все три точки карты"
	)


func back_to_title() -> bool:
	await button("menu")
	await button("leave")
	await button("home")
	return check(app.page == "title" and not app.running, "Возврат в главное меню")


func default_match() -> bool:
	var previous = app.game.map_data
	var room = app.room
	if not check(
		(
			room.kind == "random"
			and room.size_scale == 9
			and room.solo_bots == 7
			and room.spots.size() == 541
			and room.capitals.size() == 8
			and app.chosen_world == previous
			and app.atlas.chosen_name() == "Материки"
		),
		"По умолчанию выбраны «Материки» с 540 поселениями и семью ботами"
	):
		return false
	await button("solo")
	if not check(app.page == "setup" and not app.running, "Открыта подготовка одиночной игры"):
		return false
	if not await launch_match("play_solo"):
		return false
	var world = app.game.map_data
	if not check(
		(
			world != previous
			and world == app.chosen_world
			and world == app.sea.map_data
			and world.kind == "random"
			and world.scale == 9
			and world.sites.size() == 541
			and world.capitals == room.capitals
			and app.game.seats == 8
		),
		"По умолчанию стартует матч на 540 поселений с восемью странами"
	):
		return false
	return await back_to_title()


func setup_continents() -> bool:
	var previous = app.game.map_data
	var room = app.room
	await button("solo")
	if not check(app.page == "setup" and not app.running, "Повторно открыта подготовка матча"):
		return false
	await button("bots_less")
	check(room.solo_bots == 6 and room.capitals.size() == 7, "Убран один бот и его столица")
	await button("bots_more")
	check(room.solo_bots == 7 and room.capitals.size() == 8, "Бот и его столица возвращены")
	var towns := {1: 20, 3: 60, 6: 240, 9: 540}
	for scale in [6, 9, 1, 3]:
		await button("world_size_" + str(scale))
		if not check(
			(
				room.size_scale == scale
				and room.spots.size() == towns[scale] + 1
				and app.game.map_data == previous
				and app.chosen_world == previous
				and app.page == "setup"
				and not app.running
			),
			"Предпросмотр на %d поселений сохраняет прежний фон" % towns[scale]
		):
			return false
	if not check(
		room.solo_bots == 7 and room.capitals.size() == 8, "После малой карты вернулся выбранный состав"
	):
		return false
	for _j in 4:
		await button("bots_less")
	if not check(room.solo_bots == 3 and room.capitals.size() == 4, "Выбраны три бота для проверки границ"):
		return false
	return await launch_match("play_solo")


func claim_on_continents() -> bool:
	if not await setup_continents():
		return false
	await button("pause")
	var state = app.game.s
	var grid = app.game.frontier.grid
	if not check(
		(
			app.running
			and app.paused
			and app.atlas.chosen_name() == "Материки"
			and app.game.map_data == app.chosen_world
			and app.game.map_data.sites.size() == 61
			and app.game.seats == 4
			and app.game.capital(app.me) == 0
			and grid.W == 840
			and grid.H == 480
			and state.land.size() == 840 * 480
		),
		"Матч на «Материках» с 60 поселениями и сеткой владений 840 × 480"
	):
		return false
	# A step-shaped outline straddles the eastern edge of the capital.
	# Its corners fall between cell centres, including inside a 3 × 3 terrain tile.
	var capital: Vector2 = app.game.map_data.sites[0]
	var outline := PackedVector2Array(
		[
			Vector2(43.5, -10.5),
			Vector2(64.5, -10.5),
			Vector2(64.5, 1.5),
			Vector2(76.5, 1.5),
			Vector2(76.5, 13.5),
			Vector2(43.5, 13.5)
		]
	)
	var stroke := PackedVector2Array()
	for point in outline:
		stroke.append(app.sea.screen(capital + point))
	stroke.append(stroke[0])
	var expected: PackedByteArray = state.land.duplicate()
	var gained := 0
	var origin := Vector2i(capital / 3.0)
	for y in range(-4, 6):
		for x in range(14, 27):
			var cell := origin + Vector2i(x, y)
			var idx := cell.y * 840 + cell.x
			if expected[idx] == 0 and Geometry2D.is_point_in_polygon(Vector2(x, y) * 3, outline):
				expected[idx] = app.me + 1
				gained += 1
	await drag_path(stroke)
	if not check(
		(
			gained == 56
			and app.claim_preview.size() == gained
			and app.quote.town == -1 and app.game.count(app.me) == 1
			and app.quote.err.is_empty()
		),
		"Контур без городов, ожидается 56 клеток, расчёт %d, выделено %d" % [gained, app.claim_preview.size()]
	):
		return false
	var end_time: int = state.t + app.quote.time
	await button("claim_ok")
	await button("speed")
	await button("speed")
	if not await wait_until(end_time):
		return false
	await button("pause")
	check(state.land == expected, "Изменились только клетки внутри контура — %d" % gained)
	# Two unowned neighbours in the same coarse tile straddle the outer edge.
	var inside := origin.y * 840 + origin.x + 21
	check(
		state.land[inside] == app.me + 1 and state.land[inside + 1] == 0,
		"Граница разделила один блок 3 × 3 на захваченную и свободную землю"
	)
	return await back_to_title()


func run():
	if not isolate_profile():
		quit(1)
		return
	root.size = Vector2i(1440, 840)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	if not app.get_script() or not app.get_script().can_instantiate():
		printerr("Не удалось запустить main.gd")
		failed += 1
		return finish()
	var atlas = app.atlas
	var worlds := profile.path_join("worlds")
	if not check(
		(
			ProjectSettings.globalize_path(app.PREFS) == profile.path_join("interface.cfg")
			and ProjectSettings.globalize_path(atlas.Store.DIR + "test.json") == worlds.path_join("test.json")
			and not DirAccess.dir_exists_absolute(worlds)
		),
		"Настройки и карты изолированы в новом профиле"
	):
		return finish()
	if not await default_match():
		return finish()
	if not await claim_on_continents():
		return finish()
	var original = app.game.map_data
	await button("atlas")
	if not check(app.page == "atlas" and atlas.saved.is_empty(), "Открыт атлас с титульного экрана"):
		return finish()
	await button("map_world")
	check(atlas.kind == "world" and atlas.spots.size() == 61, "Карта мира с расставленными поселениями")
	var earth: PackedByteArray = atlas.canvas.tiles.duplicate()
	await button("map_random")
	check(atlas.kind == "random" and earth != atlas.canvas.tiles, "Случайная карта отличается от карты мира")
	var previous_density: int = atlas.density
	var previous_seed: int = atlas.world_seed
	var initial: PackedByteArray = atlas.canvas.tiles.duplicate()
	await button("den_plus")
	check(
		(
			atlas.density == previous_density + 5
			and atlas.world_seed == previous_seed
			and atlas.canvas.tiles != initial
		),
		"Больше суши при прежнем зерне"
	)
	var denser: PackedByteArray = atlas.canvas.tiles.duplicate()
	await button("new_seed")
	var seed_used: int = atlas.world_seed
	var before: PackedByteArray = atlas.canvas.tiles.duplicate()
	check(seed_used != previous_seed and before != denser, "Сгенерирована новая карта")
	await button("edit")
	if not check(atlas.editing and atlas.canvas.tiles == before, "Редактор открыл выбранную карту"):
		return finish()
	if not await paint_stroke(atlas.map_rect, before):
		return finish()
	var edited: PackedByteArray = atlas.canvas.tiles.duplicate()
	await button("undo")
	check(atlas.canvas.tiles == before, "Отменён весь мазок")
	await button("redo")
	check(atlas.canvas.tiles == edited, "Мазок полностью восстановлен")
	await button("save")
	saved_id = atlas.selected_id
	if not check(
		(
			not atlas.editing
			and atlas.saved.size() == 1
			and atlas.saved[0].id == saved_id
			and FileAccess.file_exists(worlds.path_join(saved_id + ".json"))
		),
		"Карта сохранена отдельным файлом тестового профиля"
	):
		return finish()
	var map_name: String = atlas.label
	await button("ready")
	await button("map_world")
	check(atlas.canvas.tiles == earth and atlas.selected_id == "", "Предпросмотр сменился перед загрузкой")
	await button("mine")
	await button("file_" + saved_id)
	if not check(
		(
			atlas.choosing_saved
			and atlas.selected_id == saved_id
			and atlas.kind == "custom"
			and atlas.label == map_name
			and atlas.world_seed == seed_used
			and atlas.canvas.tiles == edited
		),
		"Из списка загружена та же карта со всеми 44 800 клетками"
	):
		return finish()
	var positions: Array = atlas.spots.duplicate()
	check(app.chosen_world == original, "До запуска партия сохраняет прежнюю карту")
	if not await launch_match("play_map"):
		return finish()
	if not check(app.running and app.page == "" and not atlas.field.visible, "Матч запущен, редактор закрыт"):
		return finish()
	var active = app.game.map_data
	check(
		(
			active != original
			and active.kind == "custom"
			and not active.classic
			and active.seed == seed_used
			and active.name == map_name
			and active.tiles == edited
			and active.sites == positions
			and positions.size() == 61
		),
		"В матче совпадают рельеф и стартовые позиции сохранённой карты"
	)
	check(
		app.chosen_world == active and app.sea.map_data == active,
		"Симуляция и отображение используют выбранный мир"
	)
	check(app.sea.world_size == Vector2(2520, 1440) and app.sea.zoom > 2., "Камера начинает партию у столицы")
	var town = active.sites[0]
	check(Rect2(Vector2.ZERO, app.size).has_point(app.sea.screen(town)), "Столица видна на старте")
	await button("normal")
	check(app.sea.zoom == 1. and app.sea.focus == app.sea.world_size * .5, "Полный обзор большой карты")
	finish()
