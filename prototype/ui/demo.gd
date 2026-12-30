extends RefCounted
## The bay on the title screen is a local game with four AI seats.
## It never opens a network peer, owns a lobby slot or calls player actions.
const Game = preload("res://game.gd")
const L = preload("res://i18n/catalog.gd")
const BOTS := [0, 1, 2, 3]
const SPEEDS := [1, 2, 4]
const RESULT_SECONDS := 4.5
var match_game
var site := -1
var paused := false
var speed_index := 0
var _fraction := 0.
var _finished := 0.
var _right_edge := INF


func setup(app):
	match_game = app.game
	_warm_start(app)


func _warm_start(app):
	# The first frame already shows real travellers. Advance the same rules
	# as normal gameplay instead of assigning arbitrary ownership.
	match_game.s.beacon = false
	for tick in 47:
		match_game.tick(BOTS)
	_finished = 0.
	_fraction = 0.
	site = -1
	app.game = match_game
	app.frac = 0.


func show_title(app):
	if app.game != match_game:
		app.chosen_world = match_game.map_data
		app.game = match_game
		app.me = 0
		if app.sea.map_data != match_game.map_data:
			app.sea.set_world(match_game.map_data)
	app.sea.reset_camera()
	app.frac = _fraction
	app.selected = -1
	app.moving = -1
	app.running = false
	app.hidden_hud = false
	paused = false
	speed_index = 0
	site = -1


func advance(app, dt: float):
	if paused or app.game != match_game or app.running or app.net.mode != app.net.SOLO:
		return
	if DisplayServer.get_name() != "headless" and app.get_window().mode == Window.MODE_MINIMIZED:
		return
	if match_game.s.winner >= 0:
		_finished += minf(dt, .25)
		if _finished >= RESULT_SECONDS:
			match_game = Game.new(0, match_game.map_data)
			_warm_start(app)
			app.sea.reset_camera()
		return
	var rate: float = SPEEDS[speed_index] if app.page == "watch" else 1.5
	_fraction += minf(dt, .25) * rate
	while _fraction >= 1.:
		_fraction -= 1.
		match_game.tick(BOTS)
		if match_game.s.winner >= 0:
			_fraction = 0.
			break
	app.frac = _fraction


func open_water(p: Vector2) -> bool:
	return p.x >= _right_edge


func set_menu_edge(menu_center: float):
	_right_edge = menu_center + 205


func enter(app, p: Vector2, inspect: bool):
	app.open_menu("watch")
	paused = false
	speed_index = 0
	site = app.site_at(p) if inspect else -1
	if site >= 0:
		app.sea.focus = match_game.positions[site]
		app.sea.zoom = 1.65
		app.sea.change()


func handle(app, key: String, p: Vector2):
	match key:
		"esc", "watch_back":
			app.open_menu("title")
		"watch_pause":
			paused = not paused
		"watch_speed":
			speed_index = (speed_index + 1) % SPEEDS.size()
			paused = false
		"watch_fit":
			site = -1
			app.sea.reset_camera()
		"watch_close":
			site = -1
		"":
			var id: int = app.site_at(p)
			site = -1 if site == id else id


func keypress(app, action: String) -> bool:
	match action:
		"pause", "speed":
			handle(app, "watch_" + action, Vector2.ZERO)
		"normal", "home":
			handle(app, "watch_fit", Vector2.ZERO)
		"minus", "plus":
			app.sea.rescale(app.size * .5, app.sea.zoom * (.75 if action == "minus" else 1.34))
		_:
			return false
	return true


func draw(app):
	var s = match_game.s
	var mid: float = app.size.x * .5
	var title := L.t("watch.title") + "   ·   " + str(app.fmt(s.t))
	if s.winner >= 0:
		title = L.t("watch.winner") % match_game.country(s.winner)
	var b := Rect2(mid - 200, 20, 400, 53)
	app.panel(b, Color("0d222bee"), app.LINE, 6, false)
	app.center(mid, 54, title, 21, app.GOLD if s.winner >= 0 else app.BONE, app.head, 378)
	app.btn(Rect2(22, 20, 150, 53), "watch_back", L.t("watch.back"), false, 19)
	app.btn(Rect2(app.size.x - 292, 20, 140, 53), "watch_fit", L.t("watch.fit"), false, 18)
	app.btn(Rect2(app.size.x - 144, 20, 56, 53), "watch_pause", "", paused)
	var c := Vector2(app.size.x - 116, 46)
	if paused:
		app.draw_colored_polygon(
			PackedVector2Array([c + Vector2(-6, -9), c + Vector2(8, 0), c + Vector2(-6, 9)]), app.DARK
		)
	else:
		for x in [-6, 2]:
			app.draw_rect(Rect2(c + Vector2(x, -8), Vector2(4, 16)), app.BONE)
	app.btn(Rect2(app.size.x - 80, 20, 58, 53), "watch_speed", "×" + str(SPEEDS[speed_index]), false, 19)
	if site >= 0:
		inspect(app, match_game, site, "watch_close")
		return
	var text := ""
	if s.log and s.t - s.log[0][0] <= 6 and app.options.notices:
		text = match_game.event_text(s.log[0])
	elif app.options.hints:
		text = L.t("watch.hint")
	if text:
		var width := clampf(
			app.body.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, app.font_pixels(17)).x + 48,
			170,
			750
		)
		app.panel(Rect2(mid - width * .5, app.size.y - 70, width, 48), Color("0b2029e8"), app.LINE, 5, false)
		app.center(mid, app.size.y - 40, text, 17, app.BONE, app.body, width - 26)


func inspect(app, game, i: int, close_key: String):
	var s = game.s
	var f: int = s.who[i]
	var color = app.C[f] if f >= 0 else app.GOLD
	var centre: float = app.size.x * .5
	var b := Rect2(centre - 271, app.size.y - 116, 542, 94)
	var title: String = game.title(i)
	var detail := L.t("watch.neutral")
	if f >= 0:
		detail = game.country(f)
	if i == Game.BEACON:
		if s.t < game.open_at:
			detail = L.t("watch.beacon") % app.fmt(game.open_at - s.t)
		elif f >= 0:
			detail += "   ·   " + str(s.held) + " / " + str(Game.HOLD) + L.t("hud.s")
	elif f >= 0:
		var stats := L.t("hud.villagers_deliveries") % [s.villages[i].n, s.villages[i].saved]
		detail = stats if detail == title else detail + "   ·   " + stats
	app.panel(b, Color("0d222bf5"), color, 8)
	app.target(b, "block")
	var inset := 25
	if f >= 0:
		app.sea.draw_banner(app, f, Rect2(b.position + Vector2(25, 20), Vector2(35, 21)))
		inset = 72
	elif i == Game.BEACON:
		app.icon("lamp", b.position.x + 38, b.position.y + 28, 30)
		inset = 65
	app.text_at(b.position.x + inset, b.position.y + 38, title, 24, color, app.head, 0, 459 - inset)
	app.text_at(b.position.x + 25, b.position.y + 72, detail, 17, app.BONE, app.body, 0, 434)
	app.btn(Rect2(b.end.x - 61, b.position.y + 23, 44, 46), close_key, "×", false, 23)
