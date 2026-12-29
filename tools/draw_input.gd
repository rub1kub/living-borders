extends "first_input.gd"
## Проверка захвата земли через ввод игрока. Запуск из каталога проекта игры:
## godot --headless --path prototype --script ../tools/draw_input.gd -- --silent

const WIDTH := 280
const HEIGHT := 160
const CELL := 3.0
# Ступенька отличает обводку от прямоугольного выделения. Рёбра идут между
# центрами клеток. Внутри нет города, а левый край лежит на своей земле.
const OUTLINE := [
	Vector2(180, 132),
	Vector2(219, 132),
	Vector2(219, 141),
	Vector2(225, 141),
	Vector2(225, 156),
	Vector2(180, 156),
]


func mouse_button_at(point: Vector2, pressed: bool):
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	Input.parse_input_event(event)
	await frame()


func draw_outline():
	var transform: Transform2D = root.get_final_transform() * app.get_global_transform_with_canvas()
	var start: Vector2 = transform * app.sea.screen(OUTLINE[0])
	var previous := start
	await mouse_button_at(start, true)
	for i in OUTLINE.size():
		var a: Vector2 = OUTLINE[i]
		var b: Vector2 = OUTLINE[(i + 1) % OUTLINE.size()]
		var steps := ceili(a.distance_to(b) / 5.0)
		# Оставляем короткий зазор, который игра замкнёт при отпускании ЛКМ.
		for j in range(1, steps + 1):
			if i == OUTLINE.size() - 1 and j == steps:
				break
			var point: Vector2 = transform * app.sea.screen(a.lerp(b, float(j) / steps))
			var motion := InputEventMouseMotion.new()
			motion.position = point
			motion.global_position = point
			motion.relative = point - previous
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			Input.parse_input_event(motion)
			await frame()
			previous = point
	await mouse_button_at(previous, false)


func preview_valid(before: PackedByteArray) -> bool:
	var preview: PackedInt32Array = app.claim_preview
	if not check(not preview.is_empty(), "После отпускания ЛКМ есть участок для захвата"):
		return false
	var polygon := PackedVector2Array(OUTLINE)
	for index in preview:
		if index < 0 or index >= before.size() or before[index] != 0:
			return check(false, "Недопустимая или занятая клетка %d в выделении" % index)
		var center := (Vector2(index % WIDTH, floori(float(index) / WIDTH)) + Vector2(0.5, 0.5)) * CELL
		if not Geometry2D.is_point_in_polygon(center, polygon):
			return check(false, "Выделена клетка за контуром %s" % center)
	return check(app.game.s.land == before, "До подтверждения владения не изменились")


func verify_capture(before: PackedByteArray, preview: PackedInt32Array):
	var after: PackedByteArray = app.game.s.land
	if not check(after.size() == before.size(), "Размер карты сохранился"):
		return
	var owner: int = app.me + 1
	var gained := 0
	var outside := 0
	for i in before.size():
		# В других частях карты боты могут расширяться независимо от игрока.
		if (before[i] == owner) == (after[i] == owner):
			continue
		if i in preview and after[i] == owner:
			gained += 1
		else:
			outside += 1
	check(gained > 0, "Внутри выделения получено клеток — %d" % gained)
	check(outside == 0, "Изменений владений игрока вне выделения — %d" % outside)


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
	if not check(
		ProjectSettings.globalize_path(app.PREFS) == profile.path_join("interface.cfg"),
		"Настройки изолированы"
	):
		return finish()
	await button("atlas")
	await button("map_classic")
	await button("use_map")
	await button("solo")
	if not check(app.running and app.page == "", "Одиночная игра запущена"):
		return finish()
	await key(KEY_SPACE)
	if not check(app.paused, "Матч приостановлен на время рисования"):
		return finish()
	if not check(
		app.game.s.get("land") is PackedByteArray and app.game.s.land.size() == WIDTH * HEIGHT,
		"Карта владений 280 × 160"
	):
		return finish()
	if not check(
		app.get("claim_preview") is PackedInt32Array and app.claim_preview.is_empty(),
		"Изначально выделения нет"
	):
		return finish()
	var before: PackedByteArray = app.game.s.land.duplicate()
	await draw_outline()
	if not preview_valid(before):
		return finish()
	await key(KEY_ESCAPE)
	if not check(
		app.page == "" and app.claim_preview.is_empty() and app.game.s.land == before,
		"Esc отменяет захват и оставляет карту открытой"
	):
		return finish()
	await draw_outline()
	if not preview_valid(before):
		return finish()
	var preview: PackedInt32Array = app.claim_preview.duplicate()
	var started: int = app.game.s.t
	await button("claim_ok")
	if not check(app.claim_preview.is_empty(), "Подтверждение закрывает выделение"):
		return finish()
	await button("speed")
	await button("speed")
	if not check(not app.paused and app.speed == 4, "Матч продолжается на скорости ×4"):
		return finish()
	if await wait_until(started + 15):
		verify_capture(before, preview)
	finish()
