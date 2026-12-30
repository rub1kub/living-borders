extends SceneTree
var app
var locale = "en" if "--english" in OS.get_cmdline_user_args() else "ru"


func _initialize():
	begin.call_deferred()


func snap(k):
	await process_frame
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
	await snap("servers")
	app.tap("server_create", Vector2.ZERO)
	await snap("room_create")
	app.tap("team_1", Vector2.ZERO)
	await snap("room_teams")
	app.tap("team_2", Vector2.ZERO)
	await snap("room_coop")
	app.tap("team_0", Vector2.ZERO)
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
	if not app.game.alive(0):
		app.me = app.game.s.winner if app.game.s.winner >= 0 else range(16).filter(func(f): return app.game.alive(f))[0]
		app.last_result = true
	app.notice = ""
	await snap("giant_late")
	app.sea.zoom = 7.2
	app.sea.focus = app.game.positions[app.game.capital(app.me)]
	app.sea.change()
	await snap("giant_near")
	app.hidden_hud = true
	await snap("giant_world")
	quit()


func begin():
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(960, 540) if "--small-window" in OS.get_cmdline_user_args() else Vector2i(1440, 840)
	await process_frame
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
	if "--district" in OS.get_cmdline_user_args():
		await district()
		return
	if "--watch" in OS.get_cmdline_user_args():
		app.tap("watch_map", app.size * Vector2(.77, .48))
		await snap("watch")
		app.tap("", app.sea.screen(app.game.positions[app.game.capital(1)]))
		await snap("watch_city")
		app.tap("watch_pause", Vector2.ZERO)
		app.sea.rescale(app.sea.screen(app.game.positions[app.game.capital(1)]), 2.1)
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
	app.tap("construct", Vector2.ZERO)
	app.tap("", app.sea.screen(Vector2(237, 110)))
	await snap("building")
	app.tap("plan_ok", Vector2.ZERO)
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
	app.tap("settings_keys", Vector2.ZERO)
	await snap("hotkeys")
	app.tap("esc", Vector2.ZERO)
	app.tap("settings_audio", Vector2.ZERO)
	await snap("audio")
	app.close_menu()
	app.paused = true
	app.game.s.t = 102
	await snap("dusk")
	app.game.s.t = 18
	app.sea.zoom = 3.85
	app.sea.focus = Vector2(167, 145)
	app.sea.change()
	await snap("street")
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


func district():
	app.tap("atlas", Vector2.ZERO)
	app.tap("map_classic", Vector2.ZERO)
	app.tap("play_map", Vector2.ZERO)
	if not await loaded():
		return
	var g = app.game
	g.s.beacon = false
	g.set_nick(0, "Лазурь" if locale == "ru" else "Azure")
	g.set_nick(1, "Север" if locale == "ru" else "North")
	g.s.t = 34
	g.s.next = 120
	g.timers.fill(10000)
	for p in g.s.f:
		p.g = 40
		p.w = 40
	app.paused = true
	for order in [[0, 1], [0, 2], [0, 4], [1, 7], [1, 8], [3, 16], [3, 19]]:
		assert(g.act(order[0], g.SETTLE, order[1]))
	for i in 12:
		g.tick([])
	assert(g.act(1, g.SETTLE, 3))
	for i in 15:
		g.tick([])
	for f in g.seats:
		g.s.f[f].u = g.cap(f)
	app.sea.zoom = 2.1
	var home: Vector2 = g.positions[g.capital(0)]
	app.sea.focus = home + Vector2(24, 19)
	app.sea.change()
	app.notice = ""
	app.tap("construct", Vector2.ZERO)
	app.tap("plan_tool_3", Vector2.ZERO)
	app.tap("", app.sea.screen(g.Works.suggest(g, 0, g.capital(0), g.Works.FORT)))
	await snap("fort")
	app.tap("plan_cancel", Vector2.ZERO)
	assert(g.act(1, g.TREATY, 0, g.treaties.WAR))
	assert(g.act(1, g.ATTACK, 0))
	var j = g.job_at(0)
	app.tap("army", Vector2.ZERO)
	await snap("troops")
	app.tap("alert0", Vector2.ZERO)
	app.sea.zoom = 2.65
	app.sea.focus = home + Vector2(5, 18)
	app.sea.change()
	await snap("warning")
	app.tap("close", Vector2.ZERO)
	while g.s.t < j.clash + 2:
		g.tick([])
	app.frac = .55
	await snap("battle")
	app.tap("alert0", Vector2.ZERO)
	await snap("rally")
	app.tap("close", Vector2.ZERO)
	while g.s.t < 180:
		g.tick([])
	app.notice = ""
	app.tap("army", Vector2.ZERO)
	app.tap("army_history", Vector2.ZERO)
	await snap("battle_history")
	app.tap("army", Vector2.ZERO)
	app.look_at_site(3)
	await snap("march")
	app.tap("close", Vector2.ZERO)
	assert(g.act(0, g.ATTACK, 3, 2))
	while g.job_at(3):
		g.tick([])
	g.s.f[0].u = g.cap(0)
	assert(g.act(0, g.ATTACK, 8, 2))
	while g.job_at(8):
		g.tick([])
	g.s.f[0].u = 6
	app.look_at_site(g.capital(1))
	assert(app.assault_extra == g.SIEGE)
	app.notice = ""
	await snap("siege")
	app.tap("close", Vector2.ZERO)
	app.sea.focus = home + Vector2(5, 18)
	var sample := [1, 1, 2, 1, 1, 1, 0, 1, 2]
	for i in sample.size():
		g.s.f[0].cards[i] = sample[i]
	g.s.f[0].choices = g.Deck.total(g.s.f[0].cards)
	app.notice = ""
	app.sea.zoom = 3.35
	app.sea.change()
	await snap("city")
	app.tap("home", Vector2.ZERO)
	await snap("city_inspector")
	app.tap("close", Vector2.ZERO)
	g.s.f[0].hand = [6, 0, 4]
	g.s.f[0].auto = 6
	app.tap("cards", Vector2.ZERO)
	await snap("new_draft")
	app.tap("book", Vector2.ZERO)
	await snap("new_set")
	app.popup = ""
	app.paused = false
	app.net.mode = app.net.HOST
	app.net._seats = {1: 0, 2: 1, 3: 2, 4: 3}
	app.net.player_limit = 4
	app.net._active = true
	g.s.teams = true
	g.s.sides = [0,1,0,1]
	app.options.mic = true
	app.notice = ""
	await snap("battle_online")
	app.net.comms._receive(2, true, "На северном берегу есть место для верфи." if locale == "ru" else "There is room for a shipyard on the north shore.")
	app.tap("chat_open", Vector2.ZERO)
	await snap("team_chat")
	app.net._seats.clear()
	app.net._active = false
	app.net.mode = app.net.SOLO
	quit()
