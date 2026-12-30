extends SceneTree
## Smoke test through the player's input path. No calls to UI handlers or game actions.
var app
var checks := 0
var failed := 0
var profile := ""


func isolate_profile():
	# With an already redirected test profile, retain the startup shader cache.
	var temp := OS.get_environment("TEMP").replace("\\", "/").trim_suffix("/")
	var original := ProjectSettings.globalize_path("user://interface.cfg")
	if not temp.is_empty() and original.begins_with(temp + "/") and not FileAccess.file_exists(original):
		profile = original.get_base_dir()
		return true
	# Only this process sees the test project name. Refuse writes if user://
	# has been cached by the platform or if the generated profile exists.
	var token = "isles_input_%s_%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	ProjectSettings.set_setting("application/config/name", token)
	var path = ProjectSettings.globalize_path("user://interface.cfg")
	if path == original or path.get_base_dir().get_file() != token:
		printerr("Cannot isolate test preferences")
		return false
	profile = path.get_base_dir()
	return not DirAccess.dir_exists_absolute(profile) and DirAccess.make_dir_recursive_absolute(profile) == OK


func _initialize():
	run.call_deferred()


func frame():
	await process_frame
	await process_frame


func capture_frame(label: String):
	if "--shots" not in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		return
	await frame()
	await RenderingServer.frame_post_draw
	var folder := OS.get_environment("TEMP").path_join("Godot_Isles")
	DirAccess.make_dir_recursive_absolute(folder)
	check(root.get_texture().get_image().save_png(folder.path_join(label + ".png")) == OK, "Saved frame " + label)


func check(ok, message):
	checks += 1
	if not ok:
		failed += 1
		printerr(
			"FAIL ",
			message,
			" page=",
			app.page,
			" popup=",
			app.popup,
			" t=",
			app.game.s.t,
			" pointer=",
			app.pointer
		)
	else:
		print("OK ", message)
	return ok


func click(p: Vector2):
	var position = root.get_final_transform() * app.get_global_transform_with_canvas() * p
	var motion = InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	Input.parse_input_event(motion)
	await frame()
	for state in [true, false]:
		var event = InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = state
		Input.parse_input_event(event)
		await frame()


func button(id):
	# Use the centre of the topmost drawn button, not its action callback.
	for i in range(app.buttons.size() - 1, -1, -1):
		var entry = app.buttons[i]
		if entry[1] == id:
			await click(entry[0].get_center())
			return
	check(false, "missing button " + id)


func launch_match(id: String) -> bool:
	var previous = app.game.map_data
	await button(id)
	if app.page == "loading":
		check(
			not app.running and app.chosen_world == previous and app.game.map_data == previous,
			"Во время загрузки прежний мир остаётся на экране"
		)
	var deadline := Time.get_ticks_msec() + 30000
	while app.page == "loading" and Time.get_ticks_msec() < deadline:
		await process_frame
	await frame()
	if not check(app.running and app.page == "", "Одиночная игра запущена"):
		printerr("Сообщение игры: ", app.notice)
		return false
	return true


func start_classic() -> bool:
	var previous = app.game.map_data
	await button("atlas")
	await button("map_classic")
	await button("use_map")
	if not check(
		(
			app.page == "title"
			and app.room.kind == "classic"
			and app.room.size_scale == 1
			and app.room.solo_bots == 3
			and app.game.map_data == previous
			and app.chosen_world == previous
		),
		"Классика выбрана для новой партии с тремя ботами"
	):
		return false
	await button("solo")
	if not check(app.page == "setup" and not app.running, "Открыта подготовка одиночной игры"):
		return false
	if not await launch_match("play_solo"):
		return false
	return check(app.game.map_data.classic and app.game.seats == 4, "Классика на четыре страны")


func inspect_overlaps():
	for entry in app.buttons:
		if entry[1] not in ["cards", "news", "minus", "normal", "plus"]:
			continue
		var top = app.hit(entry[0].get_center())
		if top != entry[1]:
			print("Overlapping control: ", entry[1], " centre ", entry[0].get_center(), " covered by ", top)


func key(code):
	for state in [true, false]:
		var event = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = state
		Input.parse_input_event(event)
		await frame()


func controls_fit(label):
	var errors = []
	var viewport = Rect2(Vector2.ZERO, app.size)
	for row in app.buttons:
		if row[1] == "block":
			continue
		if not viewport.encloses(row[0]) or app.hit(row[0].get_center()) != row[1]:
			errors.append(row[1])
	check(errors.is_empty(), "%s reachable buttons %s" % [label, errors])


