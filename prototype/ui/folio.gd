extends RefCounted
## Menus draw directly over the living archipelago.
const L = preload("res://i18n/catalog.gd")
var preferences = preload("res://ui/preferences.gd").new()
var guide = preload("res://ui/dialog_layout.gd").new()
var app
var history = preload("res://ui/recap.gd").new()
var servers = preload("res://ui/servers.gd").new()
var back_to = "title"
var leave_back = "pause"
var field_ready = false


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
	app.btn(first, "online", L.t("menu.multiplayer"), true, 25)
	for i in [-1, 1]:
		app.diamond(Vector2(x + i * 144, y + 38), 4, Color("8d5b26"))
	app.btn(
		Rect2(x - 170, y + 83, 340, 47),
		"atlas",
		L.t("atlas.map") + "   ·   " + app.atlas.chosen_name() + "   ›",
		false,
		18
	)
	_text_button(x, y + 166, 330, "solo", L.t("room.solo"))
	_text_button(x, y + 223, 330, "rules", L.t("menu.how_to_play"))
	_text_button(x, y + 280, 330, "settings", L.t("menu.settings"))
	var bottom = y + 349
	var c = app.GOLD if app.target(Rect2(x - 90, bottom - 24, 180, 48), "quit") else app.LOW
	app.center(x, bottom + 7, L.t("menu.quit"), 20, c, app.bold, 172)
	app.profile.title(app)
	app.demo.set_menu_edge(x)


func _frame(w, h, title, sub = ""):
	var x = round(app.size.x * .5)
	var y = round((app.size.y - h) * .5)
	if app.running and app.net.mode and app.danger():
		y = maxf(y, minf(89., app.size.y - h - 5.))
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
		450,
		L.t("menu.menu") if live else L.t("hud.paused"),
		L.t("menu.the_match_is_still_running") if live else L.t("menu.the_clock_is_paused")
	)
	_action(p, "resume", L.t("menu.resume"), 154, true)
	_action(p, "rules", L.t("menu.how_to_play"), 222)
	_action(p, "settings", L.t("menu.settings"), 290)
	_action(p, "leave", L.t("menu.leave_match"), 358)


