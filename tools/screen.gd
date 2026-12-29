extends SceneTree
var app
var locale = "en" if "--english" in OS.get_cmdline_user_args() else "ru"


func _initialize():
	begin.call_deferred()


func snap(k):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var folder = OS.get_environment("TEMP") if OS.has_environment("TEMP") else OS.get_user_data_dir()
	folder = folder.path_join("Godot_Isles")
	DirAccess.make_dir_recursive_absolute(folder)
	var f = folder.path_join(k + ("_en" if locale == "en" else "") + ".png")
	var picture = root.get_texture().get_image()
	if "--compact" in OS.get_cmdline_user_args() and picture.get_width() > 1024:
		picture.resize(
			1024, roundi(1024. * picture.get_height() / picture.get_width()), Image.INTERPOLATE_LANCZOS
		)
		f = f.trim_suffix(".png") + "_small.png"
	picture.save_png(f)
	print(k)


func loaded():
	var until = Time.get_ticks_msec() + 30000
	while app.page == "loading" and Time.get_ticks_msec() < until:
		await process_frame
	if app.page != "":
		printerr("FAIL loading: ", app.page)
		quit(1)
		return false
	return true


func rooms():
	app.tap("online", Vector2.ZERO)
	await snap("room_create")
	app.tap("world_size_1", Vector2.ZERO)
	await snap("room_small")
	app.tap("world_size_9", Vector2.ZERO)
	for _i in 12:
		app.tap("bots_more", Vector2.ZERO)
	await snap("room_full")
	app.tap("atlas", Vector2.ZERO)
	app.tap("map_world", Vector2.ZERO)
	await snap("atlas_huge")
	app.tap("esc", Vector2.ZERO)
	app.tap("esc", Vector2.ZERO)
	app.tap("solo", Vector2.ZERO)
	for _i in 8:
		app.tap("bots_more", Vector2.ZERO)
	await snap("room_solo")
	app.tap("play_solo", Vector2.ZERO)
	await snap("room_loading")
	if not await loaded():
		return
	await snap("giant_start")
	app.paused = true
	app.tap("normal", Vector2.ZERO)
	await snap("giant_overview")
	app.tap("talk15", Vector2.ZERO)
	await snap("giant_diplomacy")
	app.tap("close", Vector2.ZERO)
	for i in 176:
		app.game.tick(range(16))
	app.notice = ""
	await snap("giant_late")
	app.sea.zoom = 7.2
	app.sea.focus = app.game.map_data.sites[app.game.capital(0)]
	app.sea.change()
	await snap("giant_near")
	app.hidden_hud = true
	await snap("giant_world")
	quit()


func begin():
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.options = app.DEFAULTS.duplicate()
	app.options.language = locale
	app.apply_options()
	if "--large-ui" in OS.get_cmdline_user_args():
		app.options.ui = 110
		app.options.text = 115
		app.apply_options()
	await snap("title")
	if "--watch" in OS.get_cmdline_user_args():
		app.tap("watch", Vector2.ZERO)
		await snap("watch")
		app.tap("", app.sea.screen(app.game.map_data.sites[app.game.capital(1)]))
		await snap("watch_city")
		app.tap("watch_pause", Vector2.ZERO)
		app.sea.rescale(app.sea.screen(app.game.map_data.sites[app.game.capital(1)]), 2.1)
		await snap("watch_zoom")
		app.tap("watch_back", Vector2.ZERO)
		await snap("watch_back")
		quit()
		return
	if "--rooms" in OS.get_cmdline_user_args():
		await rooms()
		return
	if "--maps" in OS.get_cmdline_user_args():
		for k in ["islands", "world", "wall", "anthill", "random", "classic"]:
			app.tap("atlas", Vector2.ZERO)
			app.tap("map_" + k, Vector2.ZERO)
			await snap("atlas_" + k)
			if k == "world":
				app.tap("edit", Vector2.ZERO)
				await snap("atlas_editor")
				app.tap("esc", Vector2.ZERO)
			app.tap("play_map", Vector2.ZERO)
			if not await loaded():
				return
			app.paused = true
			await snap("match_" + k)
			if k != "classic":
				app.tap("normal", Vector2.ZERO)
				await snap("overview_" + k)
			app.home()
		quit()
		return
	app.tap("atlas", Vector2.ZERO)
	app.tap("map_classic", Vector2.ZERO)
	app.tap("play_map", Vector2.ZERO)
	if not await loaded():
		return
	app.paused = true
	await snap("game")
	var shape = [
		Vector2(172, 119),
		Vector2(211, 103),
		Vector2(230, 87),
		Vector2(267, 91),
		Vector2(274, 109),
		Vector2(256, 129),
		Vector2(209, 132),
		Vector2(184, 154)
	]
	app.start_input(app.sea.screen(shape[0]))
	for pt in shape:
		app.move_input(app.sea.screen(pt))
	app.end_input(app.sea.screen(shape[-1]))
	await snap("order")
	app.tap("claim_ok", Vector2.ZERO)
	for i in 18:
		app.game.tick([1, 2, 3])
	app.tap("talk1", Vector2.ZERO)
	await snap("diplomacy")
	app.tap("close", Vector2.ZERO)
	app.tap("cards", Vector2.ZERO)
	await snap("cards")
	app.tap("book", Vector2.ZERO)
	await snap("collection")
	app.popup = ""
	app.sea.zoom = 2.3
	app.sea.focus = Vector2(214, 148)
	app.sea.change()
	await snap("close")
	app.open_menu("pause")
	app.menu.handle("settings")
	await snap("settings")
	app.close_menu()
	app.paused = true
	app.game.s.t = 102
	await snap("dusk")
	app.game.s.t = 18
	app.sea.zoom = 3.85
	app.sea.focus = Vector2(167, 145)
	app.sea.change()
	app.citizen = [0, 0]
	await snap("street")
	app.citizen = []
	app.open_menu("help")
	await snap("help")
	var old = app.options.duplicate()
	app.options.ui = 110
	app.options.text = 115
	app.apply_options()
	await snap("help_large")
	app.open_menu("settings")
	await snap("settings_large")
	app.close_menu()
	app.paused = true
	app.tap("cards", Vector2.ZERO)
	await snap("cards_large")
	app.popup = ""
	app.options = old
	app.apply_options()
	app.close_menu()
	app.sea.focus = Vector2(416, 237)
	app.sea.zoom = 1.
	app.sea.change()
	for i in 80:
		app.game.tick([0, 1, 2, 3])
	app.notice = ""
	app.hidden_hud = true
	await snap("world")
	app.hidden_hud = false
	for i in 130:
		app.game.tick([0, 1, 2, 3])
	await snap("late")
	quit()