func extremes():
	for limits in [[65, 90, "less_"], [110, 115, "more_"]]:
		for i in int(abs(limits[0] - app.options.ui) / 5):
			await button(limits[2] + "ui")
		for i in int(abs(limits[1] - app.options.text) / 5):
			await button(limits[2] + "text")
		var label = "UI %d%%, text %d%%" % [limits[0], limits[1]]
		check(app.options.ui == limits[0] and app.options.text == limits[1] and persisted(), label)
		check(
			not app.buttons.any(func(b): return b[1] in [limits[2] + "ui", limits[2] + "text"]),
			label + " limit buttons disabled"
		)
		controls_fit(label + " settings")
		await button("esc")
		controls_fit(label + " title")
		await button("rules")
		controls_fit(label + " help")
		await button("esc")
		await button("settings")


func drag_path(points: PackedVector2Array):
	var end: Vector2 = await begin_drag_path(points)
	await end_drag_path(end)


func begin_drag_path(points: PackedVector2Array) -> Vector2:
	var transform = root.get_final_transform() * app.get_global_transform_with_canvas()
	var point = transform * points[0]
	var hover = InputEventMouseMotion.new()
	hover.position = point
	hover.global_position = point
	Input.parse_input_event(hover)
	await frame()
	var press = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.shift_pressed = true # Explicit multi-point sector or march preview.
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	press.position = point
	press.global_position = point
	Input.parse_input_event(press)
	await frame()
	for i in range(1, points.size()):
		var motion = InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.position = transform * points[i]
		motion.global_position = motion.position
		motion.relative = motion.position - point
		point = motion.position
		Input.parse_input_event(motion)
		await frame()
	return point


func end_drag_path(point: Vector2):
	var release = InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = point
	release.global_position = point
	Input.parse_input_event(release)
	await frame()


func draw_claim():
	var corners = PackedVector2Array(
		[
			Vector2(182, 128),
			Vector2(241, 89),
			Vector2(263, 93),
			Vector2(261, 116),
			Vector2(190, 145),
			Vector2(182, 128)
		]
	)
	var points = PackedVector2Array([app.sea.screen(corners[0])])
	for i in range(1, corners.size()):
		var a = corners[i - 1]
		var b = corners[i]
		var steps = ceili(a.distance_to(b) / 6.0)
		for step in range(1, steps + 1):
			points.append(app.sea.screen(a.lerp(b, float(step) / steps)))
	await drag_path(points)


func diplomacy():
	var state = app.game.s
	var time_before = state.t
	var pair = app.game.edge(0, 1)
	var trust = state.relations[pair]
	var target: int = app.game.capital(1)
	await click(app.sea.screen(app.game.map_data.sites[target]))
	check(target == 5 and app.selected == target and app.paused, "Select rival capital across the water")
	await button("talk1")
	check(app.popup == "diplomacy" and app.partner == 1, "Open diplomacy with country 1")
	await button("talk2")
	check(app.popup == "diplomacy" and app.partner == 2, "Switch diplomatic partner")
	await button("talk1")
	check(app.popup == "diplomacy" and app.partner == 1, "Return to country 1")
	await button("treaty0")
	var offer = state.offers.get(pair, [])
	check(offer == [0, 1, time_before + 16, 0] and not app.game.peace(0, 1), "Send a pending truce offer")
	await button("treaty5")
	check(
		not state.offers.has(pair) and not app.game.peace(0, 1) and state.relations[pair] == trust,
		"Withdraw the offer without changing relations"
	)
	check(
		app.page == "" and app.popup == "" and app.selected == -1 and app.paused and state.t == time_before,
		"Return to map with the game still paused"
	)


func photo_mode():
	await button("plus")
	var before = app.sea.focus
	await key(KEY_F2)
	if not check(app.hidden_hud and app.buttons.is_empty(), "F2 hides all HUD buttons"):
		await button("normal")
		return
	var centre = app.size * 0.5
	await drag_path(PackedVector2Array([centre, centre + Vector2(150, 56)]))
	check(
		app.hidden_hud and app.sea.focus.distance_to(before) > 5 and app.buttons.is_empty(),
		"Drag map without restoring HUD"
	)
	await key(KEY_F2)
	check(not app.hidden_hud and not app.buttons.is_empty() and app.page == "", "F2 restores HUD")
	await button("normal")
	await key(KEY_F2)
	await key(KEY_ESCAPE)
	check(
		not app.hidden_hud and app.page == "" and app.paused and not app.buttons.is_empty(),
		"Esc restores HUD, no menu"
	)
	await key(KEY_F2)
	await click(app.sea.screen(app.game.map_data.sites[2]))
	check(
		not app.hidden_hud and app.page == "" and app.selected == -1 and not app.buttons.is_empty(),
		"Click restores HUD without selecting land"
	)


