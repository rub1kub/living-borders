extends RefCounted
## Menus draw directly over the living archipelago.
const L = preload("res://i18n/catalog.gd")
const PANEL_WIDTH := 492
const TRACK_INSET := 42
const TRACK_WIDTH := PANEL_WIDTH - 2 * TRACK_INSET
const ADJUST = {
	"ui": ["menu.ui_scale", 65, 110, 5],
	"text": ["menu.text_size", 90, 115, 5],
	"soft": ["menu.image_softness", 0, 100, 5]
}
const LEVELS = {
	"volume": ["menu.volume", 0, 100, 10],
	"effects": ["menu.effects", 0, 100, 5],
	"music": ["menu.music", 0, 100, 5],
	"ambience": ["menu.ambience", 0, 100, 5],
	"voice": ["voice.volume", 0, 100, 5]
}
const SWITCH = {
	"names": "menu.map_labels",
	"floaters": "menu.floaters",
	"hints": "menu.tips",
	"notices": "menu.news_and_events",
	"day": "menu.day_and_night_cycle",
	"life": "menu.wildlife"
}
var app
var servers = preload("res://ui/servers.gd").new()
var back_to = "title"
var leave_back = "pause"
var field_ready = false
var settings_back = "title"
var audio_tab := false
var discord_tab := false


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


func _panel_x() -> float:
	if app.running:
		return roundf(app.size.x - PANEL_WIDTH - 30)
	return roundf(clampf(app.size.x * .211, 272., 421.) - PANEL_WIDTH * .5)


func _settings():
	var x := _panel_x()
	var y := roundf((app.size.y - 680) * .5)
	if not app.running:
		_fog(0, x + PANEL_WIDTH, Color("081c24e0"), Color("081c2480"))
		_fog(x + PANEL_WIDTH, x + PANEL_WIDTH + 276, Color("081c2480"), Color("081c2400"))
	app.target(Rect2(Vector2.ZERO, app.size), "block")
	var b := Rect2(x, y, PANEL_WIDTH, 680)
	app.panel(b, Color("10252efc"), app.LINE, 10)
	app.stroke(b.grow(-5), Color("354747"), 7)
	app.text_at(x + 30, y + 52, L.t("menu.settings"), 37, app.BONE, app.head, 0, 203)
	app.btn(Rect2(x + 248, y + 18, 158, 42), "language", L.t("common.language"), false, 17)
	app.btn(Rect2(x + 420, y + 18, 46, 42), "esc", "×", false, 23)
	var desktop := OS.get_name() in ["Windows", "Linux", "macOS"]
	var width := 139 if desktop else 211
	app.btn(Rect2(x + 29, y + 78, width, 44), "settings_game", L.t("menu.game_tab"), not audio_tab and not discord_tab, 17)
	app.btn(Rect2(x + (177 if desktop else 252), y + 78, width, 44), "settings_audio",
		L.t("menu.audio_tab"), audio_tab, 17)
	if desktop:
		app.btn(Rect2(x + 324, y + 78, width, 44), "settings_discord", "Discord", discord_tab, 17)
	if discord_tab and desktop:
		_discord(x, y)
	elif audio_tab:
		_switch(x, y + 158, "sound", L.t("menu.all_sounds"))
		_switch(x, y + 202, "mic", L.t("voice.switch"))
		_divider(x, y + 228)
		var cy := y + 256
		for k in LEVELS:
			_level(x, cy, k)
			cy += 68
	else:
		var cy := y + 162
		for k in ADJUST:
			_adjust(x, cy, k, ADJUST[k], app.options[k])
			cy += 50
		_divider(x, y + 297)
		cy = y + 328
		for k in SWITCH:
			_switch(x, cy, k, L.t(SWITCH[k]))
			cy += 44
	_divider(x, y + 581)
	app.btn(Rect2(x + 29, y + 602, 202, 49), "reset_options", L.t("menu.reset"), false, 18)
	app.btn(Rect2(x + 243, y + 602, 220, 49), "esc", L.t("menu.done"), true, 18)


func _discord(x: float, y: float):
	_switch(x, y + 163, "discord", L.t("presence.switch"))
	_divider(x, y + 194)
	var state: String = app.discord.status if app.options.discord else "off"
	app.diamond(Vector2(x + 38, y + 230), 6, app.MINT if state in ["active", "connected"] else app.LOW)
	app.text_at(x + 57, y + 237, L.t("presence." + state), 19, app.BONE, app.bold, 0, 392)
	app.wrap_text(x + 30, y + 274, L.t("presence.privacy"), 432, 17, app.LOW, 23)
	_divider(x, y + 351)
	app.text_at(x + 30, y + 394, L.t("presence.overlay"), 23, app.GOLD, app.head, 0, 422)
	var info := "presence.windows" if OS.get_name() == "Windows" else "presence.unsupported"
	app.wrap_text(x + 30, y + 428, L.t(info), 428, 17, app.BONE, 23)
	app.btn(Rect2(x + 29, y + 509, 434, 45), "overlay_help", L.t("presence.help"), false, 17)


func _divider(x, y):
	app.draw_line(Vector2(x + 30, y), Vector2(x + PANEL_WIDTH - 30, y), app.LINE)


