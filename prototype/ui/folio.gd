extends RefCounted
const Rules = preload("res://match_rules.gd")
const L = preload("res://i18n/catalog.gd")
## Menus draw directly over the living archipelago.
var app
var back_to = "title"
var leave_back = "pause"
var field_ready = false
var settings_back = "title"
const ADJUST = {
	"ui": ["menu.ui_scale", 65, 110, 5],
	"text": ["menu.text_size", 90, 115, 5],
	"volume": ["menu.volume", 0, 100, 10],
	"soft": ["menu.image_softness", 0, 100, 5]
}
const SWITCH = {
	"names": "menu.map_labels",
	"resources": "menu.resources_on_unclaimed_land",
	"hints": "menu.tips",
	"notices": "menu.news_and_events",
	"day": "menu.day_and_night_cycle",
	"life": "menu.wildlife"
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
	app.icon("crest", x, y, 88)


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
	app.text_at(x - 41, y + 6, L.t("menu.sound_on") if on else L.t("menu.sound_off"), 18, c, app.bold)


func _title():
	var x = round(clampf(app.size.x * .211, 272., 421.))
	var y = round(app.size.y * .50) - 23
	var edge = Color("081c24")
	_fog(0, x, edge, Color("091f29f7"))
	_fog(x, x + 170, Color("091f29f7"), Color("0b222cd8"))
	_fog(x + 170, x + 455, Color("0b222cd8"), Color("10263100"))
	_emblem(x, y - 226)
	app.center(x, y - 84, L.t("menu.tide"), 111, Color("fff0c9"), app.head, 451, 4)
	app.bar(x, y - 46, 295)
	var first = Rect2(x - 170, y + 4, 340, 68)
	app.btn(first, "solo", L.t("menu.start_game"), true, 25)
	for i in [-1, 1]:
		app.diamond(Vector2(x + i * 144, y + 38), 4, Color("8d5b26"))
	app.btn(
		Rect2(x - 170, y + 83, 340, 47),
		"atlas",
		L.t("atlas.map") + "   ·   " + app.atlas.chosen_name() + "   ›",
		false,
		18
	)
	_text_button(x, y + 166, 330, "online", L.t("menu.multiplayer"))
	_text_button(x, y + 223, 330, "rules", L.t("menu.how_to_play"))
	_text_button(x, y + 280, 330, "settings", L.t("menu.settings"))
	var bottom = y + 353
	_audio_button(x - 87, bottom)
	app.diamond(Vector2(x + 6, bottom), 3, app.LINE)
	var c = app.GOLD if app.target(Rect2(x + 37, bottom - 24, 133, 48), "quit") else app.LOW
	app.center(x + 96, bottom + 6, L.t("menu.quit"), 18, c, app.bold)
	app.demo.invitation(app, x)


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
		482,
		514,
		L.t("menu.menu") if live else L.t("hud.paused"),
		L.t("menu.the_match_is_still_running") if live else L.t("menu.the_clock_is_paused")
	)
	_action(p, "resume", L.t("menu.resume"), 154, true)
	_action(p, "rules", L.t("menu.how_to_play"), 222)
	_action(p, "settings", L.t("menu.settings"), 290)
	_action(p, "leave", L.t("menu.leave_match"), 358)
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
	app.text_at(x + 30, y + 55, L.t("menu.settings"), 37, app.BONE, app.head)
	app.btn(Rect2(x + 240, y + 18, 166, 42), "language", L.t("common.language"), false, 17)
	app.btn(Rect2(x + width - 72, y + 18, 46, 42), "esc", "×", false, 23)
	app.draw_line(Vector2(x + 30, y + 79), Vector2(x + width - 30, y + 79), app.LINE, 1)
	var cy = y + 113
	for k in ADJUST:
		var row = ADJUST[k]
		var value = int(app.options[k])
		app.text_at(x + 30, cy + 7, L.t(row[0]), 18, app.BONE, app.body, 0, 242)
		app.btn(Rect2(x + 279, cy - 21, 46, 42), "less_" + k, "−", false, 22, value <= row[1])
		app.center(x + 371, cy + 7, str(value) + "%", 19, app.GOLD, app.bold, 81)
		app.btn(Rect2(x + 417, cy - 21, 46, 42), "more_" + k, "+", false, 22, value >= row[2])
		cy += 50
	app.draw_line(Vector2(x + 30, y + 296), Vector2(x + width - 30, y + 296), app.LINE, 1)
	cy = y + 325
	for k in SWITCH:
		var on = app.options[k]
		var hover = app.target(Rect2(x + 23, cy - 22, width - 46, 44), "toggle_" + k)
		app.text_at(x + 30, cy + 7, L.t(SWITCH[k]), 18, app.GOLD if hover else app.BONE, app.body, 0, 306)
		app.text_at(x + 395, cy + 6, L.t("menu.on") if on else L.t("menu.off"), 16, app.LOW, app.body, 2)
		var rim = app.GOLD if hover else app.LINE if on else Color("465f64")
		app.panel(Rect2(x + 408, cy - 12, 54, 24), Color("574a33") if on else app.DARK, rim, 4, false)
		app.draw_rect(Rect2(x + (436 if on else 412), cy - 8, 22, 16), app.GOLD if on else app.DIM)
		cy += 45
	app.draw_line(Vector2(x + 30, y + 578), Vector2(x + width - 30, y + 578), app.LINE, 1)
	app.btn(Rect2(x + 29, y + 602, 202, 49), "reset_options", L.t("menu.reset"), false, 18)
	app.btn(Rect2(x + 243, y + 602, 220, 49), "esc", L.t("menu.done"), true, 18)