func wait_until(t):
	var deadline = Time.get_ticks_msec() + 12000
	while app.game.s.t < t and Time.get_ticks_msec() < deadline:
		await process_frame
	return check(app.game.s.t >= t, "clock reaches %d s" % t)


func persisted():
	var data = ConfigFile.new()
	if data.load(profile.path_join("interface.cfg")) != OK:
		return false
	for k in app.DEFAULTS:
		if data.get_value("interface", k, null) != app.options[k]:
			return false
	return true


func language_matches(code: String, require_saved: bool = true) -> bool:
	if app.options.get("language") != code:
		return false
	if require_saved:
		var data = ConfigFile.new()
		if data.load(profile.path_join("interface.cfg")) != OK:
			return false
		if data.get_value("interface", "language", "") != code:
			return false
	var capital = app.game.title(0)
	if code == "ru":
		return capital == "Липовая Бухта"
	var latin = RegEx.create_from_string("[A-Za-z]")
	var cyrillic = RegEx.create_from_string(r"\p{Cyrillic}")
	return latin.search(capital) != null and cyrillic.search(capital) == null


func settings():
	var original = app.options.duplicate()
	check(original.ui == 80 and root.content_scale_size == Vector2i(1800, 1050), "Initial 80% UI scale")
	check(original.soft == 65, "Initial softness 65%")
	check(language_matches("ru", false), "Russian language and capital name by default")
	check(app.buttons.all(func(b): return b[1] != "sound" and b[1] != "watch"), "Title leaves the map clear")
	await button("settings")
	check(app.page == "settings", "Settings from title")
	await button("settings_audio")
	await button("toggle_sound")
	check(not app.audible, "Mute from audio settings")
	await button("less_volume")
	await button("settings_game")
	await button("language")
	check(language_matches("en"), "Switch to English, translate capital and save language")
	await button("language")
	check(language_matches("ru"), "Switch back to Russian and save language")
	await button("more_ui")
	check(app.options.ui == 85 and root.content_scale_size.x == 1694, "Change UI scale to 85%")
	await button("more_text")
	check(app.options.text == 105 and app.options.volume == 70, "Text and sound levels")
	await button("more_soft")
	check(app.options.soft == 70 and persisted(), "Increase and save softness to 70%")
	await button("less_soft")
	await button("less_soft")
	check(app.options.soft == 60 and persisted(), "Decrease and save softness to 60%")
	for k in ["names", "floaters", "hints", "notices", "day", "life"]:
		await button("toggle_" + k)
		check(app.options[k] != original[k], "Toggle " + k)
	check(persisted(), "Save settings in temporary profile")
	await button("esc")
	check(app.page == "title", "Done returns to title")
	await button("settings")
	await extremes()
	await button("language")
	check(language_matches("en"), "English active before reset")
	await button("reset_options")
	check(language_matches("ru"), "Reset restores and saves Russian language and capital name")
	check(app.options.soft == 65 and persisted(), "Restore default softness 65%")
	check(app.options == original and app.audible and persisted(), "Reset all settings including sound")
	await key(KEY_ESCAPE)
	check(app.page == "title" and app.size == Vector2(1800, 1050), "Escape and 80% layout restored")


func resident():
	for i in 4:
		await button("plus")
	await button("home")
	await button("close")
	check(app.sea.zoom > 3, "Zoom to capital")
	var id: int = app.game.capital(app.me)
	var p: Vector2 = app.game.positions[id]
	# A villager moving across the keep must never intercept a town click.
	app.sea.parish.actors.append([p + Vector2(0, 5), 0, 0, false, id, 0, -1])
	await click(app.sea.screen(p))
	check(app.selected == id and app.popup == "", "Town stays clickable through its residents")
	await button("close")
	check(app.selected == -1, "Close town details")


func finish():
	if profile != "":
		var path = profile.path_join("interface.cfg")
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(profile)
	print("Input QA: %d checks, %d failures" % [checks, failed])
	quit(int(failed != 0))


