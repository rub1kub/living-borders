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
	app.citizen = []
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


func invitation(app, menu_center: float):
	_right_edge = menu_center + 205
	var b := Rect2(app.size.x - 300, app.size.y - 78, 276, 53)
	var hover = app.target(b, "watch")
	app.panel(b, Color("0d222bf0"), app.GOLD if hover else app.LINE, 7, false)
	var mid = b.position.y + 27
	app.diamond(Vector2(b.position.x + 23, mid), 6, app.MINT)
	app.text_at(
		b.position.x + 40, mid + 6, L.t("watch.open"), 18, app.GOLD if hover else app.BONE, app.bold, 153
	)
	app.text_at(b.end.x - 17, mid + 6, app.fmt(match_game.s.t), 17, app.LOW, app.body, 2, 61)


func enter(app, p: Vector2, inspect: bool):
	app.open_menu("watch")
	paused = false
	speed_index = 0
	site = app.site_at(p) if inspect else -1
	if site >= 0:
		app.sea.focus = match_game.map_data.sites[site]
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


func keypress(app, key: int) -> bool:
	match key:
		KEY_SPACE:
			handle(app, "watch_pause", Vector2.ZERO)
		KEY_0, KEY_HOME:
			handle(app, "watch_fit", Vector2.ZERO)
		KEY_MINUS, KEY_EQUAL:
			app.sea.rescale(app.size * .5, app.sea.zoom * (.75 if key == KEY_MINUS else 1.34))
		_:
			return false
	return true


func draw(app):
	var s = match_game.s
	var mid: float = app.size.x * .5
	var title := L.t("watch.title") + "   ·   " + str(app.fmt(s.t))
	if s.winner >= 0:
		title = L.t("watch.winner") % match_game.title(match_game.capital(s.winner))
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
		_inspect(app)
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


func _inspect(app):
	var s = match_game.s
	var f: int = s.who[site]
	var color = app.C[f] if f >= 0 else app.GOLD
	var centre: float = app.size.x * .5
	var b := Rect2(centre - 271, app.size.y - 116, 542, 94)
	var detail := L.t("watch.neutral")
	if f >= 0:
		detail = match_game.title(match_game.capital(f))
	if site == Game.BEACON:
		if s.t < match_game.open_at:
			detail = L.t("watch.beacon") % app.fmt(match_game.open_at - s.t)
		elif f >= 0:
			detail += "   ·   " + str(s.held) + " / " + str(Game.HOLD) + L.t("hud.s")
	elif f >= 0:
		detail = L.t("hud.capital") if site == match_game.capital(f) else detail + "   ·   "
		detail += L.t("hud.villagers_deliveries") % [s.villages[site].n, s.villages[site].saved]
	app.panel(b, Color("0d222bf5"), color, 8)
	app.target(b, "block")
	app.diamond(b.position + Vector2(25, 30), 8, color)
	app.text_at(b.position.x + 45, b.position.y + 38, match_game.title(site), 24, color, app.head, 0, 413)
	app.text_at(b.position.x + 25, b.position.y + 72, detail, 17, app.BONE, app.body, 0, 434)
	app.btn(Rect2(b.end.x - 61, b.position.y + 23, 44, 46), "watch_close", "×", false, 23)