func _help():
	# On the title screen the live demo is always the small bay. Explain
	# the actual map selected for the player's next game.
	var world_scale: int = app.game.map_data.scale if app.running else app.room.size_scale
	var p = _frame(730, 686, L.t("menu.how_to_play"), L.t("menu.zoom_in_and_select_a_villager"))
	var x = p.x - 302
	var y = p.y + 167
	var rows = [
		["flag", L.t("menu.draw_your_border"), L.t("menu.hold_the_left_mouse_button_and")],
		["food", L.t("menu.found_villages"), L.t("menu.circle_a_resource_icon_to_found")],
		["cards", L.t("menu.collect_sets"), L.t("menu.press_c_three_different_cards_in")],
		["guard", L.t("menu.defend_your_capital"), L.t("menu.call_up_the_militia_when_attacked")],
		[
			"lamp",
			L.t("hud.take_the_beacon"),
			(
				L.t("menu.beacon_rule")
				% [
					app.fmt(app.Game.opening_time(world_scale)),
					app.Game.HOLD,
					app.fmt(app.Game.cumulative_time(world_scale))
				]
			)
		]
	]
	for row in rows:
		app.icon(row[0], x + 4, y + 16, 42)
		app.text_at(x + 44, y, row[1], 22, app.GOLD, app.head)
		app.wrap_text(x + 44, y + 24, row[2], 556, 17, app.BONE, 21)
		y += 84
	app.center(p.x, p.y + 592, L.t("menu.drag_with_the_right_or_middle"), 16, app.LOW, app.body, 656)
	var pause_hint = L.t("menu.space_pause") if app.net.mode == 0 else ""
	app.center(p.x, p.y + 616, pause_hint + L.t("menu.esc_back_f2_toggle_ui_f11"), 16, app.LOW, app.body, 656)
	app.btn(Rect2(p.x - 105, p.y + 630, 210, 39), "esc", L.t("menu.back"), true, 18)


func _join():
	var p = _frame(530, 393, L.t("menu.join_lobby"), L.t("menu.enter_the_host_s_ip_address"))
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
	_action(p, "join_now", L.t("menu.connect"), 222, true)
	_action(p, "esc", L.t("menu.back"), 296)