func _help():
	# On the title screen the live demo is always the small bay. Explain
	# the actual map selected for the player's next game.
	var world_scale: int = app.game.map_data.scale if app.running else app.room.size_scale
	var beacon = app.game.s.beacon if app.running else app.room.beacon
	var rect: Rect2 = guide.popup(app, L.t("menu.how_to_play"), 793, 672)
	var p := Vector2(rect.get_center().x, rect.position.y)
	guide.center(p.x, p.y + 94, L.t("menu.control_map"), 19, app.BONE, app.body, 729)
	var x = p.x - 336
	var y = p.y + 142
	var rows = [
		["flag", L.t("menu.draw_your_border"), L.t("menu.hold_the_left_mouse_button_and")],
		["food", L.t("menu.found_villages"), L.t("menu.place_town")],
		["cards", L.t("menu.collect_sets"), L.t("menu.combine_cards")],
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
	if not beacon:
		var teams = app.game.s.teams if app.running else app.room.team_mode() > 0
		rows[-1] = ["banner", L.t("room.capitals"), L.t("teams.capital_hint" if teams else "room.capital_hint")]
	for row in rows:
		guide.icon(row[0], x + 4, y + 16, 42)
		guide.text_at(x + 44, y, row[1], 22, app.GOLD, app.head)
		guide.wrap_text(x + 44, y + 24, row[2], 625, 18, app.BONE, 22)
		y += 84
	guide.center(p.x, p.y + 565, L.t("menu.drag_with_the_right_or_middle"), 16, app.LOW, app.body, 656)
	guide.center(p.x, p.y + 591, app.hotkeys.help(app.net.mode == 0), 16, app.LOW, app.body, 656)
	guide.btn(Rect2(p.x - 105, p.y + 608, 210, 45), "esc", L.t("menu.back"), true, 18)


func _join():
	var online: bool = app.directory.configured
	var message := L.t("directory.entry" if online else "directory.ip")
	var p = _frame(596, 477, message, L.t("directory.hint" if online else "directory.ip_hint"))
	if app.addr.placeholder_text != message:
		app.addr.placeholder_text = message
	app.addr.position = p + Vector2(-178, 148)
	app.addr.size = Vector2(356, 52)
	app.profile.draw(app, Rect2(p + Vector2(-178, 246), Vector2(356, 48)), true)
	if not field_ready:
		field_ready = true
		app.addr.text_submitted.connect(
			func(_t):
				if app.page == "join":
					handle("join_now")
		)
	_action(p, "join_now", L.t("menu.connect"), 315, true)
	_action(p, "esc", L.t("menu.back"), 387)


func _result():
	var g = app.game
	var s = g.s
	var victory: bool = g.won(app.me)
	var beacon: bool = s.reason == "event.beacon_held"
	var total: bool = s.t >= g.cumulative_at
	var held := L.t("result.total" if total else "result.streak") % s.held
	# The player can be knocked out long before somebody else wins the match.
	var target: int = app.me
	if victory and not beacon and not s.teams:
		for seat in s.defeats:
			var clash: Dictionary = s.defeats[seat]
			if clash.at == s.t and clash.f == app.me:
				target = seat
				break
	var fight: Dictionary = s.defeats.get(target, {})
	var lead := L.t("menu.capital_lost")
	var detail: String = L.t("menu.match_time") + app.fmt(s.t)
	var score := L.t("event.last_capital")
	var info := L.t("menu.other_players_are_still_in_the")
	var tip := ""
	var accent: Color = app.GOLD
	if s.teams and s.winner >= 0:
		fight = {}
		accent = app.MINT if victory else app.RED
		lead = L.t("teams.winner") % [s.sides[s.winner] + 1]
		score = L.t("event.last_team") if not beacon else held
		info = L.t("result.beacon") % g.country(s.winner) if beacon else L.t("teams.win" if victory else "teams.lose")
	elif fight:
		accent = app.C[fight.f]
		lead = L.t("result.last_taken") if victory else L.t("result.capital_taken") % g.country(fight.f)
		var origin: String = g.title(fight.from)
		detail = L.t("result.route") % [app.fmt(fight.at), origin, g.title(g.capital(target))]
		if victory:
			info = L.t("result.standing") % g.country(app.me)
		else:
			info = L.t("teams.other_alive" if s.teams and g.side_alive(app.me) > 0 else "result.eliminated")
			if s.winner >= 0:
				var reason := L.t("hud.beacon") + "   " + held if beacon else L.t(s.reason)
				info = L.t("menu.winner") + g.country(s.winner) + "   ·   " + reason
			# A basic capital has 5 defence. Do not promise a comeback from
			# militia (+2) and an outpost (+2) when that would not be enough.
			if fight.power > 9:
				tip = L.t("result.interrupt")
			elif fight.defence <= 5 and fight.power <= 7:
				tip = L.t("result.militia")
			else:
				tip = L.t("result.fortify")
	elif beacon:
		accent = app.C[s.winner]
		lead = L.t("result.beacon") % g.country(s.winner)
		score = held
		info = L.t("result.total_rule" if total else "result.streak_rule") % app.fmt(g.cumulative_at)
		tip = L.t("result.beacon_supply" if victory else "result.beacon_tip")
	elif s.winner >= 0:
		accent = app.C[s.winner]
		lead = L.t("menu.winner") + g.country(s.winner)
		info = L.t("result.standing") % g.country(s.winner)
	var h := 456 if tip else 420
	# Leave room for full player names on small displays without tiny text.
	var w := clampf(436. / app.get_viewport_transform().y.y, 744., 1070.)
	var heading = L.t("menu.victory" if victory else "menu.defeat")
	if s.teams and s.winner < 0 and g.side_alive(app.me) > 0:
		heading = L.t("menu.capital_lost")
	var p: Vector2 = _frame(w, h, heading)
	if app.recap.ended and app.recap.samples:
		app.btn(Rect2(p.x + w*.5 - 183, p.y + 28, 151, 42), "recap", L.t("recap.title"), false, 17)
	app.center(p.x, p.y + 133, lead, 27, accent, app.bold, w - 64)
	app.center(p.x, p.y + 168, detail, 21, app.LOW, app.body, w - 64)
	app.draw_colored_polygon(app.shape(Rect2(p.x - 277, p.y + 193, 554, 64), 8), app.DARK)
	if fight:
		var attack := L.t("result.attack") % fight.power
		var defence := L.t("result.defence") % fight.defence
		app.center(p.x - 137, p.y + 234, attack, 25, accent, app.bold, 226)
		app.center(p.x, p.y + 234, ">", 26, app.GOLD, app.bold)
		app.center(p.x + 137, p.y + 234, defence, 25, app.BONE, app.bold, 226)
	else:
		var width: float = app.bold.get_string_size(score, 0, -1, app.font_pixels(26)).x
		app.icon("lamp" if beacon else "banner", p.x - minf(width * .5, 225.) - 7., p.y + 225, 41)
		app.center(p.x + 26, p.y + 234, score, 26, app.BONE, app.bold, 450)
	app.center(p.x, p.y + 296, info, 21, app.BONE, app.body, w - 64)
	if tip:
		app.center(p.x, p.y + 330, tip, 20, app.LOW, app.body, w - 64)
	if app.net.mode == 0:
		app.btn(Rect2(p.x - 296, p.y + h - 88, 285, 54), "home", L.t("menu.main_menu"))
		app.btn(Rect2(p.x + 11, p.y + h - 88, 285, 54), "solo", L.t("menu.play_again"), true)
	else:
		var action := "leave" if app.net.mode == 1 and s.winner < 0 else "home"
		if s.winner < 0:
			app.btn(Rect2(p.x - 296, p.y + h - 88, 285, 54), action, L.t("menu.main_menu"))
			app.btn(Rect2(p.x + 11, p.y + h - 88, 285, 54), "observe_match", L.t("result.to_map"), true)
		else:
			_action(p, action, L.t("menu.main_menu"), h - 88, true)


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
	if app.page in ["result", "profile"] and history.open:
		history.draw(app)
		return
	match app.page:
		"title":
			_title()
		"profile":
			app.profile.editor(app)
		"watch":
			app.demo.draw(app)
		"pause":
			_pause()
		"settings":
			preferences.draw(app)
		"help":
			_help()
		"setup", "network":
			app.room.draw(app)
		"loading":
			app.room.loading(app)
		"join":
			_join()
		"lobby":
			servers.draw_lobby(app)
		"servers":
			servers.draw(app)
		"connecting":
			var pos = _frame(548, 262, L.t("directory.label"), app.directory.status)
			_action(pos, "esc", L.t("menu.back"), 165)
		"result":
			_result()
		"leave":
			_leave()


func handle(key: String):
	if key == "recap" and app.page == "result":
		history.show(app.recap)
		return
	if key == "recap_last" and app.page == "profile":
		var saved = preload("res://recap.gd").new()
		if saved.read_local(app.game):
			history.show(saved)
			app.profile.field.release_focus()
			app.profile.field.visible = false
		else:
			app.toast(L.t("recap.failed"))
		return
	if app.page == "profile":
		app.profile.handle(app, key)
		return
	if app.page == "title" and key == "profile":
		app.profile.open(app)
		return
	if app.page == "title" and key == "steam_join" and app.steam.pending:
		app.addr.text = app.steam.pending
		app.steam.pending = ""
		app.open_menu("join")
		return
	if app.page == "connecting":
		if key == "esc":
			app.directory.open(app)
		return
	if app.page == "servers":
		match key:
			"server_create":
				app.directory.stop()
				app.room.open(app, true)
			"server_prev", "server_next":
				servers.page_by(-1 if key == "server_prev" else 1)
			"server_refresh":
				app.directory.refresh()
			"join_page":
				app.directory.stop()
				app.open_menu("join")
				app.addr.call_deferred("grab_focus")
			"esc":
				app.home()
			_:
				if key.begins_with("server_join_"):
					app.directory.join(app, key.trim_prefix("server_join_"))
		return
	if app.page == "lobby" and servers.handle_lobby(app, key):
		return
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
		preferences.handle(app, key)
		return
	match key:
		"solo":
			if app.page == "result":
				app.start_solo()
			else:
				app.room.open(app, false)
		"online":
			servers.offset = 0
			app.directory.open(app)
		"invite":
			if app.page == "lobby":
				app.directory.invite(app)
		"rules":
			back_to = app.page
			app.open_menu("help")
		"settings":
			preferences.open(app.page)
			app.open_menu("settings")
		"observe_match":
			app.observe_match()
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
			app.directory.join(app, app.addr.text)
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
					app.directory.open(app)
				"lobby":
					app.net.leave()
					app.directory.open(app)
				"result":
					if app.net.mode == 1 and app.game.s.winner < 0:
						handle("leave")
					else:
						app.home()