func _adjust(x, y, k, row, value: int):
	app.text_at(x + 30, y + 7, L.t(row[0]), 18, app.BONE, app.body, 0, 242)
	app.btn(Rect2(x + 279, y - 21, 46, 42), "less_" + k, "−", false, 22, value <= row[1])
	app.center(x + 371, y + 7, str(value) + "%", 19, app.GOLD, app.bold, 81)
	app.btn(Rect2(x + 417, y - 21, 46, 42), "more_" + k, "+", false, 22, value >= row[2])


func _switch(x, y, k, caption):
	var on: bool = app.options[k]
	var hover = app.target(Rect2(x + 23, y - 22, PANEL_WIDTH - 46, 44), "toggle_" + k)
	app.text_at(x + 30, y + 7, caption, 18, app.GOLD if hover else app.BONE, app.body, 0, 306)
	app.text_at(x + 395, y + 6, L.t("menu.on") if on else L.t("menu.off"), 16, app.LOW, app.body, 2)
	var rim = app.GOLD if hover else app.LINE if on else Color("465f64")
	app.panel(Rect2(x + 408, y - 12, 54, 24), Color("574a33") if on else app.DARK, rim, 4, false)
	app.draw_rect(Rect2(x + (436 if on else 412), y - 8, 22, 16), app.GOLD if on else app.DIM)


func _level_at(k: String, px: float) -> int:
	var step: int = LEVELS[k][3]
	var amount := clampf((px - _panel_x() - TRACK_INSET) / TRACK_WIDTH, 0., 1.)
	return roundi(amount * 100. / step) * step


func _level(x, y, k: String):
	var key := "level_" + k
	var hover = app.target(Rect2(x + 29, y + 21, 434, 26), key)
	var dragging: bool = app.pressed and app.pressed_id == key
	var value: int = _level_at(k, app.pointer.x) if dragging else app.options[k]
	_adjust(x, y, k, LEVELS[k], value)
	var fill := roundi(TRACK_WIDTH * value * .01)
	var start := Vector2(x + TRACK_INSET, y + 34)
	var tone = app.GOLD if app.options.sound else app.DIM
	app.draw_rect(Rect2(start - Vector2(0, 2), Vector2(TRACK_WIDTH, 4)), Color("385255"))
	if fill:
		app.draw_rect(Rect2(start - Vector2(0, 2), Vector2(fill, 4)), tone)
	app.diamond(start + Vector2(fill, 0), 10 if dragging or hover else 8, app.BONE if hover else tone)


# Preview on drag, save once on release even when the pointer is outside.
func set_level(key: String, px: float):
	var k := key.trim_prefix("level_")
	if audio_tab and LEVELS.has(k):
		app.set_option(k, _level_at(k, px))


func _help():
	# On the title screen the live demo is always the small bay. Explain
	# the actual map selected for the player's next game.
	var world_scale: int = app.game.map_data.scale if app.running else app.room.size_scale
	var beacon = app.game.s.beacon if app.running else app.room.beacon
	var p = _frame(758, 662, L.t("menu.how_to_play"), L.t("menu.zoom_in_and_select_a_villager"))
	var x = p.x - 302
	var y = p.y + 166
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
		app.icon(row[0], x + 4, y + 16, 42)
		app.text_at(x + 44, y, row[1], 22, app.GOLD, app.head)
		app.wrap_text(x + 44, y + 24, row[2], 556, 17, app.BONE, 21)
		y += 80
	app.center(p.x, p.y + 572, L.t("menu.drag_with_the_right_or_middle"), 16, app.LOW, app.body, 656)
	var pause_hint = L.t("menu.space_pause") if app.net.mode == 0 else ""
	app.center(p.x, p.y + 596, pause_hint + L.t("menu.esc_back_f2_toggle_ui_f11"), 16, app.LOW, app.body, 656)
	app.btn(Rect2(p.x - 105, p.y + 608, 210, 39), "esc", L.t("menu.back"), true, 18)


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
		elif key in ["settings_game", "settings_audio", "settings_discord"]:
			audio_tab = key == "settings_audio"
			discord_tab = key == "settings_discord"
		elif key == "overlay_help" and discord_tab:
			OS.shell_open("https://support.discord.com/hc/articles/217659737")
		elif key == "reset_options":
			app.restore_options()
		elif key == "language":
			app.set_option("language", L.next_code())
		elif key.begins_with("toggle_"):
			var k = key.trim_prefix("toggle_")
			if (audio_tab and k in ["sound", "mic"]) or (discord_tab and k == "discord") or (
				not audio_tab and not discord_tab and SWITCH.has(k)
			):
				app.set_option(k, not app.options[k])
		elif key.begins_with("less_") or key.begins_with("more_"):
			var k = key.substr(5)
			var rows = LEVELS if audio_tab else ADJUST
			if rows.has(k):
				var row = rows[k]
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
			servers.offset = 0
			app.directory.open(app)
		"invite":
			if app.page == "lobby":
				app.directory.invite(app)
		"rules":
			back_to = app.page
			app.open_menu("help")
		"settings":
			settings_back = app.page
			audio_tab = false
			discord_tab = false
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