func _lobby():
	var net = app.net
	var host = net.mode == net.HOST
	var p = _frame(604, 495, L.t("menu.lobby"), net.status)
	var ready = net.player_limit > 0 and net.humans == net.player_limit
	if net.player_limit > 0:
		var map_title = net.map_name
		if map_title.is_empty():
			map_title = L.t("atlas.continents" if net.map_kind == "random" else "atlas." + net.map_kind)
		app.center(p.x, p.y + 181, map_title, 26, app.GOLD, app.head, 530)
		app.center(
			p.x,
			p.y + 215,
			(
				L.t("room.summary")
				% [L.t(Rules.NAMES[net.map_scale]), Rules.towns(net.map_scale), net.bot_count]
			),
			18,
			app.BONE,
			app.body,
			520
		)
		for i in net.player_limit:
			var pos = Vector2(p.x + (i - (net.player_limit - 1) * .5) * 26, p.y + 251)
			app.diamond(pos, 9, app.C[i] if i < net.humans else app.LINE)
			if i >= net.humans:
				app.diamond(pos, 6, app.INK)
	if net.preparing:
		app.center(p.x, p.y + 321, net.load_progress(), 19, app.GOLD, app.bold, 548)
		for i in 5:
			app.diamond(
				Vector2(p.x + (i - 2) * 18, p.y + 354),
				4,
				app.GOLD if i == int(app.time * 4) % 5 else app.LINE
			)
	elif host:
		var caption = (
			L.t("menu.ready_to_start") if ready else L.t("room.waiting") % [net.humans, net.player_limit]
		)
		app.center(p.x, p.y + 291, caption, 17, app.GOLD, app.bold, 556)
		app.center(p.x, p.y + 319, L.t("menu.share_your_ip_with_friends_udp"), 16, app.LOW, app.body, 554)
		_action(p, "begin", L.t("menu.start_match"), 342, true, not ready)
	else:
		app.center(p.x, p.y + 338, L.t("menu.the_host_will_start_the_match"), 19, app.BONE, app.body, 540)
	_action(p, "esc", L.t("menu.leave_lobby"), 409)


func _result():
	var s = app.game.s
	var victory = s.winner == app.me
	var name = L.t("menu.victory") if victory else L.t("menu.defeat")
	var sub = L.t(s.reason) if victory else L.t("menu.capital_lost")
	if not victory and s.winner >= 0:
		sub = L.t("menu.winner") + app.game.title(app.game.capital(s.winner))
	var p = _frame(526, 460, name, sub)
	app.icon("banner", p.x, p.y + 193, 62)
	app.center(p.x, p.y + 275, L.t("menu.match_time") + app.fmt(s.t), 20, app.BONE)
	if app.net.mode == 0:
		_action(p, "solo", L.t("menu.play_again"), 302, true)
	elif s.winner < 0:
		app.center(p.x, p.y + 341, L.t("menu.other_players_are_still_in_the"), 17, app.LOW)
	_action(
		p,
		"leave" if app.net.mode == 1 and s.winner < 0 else "home",
		L.t("menu.main_menu"),
		376,
		app.net.mode != 0
	)


func _leave():
	var label = (
		L.t("menu.all_players_will_be_disconnected_from")
		if app.net.mode == 1
		else L.t("menu.you_won_t_be_able_to")
	)
	var p = _frame(535, 325, L.t("menu.leave_the_match"), label)
	_action(p, "esc", L.t("menu.stay"), 161, true)
	_action(p, "home", L.t("menu.main_menu_2"), 231)


func draw():
	match app.page:
		"title":
			_title()
		"watch":
			app.demo.draw(app)
		"pause":
			_pause()
		"settings":
			_settings()
		"help":
			_help()
		"setup", "network":
			app.room.draw(app)
		"loading":
			app.room.loading(app)
		"join":
			_join()
		"lobby":
			_lobby()
		"result":
			_result()
		"leave":
			_leave()


func handle(key: String):
	if key == "atlas":
		app.atlas.open()
		return
	if app.page == "loading":
		if key == "esc":
			app.room.cancel(app)
		return
	if app.page in ["setup", "network"]:
		app.room.handle(app, key)
		return
	if app.page == "settings":
		if key == "esc":
			app.open_menu(settings_back)
		elif key == "reset_options":
			app.restore_options()
		elif key == "language":
			app.set_option("language", L.next_code())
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
			if app.page == "result":
				app.start_solo()
			else:
				app.room.open(app, false)
		"online":
			app.room.open(app, true)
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
		"join_now":
			app.net.leave()
			app.reset()
			var ok = app.net.join(app.addr.text)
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
				"result":
					if app.net.mode == 1 and app.game.s.winner < 0:
						handle("leave")
					else:
						app.home()