func run():
	if not isolate_profile():
		quit(1)
		return
	root.size = Vector2i(1440, 840)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	if not app.get_script() or not app.get_script().can_instantiate():
		printerr("Could not instantiate main.gd")
		failed += 1
		return finish()
	print("Viewport ", app.size, " window ", root.size, " transform ", root.get_final_transform())
	if ProjectSettings.globalize_path(app.PREFS) != profile.path_join("interface.cfg"):
		check(false, "Preferences outside temporary profile")
		return finish()
	await settings()
	await button("rules")
	if not check(app.page == "help", "How to play"):
		return finish()
	await button("esc")
	check(app.page == "title", "Back to title")
	if not await start_classic():
		return finish()
	await key(KEY_SPACE)
	check(app.paused, "Space pauses the match")
	await photo_mode()
	await diplomacy()
	var state = app.game.s
	var player = state.f[0]
	var food_before = player.g
	var wood_before = player.w
	await draw_claim()
	if not check(app.buttons.any(func(b): return b[1] == "claim_ok"), "Draw a closed border around Yarovoe"):
		return finish()
	check(player.g == food_before and player.w == wood_before, "Preview does not spend resources")
	check(app.quote.g == 1 and app.quote.w == 1, "One compact opening plot costs one of each supply")
	await button("claim_ok")
	check(food_before > player.g and wood_before > player.w, "Only the outlined land costs resources")
	check(state.who[2] == -1 and state.jobs.is_empty(), "Drawing over an old marker founds no town")
	await button("construct")
	var chosen_spot = Vector2(237, 110)
	await click(app.sea.screen(chosen_spot))
	check(app.builder.active and app.builder.offer.err == "", "Choose the exact spot for a new town")
	await button("plan_ok")
	check(state.jobs.any(func(j): return j.f == 0 and j.kind == 0), "A charter sends the settlers")
	check(app.game.positions[2].distance_to(chosen_spot) < 1., "Charter preserves the player's position")
	await button("speed")
	await button("speed")
	check(app.speed == 4 and not app.paused, "Fast-forward")
	if not await wait_until(app.game.FIRST):
		return finish()
	await button("pause")
	check(app.paused and state.who[2] == 0, "Yarovoe settled")
	if not check(player.hand.size() == 3, "Three choices"):
		return finish()
	await key(KEY_C)
	check(app.popup == "draft", "C opens draft")
	inspect_overlaps()
	await button("book")
	check(app.popup == "book", "Taken cards")
	await button("cards")
	check(app.popup == "draft", "Return to draft")
	var chosen = player.hand[1]
	await button("take" + str(chosen))
	check(player.hand.is_empty() and player.cards[chosen] == 1 and app.popup == "", "Take the middle card")
	await button("cards")
	await button("pin" + str(chosen))
	check(player.pin == chosen, "Pin a card")
	await key(KEY_ESCAPE)
	check(app.popup == "" and app.page == "", "Escape closes collection")
	await button("plus")
	check(app.sea.zoom > 1, "Zoom in")
	await resident()
	await button("normal")
	check(app.sea.zoom == 1, "Reset camera")
	await button("army")
	check(app.popup == "army" and not state.beacon, "The default victory rule is the last capital")
	check(player.guard, "Auto-defence protects a new player by default")
	await button("guard")
	check(not player.guard, "Manual militia available")
	await button("guard")
	check(player.guard, "Delegate militia to the garrison")
	await button("close")
	await button("home")
	check(app.selected == 0, "Find capital")
	check(player.w >= 6, "One harvest pays the rest of the mill after a plot and a town")
	var budget: int = player.w
	await button("build1")
	check(app.game.job_at(0).is_empty() and player.w == budget, "Specialization is previewed before purchase")
	await key(KEY_ESCAPE)
	check(app.selected == 0 and app.game.job_at(0).is_empty(), "Escape returns to town choices")
	await button("build1")
	await button("specialize_1")
	if not check(not app.game.job_at(0).is_empty(), "Order farming"):
		return finish()
	await button("pause")
	if not await wait_until(app.game.job_at(0).end):
		return finish()
	check(state.build[0] == 1, "Mill built")
	await key(KEY_ESCAPE)
	check(app.page == "pause" and app.paused, "Pause menu")
	await button("settings")
	check(app.page == "settings" and app.paused, "Settings from pause menu")
	await button("less_ui")
	check(app.options.ui == 75, "In-game UI change")
	await button("reset_options")
	await button("esc")
	check(
		app.page == "pause" and app.paused and app.options == app.DEFAULTS and persisted(),
		"Settings restored before resuming"
	)
	await button("rules")
	await key(KEY_ESCAPE)
	check(app.page == "pause", "Help returns to pause")
	await button("leave")
	check(app.page == "leave", "Leaving requires confirmation")
	await button("home")
	check(app.page == "title" and not app.running, "Return to title")
	finish()
