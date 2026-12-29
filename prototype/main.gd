extends Control
const L = preload("res://i18n/catalog.gd")

const Game = preload("res://game.gd")
const Sea = preload("res://sea.gd")
const C = Sea.INKS
const INK = Color("10232a")
const DARK = Color("0a181f")
const LINE = Color("786849")
const GOLD = Color("ebc57c")
const BONE = Color("ffefd2")
const LOW = Color("afc2bc")
const DIM = Color("81948e")
const RED = Color("ff9b7d")
const MINT = Color("bad6a3")
var overview = preload("res://ui/overview.gd").new()
const Room = preload("res://ui/room.gd")
var room = Room.new()
var demo = preload("res://ui/demo.gd").new()
var _remote_build: Thread
var chosen_world = Game.World.new()
var game
var sea = Sea.new()
var atlas = preload("res://ui/atlas.gd").new()
var soft_light = preload("res://soft_light.gd").new()
var claim_preview = PackedInt32Array()
var line_points = PackedVector2Array()
var quote = {}
var sketching = false
var pan_button = 0
var quoted_at = -1
var last_preview_ms = 0
var net
var menu
var me = 0
var running = false
var speed = 1
var paused = false
var time = 0.
var frac = 0.
var page = "title"
var partner = -1
var diplomacy = preload("res://ui/diplomacy.gd").new()
var selected = -1
var assault_extra := 0
var moving = -1
var popup = ""
var notice = ""
var until = 0.
var pointer = Vector2(-1, -1)
var down = Vector2.ZERO
var drag = false
var pressed = false
var pressed_id = ""
var buttons = []
var icons = {}
var pics = []
const Fonts = preload("res://fonts/typefaces.gd")
var body := Fonts.body
var bold := Fonts.bold
var serif := Fonts.serif
var head := Fonts.head
var sounds = {}
var music = AudioStreamPlayer.new()
var mic = preload("res://ui/voice_panel.gd").new()
var song_played := false
var muted := false
var last_yard := -45.
var nickname := ""
var profile = preload("res://ui/profile.gd").new()
var army = preload("res://ui/army.gd").new()
var builder = preload("res://ui/construction.gd").new()
var deliveries = preload("res://ui/deliveries.gd").new()
var last_alert := -1
var last_attack := -1
var audible = true
var last_sound = -1.
const DEFAULTS = {
	"language": "ru",
	"ui": 80,
	"text": 100,
	"soft": 65,
	"volume": 80,
	"names": true,
	"floaters": true,
	"nickname": "",
	"effects": 65,
	"ambience": 0,
	"music": 25,
	"mic": false,
	"voice": 70,
	"hints": true,
	"notices": true,
	"day": true,
	"life": true,
	"sound": true
}
const PREFS = "user://interface.cfg"
var options = DEFAULTS.duplicate()
var citizen = []
var hidden_hud = false
var last_move_sound = -1.


func load_options():
	var prefs = ConfigFile.new()
	if prefs.load(PREFS) == OK:
		for k in DEFAULTS:
			var value = prefs.get_value("interface", k, DEFAULTS[k])
			if typeof(value) == typeof(DEFAULTS[k]):
				options[k] = value
	options.ui = clampi(options.ui, 65, 110)
	options.text = clampi(options.text, 90, 115)
	options.soft = clampi(options.soft, 0, 100)
	for key in ["volume", "music", "effects", "ambience", "voice"]:
		options[key] = clampi(options[key], 0, 100)
	apply_options()


func apply_options():
	if L.current != options.language:
		notice = ""
	options.language = L.select(options.language)
	if is_instance_valid(addr):
		addr.placeholder_text = L.t("common.host_ip")
	audible = options.sound
	if is_inside_tree():
		for child in get_children():
			if child is AudioStreamPlayer and child.has_meta("channel"):
				var channel = child.get_meta("channel")
				child.volume_db = child.get_meta("base_db") + gain(channel) if audible else -80.
	nickname = Game.clean_name(options.nickname)
	if nickname.is_empty():
		nickname = L.t("room.player")
	soft_light.set_softness(options.soft)
	get_window().content_scale_size = Vector2i((Vector2(1440, 840) * 100. / float(options.ui)).round())
	if is_inside_tree():
		queue_redraw()


func set_option(k, v):
	options[k] = v
	var prefs = ConfigFile.new()
	for setting in options:
		prefs.set_value("interface", setting, options[setting])
	prefs.save(PREFS)
	apply_options()


func set_nickname(value: String):
	set_option("nickname", Game.clean_name(value))


func restore_options():
	var saved_name = options.nickname
	options = DEFAULTS.duplicate()
	options.nickname = saved_name
	set_option("ui", 80)


func gain(channel: String):
	return linear_to_db(maxf(.0001, float(options.volume) * options[channel] / 10000.))


var addr: LineEdit
var last_deal = 0
var last_sets := [0, 0, 0]
var last_tick = 0
var old_log = []
var was_alive = true
var last_result = false
var spectating := false
var followed := -1
var fingers = {}
var last_touch = 0.
var pinch = false


func _exit_tree():
	mic.stop()
	room.shutdown()
	if _remote_build != null:
		_remote_build.wait_to_finish()
		_remote_build = null


func _ready():
	load_options()
	# Keep the title responsive. The full match and terrain are built on launch.
	room.setup()
	game = Game.new(0, chosen_world)
	demo.setup(self)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	icons["crest"] = preload("res://art/priliv.png")
	for k in ["food", "wood", "guard", "cards", "flag", "banner", "lamp", "ice", "leaf", "bell"]:
		icons[k] = load("res://art/icons/" + k + ".png")
	for i in 9:
		pics.append(load("res://art/cards/%d.png" % i))
	add_child(sea)
	sea.setup(self)
	add_child(soft_light)
	net = load("res://net.gd").new()
	add_child(net)
	net.app = self
	menu = load("res://ui/folio.gd").new()
	menu.app = self
	atlas.setup(self)
	addr = LineEdit.new()
	addr.visible = false
	addr.placeholder_text = L.t("common.host_ip")
	addr.alignment = HORIZONTAL_ALIGNMENT_CENTER
	addr.add_theme_font_override("font", body)
	addr.add_theme_font_size_override("font_size", 21)
	addr.max_length = 64
	addr.context_menu_enabled = false
	add_child(addr)
	profile.setup(self)
	set_audio()
	get_window().focus_exited.connect(mic.stop)
	get_viewport().size_changed.connect(layout)
	layout()


func layout():
	sea.change()
	sea.queue_redraw()
	queue_redraw()


func set_audio():
	muted = OS.get_cmdline_user_args().has("--silent")
	add_child(music)
	if muted:
		return
	music.stream = preload("res://audio/tide.ogg")
	music.volume_db = -70.
	for key in ["wood", "paper", "bell", "ice"]:
		var path = "res://audio/" + key + ".wav"
		if ResourceLoader.exists(path):
			sounds[key] = load(path)


func mix_audio(dt):
	if muted:
		return
	var hear = audible and options.volume > 0
	var menu_music = hear and not running and options.music > 0 and page != "watch"
	if menu_music and not song_played:
		song_played = true
		music.play()
	if music.playing and menu_music:
		music.stream_paused = false
		music.volume_db = move_toward(music.volume_db, gain("music") + 3., dt * 45.)
	elif music.playing and not music.stream_paused:
		music.volume_db = move_toward(music.volume_db, -80., dt * 45.) if hear and options.music > 0 else -80.
		if music.volume_db <= -78.:
			music.stream_paused = true
	if not hear or options.ambience <= 0 or not running or paused or page or sea.detail < 1.25:
		return
	# Only work in a visible yard makes a sound. No looping bed.
	if time - last_yard > 18.:
		for i in sea.visible_sites:
			if game.s.who[i] < 0 or i == Game.BEACON:
				continue
			var v = game.s.villages[i]
			if v.alert < 0 and (game.s.t - v.last < 3 or game.job_at(i).get("kind", -1) == Game.BUILD):
				play_fx("wood", true, "ambience")
				last_yard = time
				break


func play_fx(k, is_move = false, channel = "effects"):
	if muted or not audible or not options.volume or not options[channel] or not sounds.has(k):
		return
	if k != "bell" and (time - last_sound < .18 or is_move and time - last_move_sound < .4):
		return
	if is_move:
		last_move_sound = time
	last_sound = time
	var a = AudioStreamPlayer.new()
	add_child(a)
	a.stream = sounds[k]
	a.set_meta("channel", channel)
	a.set_meta("base_db", -18. if is_move else -12.)
	a.volume_db = a.get_meta("base_db") + gain(channel)
	a.pitch_scale = randf_range(.84, .95) if is_move else randf_range(.985, 1.015)
	a.finished.connect(a.queue_free)
	a.play()


func now():
	return game.s.t + frac


func toast(msg):
	notice = msg
	until = time + 3.4


func reset(ready_image: Image = null):
	mic.stop()
	clear_claim()
	builder.close()
	deliveries.clear()
	last_alert = -1
	last_attack = -1
	citizen = []
	hidden_hud = false
	game = Game.new(0, chosen_world)
	game.set_nick(0, nickname)
	game.s.beacon = room.beacon
	if sea.map_data != chosen_world:
		sea.set_world(chosen_world, ready_image)
	frac = 0.
	me = 0
	last_tick = 0
	last_deal = 0
	last_sets = [0, 0, 0]
	was_alive = true
	last_result = false
	spectating = false
	followed = -1
	old_log = []
	partner = -1
	running = false
	paused = false
	speed = 1
	selected = -1
	moving = -1
	popup = ""
	sea.reset_camera()
	notice = ""
	layout()


func start_solo():
	room.launch(self, false)


func receive_world(payload: Dictionary) -> bool:
	var ticket: int = net.load_id
	while _remote_build != null:
		await get_tree().process_frame
		if ticket != net.load_id:
			return false
	_remote_build = Thread.new()
	var task := Room.decode.bind(payload)
	var result: Dictionary
	if _remote_build.start(task) == OK:
		while _remote_build.is_alive():
			await get_tree().process_frame
		result = _remote_build.wait_to_finish()
	else:
		result = task.call()
	_remote_build = null
	if ticket != net.load_id or result.is_empty():
		return false
	game = Game.new(0, result.world)
	sea.set_world(result.world, result.image)
	sea.change()
	return true


func home():
	net.leave()
	notice = ""
	open_menu("title")


func disconnected(msg):
	home()
	toast(msg)


func close_menu():
	if running and page in ["title", "atlas", "loading", "lobby", "result"] and game.map_data.scale > 1:
		sea.zoom = game.map_data.scale * .88
		sea.focus = game.positions[game.capital(me)].lerp(sea.world_size * .5, .42 / game.map_data.scale)
		sea.change()
	page = ""
	paused = false
	addr.hide()
	profile.update(self)


func open_menu(k):
	mic.stop()
	net.comms.close()
	clear_claim()
	builder.close()
	moving = -1
	if k == "title":
		demo.show_title(self)
	if k != "atlas":
		atlas.hide()
	page = k
	paused = net.mode == 0
	popup = ""
	addr.visible = k == "join"
	profile.update(self)


func _process(dt):
	if net == null:
		return
	room.poll(self)
	time += dt
	if page in ["title", "watch"]:
		demo.advance(self, dt)
	sea.clock = now() if running or page in ["title", "watch"] else time
	mix_audio(dt)
	mic.mix(self)
	profile.update(self)
	if running and not paused and game.s.winner < 0:
		if net.mode != 2:
			frac += minf(dt, .25) * speed
			while frac >= 1.:
				frac -= 1.
				game.tick(net.bots() if net.mode == 1 else range(1, game.seats))
				if net.mode == 1:
					net.sync()
		else:
			frac = minf(.99, frac + dt)
	sea.sync_plots(game)
	observe()
	deliveries.update(self, dt)
	builder.refresh(self)
	if page == "watch" or (page == "" and game.s.winner < 0 and not net.comms.opened):
		var d = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		if d.length() > 0 and not sketching:
			sea.focus += d * dt * 330. / sea.factor
			sea.change()
	if quote and not sketching and quoted_at != game.s.t:
		refresh_claim()
	sea.active = selected if page == "" else -1
	sea.hover = (
		site_at(pointer)
		if not hidden_hud and page == "" and hit(pointer) == "" and popup == "" and not drag and not quote and not builder.active
		else -1
	)
	if page == "watch":
		sea.hover = demo.site
		if not drag and hit(pointer) == "":
			var under_cursor = site_at(pointer)
			if under_cursor >= 0:
				sea.hover = under_cursor
	if not is_visible_in_tree():
		return
	sea.queue_redraw()
	queue_redraw()


func observe():
	var s = game.s
	if not running:
		return
	var incoming = danger()
	if incoming and (incoming.start != last_alert or incoming.b != last_attack):
		last_alert = incoming.start
		last_attack = incoming.b
		play_fx("bell" if sounds.has("bell") else "wood")
		if incoming.b == game.capital(me):
			hidden_hud = false
	elif not incoming:
		last_alert = -1
		last_attack = -1
	if s.t != last_tick:
		if net.mode == 2:
			frac = 0.
		if popup == "diplomacy" and (not game.alive(partner) or game.countries() < 3):
			popup = ""
		last_tick = s.t
		if s.log.size() > 0 and s.log[0] != old_log:
			old_log = s.log[0]
			if options.notices or (s.beacon and s.t in [game.open_at, game.cumulative_at]):
				toast(game.event_text(old_log))
	if s.deal != last_deal:
		last_deal = s.deal
		if game.alive(me) and s.f[me].hand.size() > 0:
			play_fx("paper")
			if options.notices:
				toast(L.t("hud.new_cards_c"))
	for k in 3:
		var level = game.family(me, k)
		if level > last_sets[k] and options.notices and game.alive(me):
			toast(L.t(Game.BONUSES[k]) + " ×" + str(level) + "   ·   " + game.bonus(k, level))
		last_sets[k] = level
	if not s.f[me].hand and popup == "draft":
		popup = ""
	if not game.alive(me) and was_alive:
		was_alive = false
		popup = ""
		selected = -1
	if (not last_result and (s.winner >= 0 or not was_alive)) or (s.winner >= 0 and spectating):
		last_result = true
		spectating = false
		mic.stop()
		net.comms.close()
		hidden_hud = false
		clear_claim()
		builder.close()
		page = "result"
		popup = ""


func issue(kind, i, v = 0):
	var ok = false
	if net.mode:
		ok = net.play(kind, i, v)
	else:
		ok = game.act(me, kind, i, v)
	if ok:
		if kind == Game.PICK:
			play_fx("ice" if i < 3 and sounds.has("ice") else "paper")
		elif kind == Game.SETTLE or kind == Game.BUILD or kind == Game.MOVE:
			play_fx("wood", kind == Game.MOVE)
		if kind not in [Game.PIN, Game.PICK]:
			selected = -1
			moving = -1
	else:
		toast(L.t("hud.order_no_longer_available"))
	return ok


func fmt(n):
	return "%02d:%02d" % [int(n / 60), int(n) % 60]


func text_at(x, y, s, sz = 20, c = BONE, f = null, align = 0, ww = -1, outline = 0):
	if f == null:
		f = body
	# Rasterize once at the final pixel size. The map keeps its nearest-neighbor filter.
	var screen := get_viewport_transform()
	var scale_px := screen.get_scale()
	var p := screen * Vector2(x, y)
	var px := font_pixels(sz, scale_px.y)
	var limit := floori(ww * scale_px.x)
	# A fitted caption may use the available width even at the smallest UI scale.
	if limit > 0:
		px = maxi(px, 10)
	if px < 11 and f == head:
		f = bold
	s = str(s)
	var width: float = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	while limit > 0 and width > limit and px > 1:
		px = maxi(1, mini(px - 1, floori(px * limit / width)))
		width = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if align == 1:
		p.x -= width * .5
	elif align == 2:
		p.x -= width
	p = p.round()
	draw_set_transform_matrix(screen.affine_inverse())
	if outline > 0:
		draw_string_outline(
			f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, maxi(1, roundi(outline * scale_px.y)),
			Color(Color("0d2022f0"), (240. / 255.) * c.a), 0, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, 1.
		)
	draw_string(
		f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, c,
		0, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, 1.
	)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func center(x, y, s, sz = 20, c = BONE, f = null, ww = -1, outline = 0):
	text_at(x, y, s, sz, c, f, 1, ww, outline)


func font_pixels(sz, physical_scale := 0.) -> int:
	# Let small type use spare height at low DPI without exceeding the line box.
	var scale_y := physical_scale
	if scale_y <= 0.:
		scale_y = get_viewport_transform().y.y if is_inside_tree() else 1.
	var size_px: float = sz * options.text * .01 if sz <= 32 else sz
	var floor_px := minf(8., 18. * scale_y)
	var px := maxi(1, roundi(maxf(size_px * scale_y, floor_px)))
	return px if physical_scale > 0. else roundi(px / scale_y)


func icon(k, x, y, w = 26):
	var tex = icons[k]
	var h = round(w * tex.get_height() / float(tex.get_width()))
	draw_texture_rect(tex, Rect2(round(x - w * .5), round(y - h * .5), w, h), false)


func shape(b, r = 5.):
	var x = b.position.x
	var y = b.position.y
	var u = b.end.x
	var v = b.end.y
	return PackedVector2Array(
		[
			Vector2(x + r, y),
			Vector2(u - r, y),
			Vector2(u, y + r),
			Vector2(u, v - r),
			Vector2(u - r, v),
			Vector2(x + r, v),
			Vector2(x, v - r),
			Vector2(x, y + r),
			Vector2(x + r, y)
		]
	)


func stroke(b, col, r = 5., w = 1.):
	draw_polyline(shape(b, r), col, w, true)


func panel(b, fill = INK, border = LINE, r = 5., shadow = true):
	if shadow:
		var z = b.grow(2)
		z.position.y += 3
		draw_colored_polygon(shape(z, r + 2), Color("02161c66"))
	draw_colored_polygon(shape(b, r), fill)
	stroke(b, border, r, 1.1)
	draw_line(b.position + Vector2(r + 1, 2), Vector2(b.end.x - r - 1, b.position.y + 2), Color("fff6cf14"))


func diamond(pt, w, c):
	draw_colored_polygon(
		PackedVector2Array(
			[pt + Vector2.UP * w, pt + Vector2.RIGHT * w, pt + Vector2.DOWN * w, pt + Vector2.LEFT * w]
		),
		c
	)


func bar(x, y, width):
	draw_line(Vector2(x - width * .5, y), Vector2(x - 9, y), LINE, 1)
	draw_line(Vector2(x + 9, y), Vector2(x + width * .5, y), LINE, 1)
	diamond(Vector2(x, y), 4, GOLD)


func target(b, key):
	buttons.append([b, key])
	return b.has_point(pointer)


func hit(p):
	for j in range(buttons.size() - 1, -1, -1):
		if buttons[j][0].has_point(p):
			return buttons[j][1]
	if page == "title" and demo.open_water(p):
		return "watch_map"
	return ""


func btn(b, key, label, accent = false, sz = 19, disabled = false):
	var h = target(b, "block" if disabled else key) and not disabled
	var fill = Color("20353b") if not h else Color("365054")
	if accent:
		fill = Color("dba856") if not h else Color("f4c978")
	if disabled:
		fill = Color("14282e")
	panel(b, fill, GOLD if h or accent else Color("66716a"), 4, false)
	if accent:
		stroke(b.grow(-3), Color("885d29"), 2)
	center(
		b.get_center().x,
		b.get_center().y + sz * .35,
		label,
		sz,
		DIM if disabled else DARK if accent else BONE,
		bold,
		b.size.x - 18
	)


func wrap_text(x, y, line, ww, sz = 17, c = LOW, step = 23):
	var s = ""
	for token in str(line).split(" "):
		if (
			body.get_string_size(s + " " + token, HORIZONTAL_ALIGNMENT_LEFT, -1, font_pixels(sz)).x > ww
			and s != ""
		):
			text_at(x, y, s, sz, c)
			y += step
			s = ""
		if s != "":
			s += " "
		s += token
	text_at(x, y, s, sz, c)
	return y


func _draw():
	if net == null or menu == null:
		return
	buttons = []
	if hidden_hud and page == "":
		if DisplayServer.get_name() != "headless":
			Input.set_default_cursor_shape(Input.CURSOR_DRAG if drag else Input.CURSOR_ARROW)
		return
	var x = size.x * .5
	if not builder.active:
		deliveries.draw(self)
	if page != "":
		if page == "settings" and running:
			world_marks()
			hud()
			buttons = []
		if page == "atlas":
			atlas.draw()
		else:
			menu.draw()
	else:
		world_marks()
		if sketching or quote:
			draw_claim_outline()
		hud()
		if builder.active:
			builder.draw(self)
		elif quote and not sketching:
			draw_claim_panel()
		elif sketching:
			pass
		elif popup == "draft":
			draft()
		elif popup == "book":
			collection()
		elif popup == "army":
			army.draw(self)
		elif popup == "news":
			news()
		elif popup == "diplomacy":
			diplomacy.draw(self, partner)
		elif builder.picked >= 0:
			builder.draw_picked(self)
		elif citizen:
			inspect_citizen()
		elif selected >= 0:
			if spectating:
				demo.inspect(self, game, selected, "close")
			else:
				inspector()
		elif moving >= 0:
			hint(L.t("plot.move_hint"))
		elif sea.overview and options.hints and not quote:
			hint(L.t("hud.zoom_here"))
		elif (
			options.hints
			and game.s.t < 45
			and game.count(me) == 1
			and game.s.jobs.all(func(j): return j.f != me)
			and not game.s.claims
		):
			hint(L.t("hud.hold_lmb_and_circle_land_along"))
		if popup == "" and not spectating:
			warnings()
		net.comms.draw(self)
		mic.draw(self)
	# Put the actionable warning above every modal, including the live menu.
	if running and game.alive(me) and game.s.winner < 0 and (page == "" or net.mode != 0):
		draw_threat()
	if (
		notice != ""
		and time < until
		and page in ["", "title", "join", "network", "setup", "lobby"]
		and (not notice.begins_with(L.t("hud.new_cards")) or popup == "" and game.s.f[me].hand)
	):
		var w = minf(size.x - 52, body.get_string_size(notice, HORIZONTAL_ALIGNMENT_LEFT, -1, font_pixels(17)).x + 38)
		panel(Rect2(x - w * .5, 84, w, 35), Color("10232af0"), LINE, 4)
		center(x, 108, notice, 17, BONE, body, w - 28)
	var cur = hit(pointer)
	var mouse = (
		Input.CURSOR_POINTING_HAND if cur not in ["", "block"] or sea.hover >= 0 else Input.CURSOR_ARROW
	)
	if drag:
		mouse = Input.CURSOR_CROSS if sketching else Input.CURSOR_DRAG
	if DisplayServer.get_name() != "headless":
		Input.set_default_cursor_shape(mouse)


func world_marks():
	if sea.overview:
		overview.draw(self)
		return
	var s = game.s
	for i in sea.visible_sites:
		var pt = sea.screen(game.positions[i])
		if pt.x < 0 or pt.x > size.x or pt.y < 25 or pt.y > size.y - 18:
			continue
		if i == Game.BEACON and not s.beacon:
			continue
		var f = s.who[i]
		var job = game.job_at(i)
		if (
			job
			and job.b == i
			and (job.f == me or f == me or i in [selected, sea.hover, Game.BEACON] or game.seats <= 4)
		):
			var labelled = i == 20 or i == game.capital(f)
			var dy = 32 if i == 20 else 12 if labelled else 8
			if job.kind == Game.ATTACK:
				dy = clampf(36. * sea.factor, 30., 102.)
			var box = Rect2(pt.x - 42, pt.y + dy, 84, 28)
			panel(box, Color("10232af6"), C[job.f], 3)
			icon("guard" if job.kind == 2 else "wood", pt.x - 22, pt.y + dy + 14, 20)
			center(pt.x + 10, pt.y + dy + 20, str(job.end - s.t) + L.t("hud.s"), 16, BONE, bold)
			if not labelled:
				continue
		if f >= 0 and i == game.capital(f) or i == 20:
			if not options.names and i != 20 and i != selected:
				continue
			var nameplate = L.t("hud.beacon") if i == 20 else game.country(f)
			if s.teams and i != Game.BEACON and f != me and game.allied(me, f):
				nameplate = L.t("teams.ally") + "  ·  " + nameplate
			var col = C[f] if f >= 0 else BONE
			var y = pt.y + 15 + minf(9, sea.zoom * 3)
			if i != 20:
				y = pt.y - 56 * sea.factor
				if y < 99:
					y = pt.y + 34 * sea.factor
			if sea.detail > 1.65 and i != 20:
				if i != selected and i != sea.hover:
					continue
				y = maxf(145. if time < until and notice else 106., pt.y - 59 * sea.factor)
			if i == 20 and f >= 0:
				nameplate += "   " + str(60 - s.held) + L.t("hud.s")
			center(pt.x, y + 4, nameplate, 23, col, head, -1, 6)
			if i == game.capital(me):
				var width = head.get_string_size(nameplate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_pixels(23)).x
				for q in [-1, 1]:
					diamond(Vector2(pt.x + (width * .5 + 11) * q, y - 4), 6, DARK)
					diamond(Vector2(pt.x + (width * .5 + 11) * q, y - 4), 3, GOLD)
		elif f >= 0 and options.names and (sea.detail > 1.5 and sea.detail < 2.4 or i == sea.hover):
			center(pt.x, pt.y + 24, game.title(i), 17, BONE, bold, 176, 5)


func hud():
	var s = game.s
	var p = s.f[me]
	var x = size.x * .5
	var y = size.y
	if spectating:
		observer_hud()
		return
	var b = Rect2(22, 19, 370, 62)
	panel(b)
	icon("banner", 57, 52, 46)
	var hovering = target(Rect2(22, 19, 251, 62), "home")
	var troops = target(Rect2(273, 19, 119, 62), "army")
	if troops:
		panel(Rect2(277, 23, 110, 54), Color("2a403c"), GOLD, 4, false)
	for j in 3:
		var px = 112 + 94 * j
		if j > 0:
			draw_line(Vector2(px - 26, 36), Vector2(px - 26, 65), Color("40504c"))
		icon(["food", "wood", "guard"][j], px, 49, 32)
		var val = [str(p.g), str(p.w), str(p.u) + "/" + str(game.cap(me))][j]
		text_at(px + 22, 58, val, 22, BONE, bold, 0, 53)
	var attack = danger()
	if not attack and not s.beacon:
		var objective := Rect2(x - 149, 19, 298, 54)
		var over = target(objective, "news")
		panel(objective, INK, GOLD if over else LINE)
		icon("flag", x - 118, 46, 29)
		var status = L.t("battle.surviving") % [game.countries(), game.seats]
		if s.teams:
			var friends = game.side_alive(me)
			status = L.t("teams.count") % [friends, game.countries() - friends]
		center(x + 13, 53, status, 18, BONE, bold, 223)
	elif not attack:
		var l = Rect2(x - 173, 19, 346, 54)
		var over = target(l, "focus")
		panel(l, INK, GOLD if over else LINE)
		icon("lamp", x - 146, 46, 34)
		var who = s.who[20]
		var message = L.t("hud.beacon_opens_in") + fmt(game.open_at - s.t)
		if s.t >= game.open_at:
			var attempt = game.job_at(20)
			if who >= 0:
				message = (
					(L.t("hud.holding") if who == me else game.country(who))
					+ "   ·   "
					+ str(s.held)
					+ L.t("hud.of_60_s")
				)
			elif attempt:
				message = (
					(L.t("hud.your_squad") if attempt.f == me else game.country(attempt.f))
					+ L.t("hud.due_in")
					+ str(attempt.end - s.t)
					+ L.t("hud.s")
				)
			elif s.t >= game.cumulative_at:
				message = L.t("hud.take_beacon_60_s") % s.totals[me]
			else:
				message = L.t("hud.take_the_beacon")
		center(x - 2, 53, message, 19, BONE if who < 0 else C[who], bold, 245)
		diamond(Vector2(x + 144, 46), 5, C[who] if who >= 0 else GOLD)
	if page == "settings":
		return
	var live: bool = net.mode != 0
	var width := 166 if live else 282
	var rx = size.x - width - 23
	panel(Rect2(rx, 19, width, 54))
	if live:
		diamond(Vector2(rx + 17, 46), 4, MINT)
	text_at(rx + (30 if live else 19), 53, fmt(s.t), 20, BONE, bold, 0, 77)
	for j in range(2 if live else 0, 3):
		var a = Vector2(rx + (132 if live else 118 + 59 * j), 46)
		var q = Rect2(a.x - 26, a.y - 22, 52, 44)
		var high = target(q, ["pause", "speed", "menu"][j])
		var tint = GOLD if high or (not j and paused) else BONE
		if j == 0:
			if paused:
				draw_colored_polygon(
					PackedVector2Array([a + Vector2(-6, -8), a + Vector2(8, 0), a + Vector2(-6, 8)]), tint
				)
			else:
				for v in [-6, 3]:
					draw_rect(Rect2(a.x + v, a.y - 8, 4, 16), tint)
		if j == 1:
			center(a.x, a.y + 7, "×" + str(speed), 20, tint, bold)
		if j == 2:
			for v in [-6, 0, 6]:
				draw_rect(Rect2(a.x - 10, a.y + v - 1, 20, 2), tint)
	var have = p.hand.size() > 0
	var cb = Rect2(22, y - 87, 234, 64)
	var oncard = false
	if popup != "draft":
		oncard = target(cb, "cards")
		panel(cb, Color("253331") if have else INK, GOLD if have or oncard else LINE)
		icon("cards", 57, y - 55, 42)
		text_at(
			87, y - 57, L.t("hud.pick_a_card") if have else L.t("hud.cards"), 18, GOLD if have else BONE, bold, 0, 153
		)
		text_at(
			87, y - 35, (L.t("hud.auto_pick") if have else L.t("hud.next_draw")) + fmt(s.next - s.t), 15, LOW, body, 0, 153
		)
	if popup == "draft":
		return
	var r = Rect2(size.x - 251, y - 76, 228, 53)
	panel(r)
	for j in 4:
		var px = r.position.x + 30 + 56 * j
		var key = ["news", "minus", "normal", "plus"][j]
		var over_btn = target(Rect2(px - 26, y - 73, 52, 48), key)
		if j == 0:
			icon("flag", px, y - 50, 29)
		elif j == 2:
			var indicator = L.t("hud.map") if over_btn else str(roundi(sea.detail * 100)) + "%"
			center(px, y - 43, indicator, 16, GOLD if over_btn else BONE, bold, 52)
		else:
			center(px, y - 42, "−" if j == 1 else "+", 28, GOLD if over_btn else BONE, bold)
	if popup == "" and not quote and not sketching and not builder.active and builder.picked < 0 and not citizen and selected < 0 and not sea.overview:
		btn(Rect2(x - 97, y - 78, 194, 53), "construct", L.t("plot.construct"), false, 19)
	if troops and not popup and not builder.active:
		panel(Rect2(179, 90, 242, 43), INK, LINE, 5)
		center(300, 118, L.t("army.title"), 17, BONE, bold, 219)
	if hovering:
		var inc = game.income(me)
		panel(Rect2(22, 90, 373, 112))
		text_at(
			38,
			117,
			game.country(me) + "   ·   " + str(game.count(me)) + L.t("hud.village_s"),
			20,
			C[me],
			head
		)
		text_at(38, 143, L.t("hud.in_s_food_wood") % [15 - s.t % 15, inc[0], inc[1]], 17, BONE)
		text_at(38, 166, L.t("hud.replacing_a_squad_costs_2_food"), 16, LOW)
		text_at(38, 187, L.t("hud.click_to_find_your_capital"), 15, DIM)
	if oncard:
		btn(
			Rect2(23, y - 133, 233, 38),
			"block",
			"C   ·   " + (L.t("hud.pick_a_card_2") if have else L.t("hud.collection")),
			false,
			16
		)
	if paused:
		center(rx + 141, 106, L.t("hud.paused"), 22, GOLD, head, 261, 5)


func observe_match():
	if game.s.winner >= 0 or game.alive(me):
		return
	spectating = true
	last_result = true
	close_menu()
	selected = -1
	followed = -1
	for f in game.seats:
		if game.alive(f) and game.allied(me, f):
			followed = f
			break
	if followed < 0 and game.s.defeats.has(me):
		followed = game.s.defeats[me].f
	if not game.alive(followed):
		follow_next()
	else:
		zoom_to(game.positions[game.capital(followed)])


func follow_next():
	for diff in range(1, game.seats + 1):
		var f = (followed + diff) % game.seats
		if game.alive(f):
			followed = f
			zoom_to(game.positions[game.capital(f)])
			selected = -1
			return


func observer_hud():
	var x = size.x * .5
	btn(Rect2(22, 19, 221, 54), "report", L.t("result.report"), false, 18)
	panel(Rect2(x - 178, 19, 356, 54))
	center(x, 53, L.t("result.watching") % [fmt(game.s.t), game.countries()], 18, BONE, bold, 330)
	btn(Rect2(size.x - 257, 19, 233, 54), "follow", L.t("result.next"), false, 18)
	for n in 3:
		btn(Rect2(size.x - 226 + n * 68, size.y - 72, 60, 52), ["minus", "normal", "plus"][n],
			["−", L.t("hud.map"), "+"][n], false, 17 if n == 1 else 24)


func hint(msg):
	var box = Rect2(size.x * .5 - 309, size.y - (78 if sea.overview else 141), 618, 45)
	panel(box, Color("10232ae9"), LINE)
	center(box.get_center().x, box.end.y - 16, msg, 17, BONE, bold, 590)


func site_at(p):
	if sea.overview and moving < 0:
		var label = overview.pick(p)
		if label >= 0 and label < game.s.who.size() and (label != Game.BEACON or game.s.beacon):
			return label
		var closest = -1
		var best = INF
		for id in sea.visible_sites:
			var owner = game.s.who[id]
			if owner < 0 and (id != Game.BEACON or not game.s.beacon):
				continue
			var radius = 19.0 if id == Game.BEACON or game.capital(owner) == id else 11.0
			var score = sea.screen(game.positions[id]).distance_squared_to(p) / (radius * radius)
			if score < 1. and score < best:
				closest = id
				best = score
		return closest
	var i = sea.at(p)
	if i < 0:
		return -1
	var world = sea.world(p) - game.positions[i]
	var occupied = game.s.who[i] >= 0 or i == 20
	var radius = maxf(20 if occupied else 10, 21. / sea.factor)
	var offset = 12 if occupied else 4
	if Vector2(world.x, maxf(0, absf(world.y + offset) - offset)).length() <= radius:
		return i
	return -1


func clear_claim():
	claim_preview = PackedInt32Array()
	line_points = PackedVector2Array()
	quote = {}
	sketching = false
	quoted_at = -1


func refresh_claim():
	quote = game.frontier.preview(game, me, line_points)
	claim_preview = quote.cells
	quoted_at = game.s.t


func extend_claim(p, force = false):
	var pos = sea.world(p).clamp(Vector2(-150, -150), sea.world_size + Vector2(150, 150))
	if line_points and pos.distance_to(line_points[-1]) < (0.1 if force else maxf(1., 4. / sea.factor)):
		return
	if line_points.size() >= 192:
		var reduced = PackedVector2Array()
		for j in range(0, line_points.size(), 2):
			reduced.append(line_points[j])
		line_points = reduced
	line_points.append(pos)
	if line_points.size() >= 2:
		# A large lasso can span hundreds of thousands of cells. Keep the line
		# responsive while dragging, then price the exact last point on release.
		var now_ms := Time.get_ticks_msec()
		if not force and now_ms - last_preview_ms >= 50:
			refresh_claim()
			last_preview_ms = Time.get_ticks_msec()


func draw_claim_outline():
	if line_points.size() < 2:
		return
	var pts = PackedVector2Array()
	for point in line_points:
		pts.append(sea.screen(point))
	var c = Color("ffedb1") if not quote or not quote.err or sketching else RED
	if sketching or not claim_preview:
		draw_polyline(pts, Color("142024bd"), 5, true)
		draw_polyline(pts, c, 2, true)
		if pts.size() > 2 and not quote.get("stroke", false):
			draw_dashed_line(pts[-1], pts[0], c, 1.5, 6, true, true)
		draw_circle(pts[0], 5, DARK)
		draw_circle(pts[0], 3, c)


func draw_claim_panel():
	var x = size.x * .5
	var y = size.y - 118
	var b = Rect2(x - 339, y, 678, 99)
	target(b, "block")
	panel(b, INK, LINE, 8)
	var summary = L.t("hud.expand_your_borders")
	if quote.foreign:
		summary = L.t("hud.claim_enemy_land")
	elif quote.get("blocked", 0) > 0:
		summary = L.t("borders.partial")
	elif quote.get("stroke", false):
		summary = L.t("borders.strip")
	if quote.err:
		summary = quote.err
	text_at(b.position.x + 21, y + 35, summary, 20, RED if quote.err else BONE, bold, 0, 417)
	var tx = x - 308
	if quote.cells.size() > 0:
		for key in ["g", "w", "u"]:
			if quote[key] <= 0:
				continue
			icon({"g": "food", "w": "wood", "u": "guard"}[key], tx, y + 67, 23)
			text_at(tx + 17, y + 74, str(quote[key]), 18, GOLD, bold)
			tx += 63
		text_at(tx + 2, y + 73, L.t("hud.s_area") % [quote.time, quote.cells.size()], 16, LOW, body, 0, 192)
	else:
		text_at(tx - 10, y + 73, L.t("hud.draw_a_new_border_or_press"), 16, LOW)
	btn(Rect2(x + 112, y + 24, 152, 51), "claim_ok", L.t("hud.claim"), not quote.err, 18, not not quote.err)
	btn(Rect2(x + 274, y + 24, 46, 51), "claim_cancel", "×", false, 22)


func danger():
	var first = {}
	for job in game.s.jobs:
		if job.kind != Game.ATTACK or game.s.who[job.b] != me:
			continue
		if job.b == game.capital(me):
			return job
		if not first or job.end < first.end:
			first = job
	return first


func draw_threat():
	var j = danger()
	if not j:
		return
	var s = game.s
	var x = size.x * .5
	var b = Rect2(x - 245, 14, 490, 68)
	panel(b, Color("3b2625f9"), RED, 7)
	var view = Rect2(b.position, Vector2(317, 68))
	var over = target(view, "alert" + str(j.b))
	var home = j.b == game.capital(me)
	var place = L.t("battle.capital") if home else game.title(j.b)
	var label = L.t("battle.danger") % [place, j.end - s.t]
	text_at(x - 228, 41, label, 19, GOLD if over else RED, bold, 0, 290)
	var def = game.defence(j.b)
	var name = game.country(j.f)
	if body.get_string_size(name, 0, -1, font_pixels(16)).x > 100:
		while name.length() > 1 and body.get_string_size(name + "…", 0, -1, font_pixels(16)).x > 100:
			name = name.left(name.length() - 1)
		name += "…"
	text_at(x - 228, 66, name, 16, C[j.f], bold, 0, 98)
	text_at(x + 51, 66, L.t("battle.incoming") % [j.power, def], 16, BONE, body, 2, 171)
	var rally = not j.get("militia", false) and s.f[me].u >= 2 and j.power > def and j.power <= def + 2
	var action = L.t("battle.rally") if rally else L.t("battle.goto" if j.power > def else "battle.holding")
	btn(Rect2(x + 70, 25, 162, 46), ("rally" if rally else "alert") + str(j.b), action, rally, 16)


func warnings():
	var s = game.s
	for v in s.offers.values():
		if v[1] == me and popup != "diplomacy":
			var title = [L.t("hud.truce"), L.t("hud.trade"), L.t("hud.trade"), L.t("hud.gift")][v[3]]
			btn(
				Rect2(size.x - 344, 85, 320, 42),
				"talk" + str(v[0]),
				(
					title
					+ "   ·   "
					+ game.country(v[0])
					+ "   ·   "
					+ str(v[2] - s.t)
					+ L.t("hud.s")
				),
				true,
				17
			)
			break


func base_window(heading, w, h):
	var b = Rect2((size.x - w) * .5, (size.y - h) * .5, w, h)
	if danger():
		b.position.y = maxf(b.position.y, minf(88., size.y - h - 8.))
	target(Rect2(Vector2.ZERO, size), "close")
	draw_rect(Rect2(Vector2.ZERO, size), Color("04151965"))
	panel(b, Color("0e232afc"), GOLD, 9)
	stroke(b.grow(-5), Color("4c5546"), 5)
	target(b, "block")
	center(size.x * .5, b.position.y + 49, heading, 32, BONE, head)
	btn(Rect2(b.end.x - 61, b.position.y + 14, 44, 40), "close", "×", false, 25)
	return b


func draft():
	var s = game.s
	var p = s.f[me]
	if not p.hand:
		return
	var x = size.x * .5
	var show_bonus = p.hand.any(func(id): return game.upgrade(me, id))
	var extra := 75 if show_bonus else 0
	var y = size.y - 453 - extra
	panel(Rect2(x - 535, y, 1070, 433 + extra), Color("0c2029f9"), GOLD, 8)
	target(Rect2(x - 535, y, 1070, 433 + extra), "block")
	text_at(x - 508, y + 43, L.t("hud.your_nation_s_fate"), 29, BONE, head)
	center(x + 40, y + 39, L.t("hud.pick_one_of_three_auto_pick") + fmt(s.next - s.t), 17, LOW)
	btn(Rect2(x + 326, y + 13, 133, 38), "book", L.t("hud.cards_held"), false, 16)
	btn(Rect2(x + 472, y + 13, 42, 38), "close", "×", false, 22)
	for j in 3:
		var i = p.hand[j]
		var k = int(i / 3)
		var a = Rect2(x - 510 + j * 346, y + 67, 328, 344 + extra)
		var left = a.position.x
		var top = a.position.y
		var shade = [Color("acdae6"), Color("b6cf94"), GOLD][k]
		var h = target(a, "take" + str(i))
		panel(a, Color("1e3339") if h else Color("162a31"), shade if h else LINE, 4)
		draw_texture_rect(pics[i], Rect2(left + 4, top + 4, 320, 144), false)
		var n = p.cards[i] + 1
		icon(["ice", "leaf", "bell"][k], left + 24, top + 169, 23)
		text_at(left + 43, top + 175, L.t(Game.FAMILIES[k]).to_upper(), 14, shade, bold)
		if p.auto == i:
			text_at(left + 310, top + 175, L.t("hud.auto_pick_2"), 13, LOW, bold, 2)
		text_at(
			left + 16,
			top + 205,
			L.t(Game.CARDS[i]) + ("  ×" + str(n) if n > 1 else ""),
			24,
			BONE,
			head,
			0,
			301
		)
		wrap_text(left + 16, top + 228, game.desc(i, n), 304, 16, LOW, 20)
		if game.upgrade(me, i):
			text_at(
				left + 16,
				top + 295,
				"+ " + L.t(Game.BONUSES[k]) + " ×" + str(game.family(me, k) + 1),
				16,
				GOLD,
				bold,
				0,
				299
			)
			wrap_text(left + 16, top + 316, game.bonus(k, game.family(me, k) + 1), 300, 15, MINT, 18)
		btn(Rect2(left + 14, top + 295 + extra, 300, 37), "take" + str(i), L.t("hud.take"), h, 17)


func collection():
	var p = game.s.f[me]
	var b = base_window(L.t("hud.your_nation_s_cards"), 990, 598 if p.hand else 568)
	var l = b.position.x
	var top = b.position.y
	center(size.x * .5, top + 77, L.t("hud.star_a_card_to_see_it"), 17, LOW, body, b.size.x - 52)
	for k in 3:
		var x = l + 24 + k * 318
		var level = game.family(me, k)
		icon(["ice", "leaf", "bell"][k], x + 18, top + 111, 27)
		text_at(x + 38, top + 118, L.t(Game.FAMILIES[k]), 23, GOLD, head)
		for j in 3:
			var i = k * 3 + j
			var y = top + 134 + j * 104
			var b1 = Rect2(x, y, 304, 97)
			var n = p.cards[i]
			var hovered = target(b1, "pin" + str(i) if n else "block")
			panel(
				b1,
				Color("21353a") if n else Color("10252b"),
				GOLD if n and hovered else Color("3b504c"),
				4,
				false
			)
			text_at(
				x + 10,
				y + 27,
				L.t(Game.CARDS[i]) + ("  ×" + str(n) if n else ""),
				18,
				BONE if n else DIM,
				bold,
				0,
				245
			)
			if n:
				center(x + 280, y + 28, "★" if i == p.pin else "☆", 21, GOLD if i == p.pin else LOW)
			wrap_text(x + 10, y + 50, game.desc(i, maxi(1, n)), 282, 15, LOW if n else DIM, 18)
		text_at(
			x,
			top + 470,
			L.t(Game.BONUSES[k]) + ("  ×" + str(level) if level > 0 else ""),
			18,
			MINT if level else LOW,
			bold
		)
		wrap_text(x, top + 494, game.bonus(k, maxi(1, level)), 297, 15, LOW, 19)
	if p.hand:
		btn(Rect2(size.x * .5 - 104, b.end.y - 52, 208, 37), "cards", L.t("hud.back_to_picks"), true, 17)


func news():
	var b = base_window(L.t("hud.island_news"), 656, 480)
	var s = game.s
	var x = b.position.x + 30
	text_at(
		x,
		b.position.y + 89,
		L.t("hud.nations_left") + str(game.countries()) + "  /  " + str(game.seats),
		20,
		GOLD,
		bold
	)
	text_at(x, b.position.y + 123, L.t("hud.capture_every_capital_or_hold_the" if s.beacon else "teams.capital_hint" if s.teams else "room.capital_hint"), 17, BONE, body, 0, 590)
	var tip = L.t("hud.cumulative_from") % fmt(game.cumulative_at) if s.beacon else L.t("battle.defend")
	text_at(x, b.position.y + 149, tip, 17, LOW, body, 0, 590)
	for j in s.log.size():
		var v = s.log[j]
		var y = b.position.y + 193 + 33 * j
		text_at(x, y, fmt(v[0]), 16, GOLD)
		text_at(x + 72, y, game.event_text(v), 17, BONE, body, 0, 518)
	if not s.log:
		text_at(x, b.position.y + 206, L.t("hud.all_is_quiet_at_sea"), 20, LOW, serif)


func inspector():
	var s = game.s
	var i = selected
	var f = s.who[i]
	var job = game.job_at(i)
	var mine = f == me
	var x = size.x * .5
	var top = size.y - 172
	var box = Rect2(x - 416, top, 832, 155)
	target(box, "block")
	panel(box, Color("10232afa"), GOLD, 7)
	var left = box.position.x + 22
	var info = L.t("hud.unclaimed_land")
	var col = GOLD
	if f >= 0:
		col = C[f]
		info = L.t("hud.your_land") if mine else game.country(f)
		if i == game.capital(f):
			info = L.t("hud.capital") + (L.t("hud.yours") if mine else L.t("hud.rival"))
		if i == 20:
			info = L.t("hud.held_by") + game.country(f)
	elif i == 20:
		info = L.t("hud.central_island")
	elif game.is_crop(i):
		info = L.t("hud.fields_2_food_every_15_s")
	else:
		info = L.t("hud.forest_2_wood_every_15_s")
	text_at(left, top + 41, game.title(i), 29, col, head, 0, 248)
	text_at(left, top + 70, info, 17, LOW, body, 0, 257)
	if f >= 0:
		icon("guard", left + 11, top + 106, 23)
		text_at(left + 29, top + 112, L.t("hud.defense") + str(game.defence(i)), 17, BONE, bold)
		if mine and i != 20:
			var v = s.villages[i]
			text_at(left, top + 138, L.t("hud.villagers_deliveries") % [v.n, v.saved], 15, LOW, body, 0, 252)
	draw_line(Vector2(x - 125, top + 20), Vector2(x - 125, top + 135), Color("49574f"))
	btn(Rect2(x + 360, top + 10, 42, 36), "close", "×", false, 23)
	var bx = x - 105
	if job:
		var what = [
			L.t("hud.settling"), L.t("hud.building"), L.t("hud.attacking"), "", "", "", L.t("hud.relocating")
		][job.kind]
		text_at(bx, top + 39, what + "   ·   " + game.country(job.f), 21, C[job.f], bold, 0, 440)
		var msg = L.t("hud.s_left") % (job.end - s.t)
		if job.kind == 2:
			var phase = L.t("battle.fight" if s.t >= job.clash else "battle.march")
			msg = phase + "   ·   " + msg + L.t("hud.strength_defense") % [job.power, game.defence(i)]
		text_at(bx, top + 69, msg, 18, BONE, body, 0, 492)
		if mine and job.kind == 2 and job.b == i:
			var r = game.rate(me, i, Game.MILITIA)
			var gap = job.power - game.defence(i)
			var can_save = not r.err and gap > 0 and gap <= 2
			var response = r.err if r.err else L.t("hud.militia_2_squads_2_defense")
			if gap <= 0:
				response = L.t("battle.holding")
			elif gap > 2 and not r.err:
				response = L.t("battle.short") % [game.defence(i) + 2, job.power]
			var can_fort = gap > 0 and job.end - s.t > Game.Works.TIME[Game.Works.FORT] and not Game.Works.assigned(game, me, i, Game.Works.FORT)
			btn(Rect2(bx, top + 86, 298 if can_fort else 456, 45), "defend",
				response, can_save, 17, not can_save)
			if can_fort:
				btn(Rect2(bx + 308, top + 86, 174, 45), "reinforce", L.t("battle.fort") % Game.Works.COST[Game.Works.FORT],
					not can_save and s.f[me].w >= Game.Works.COST[Game.Works.FORT], 16, s.f[me].w < Game.Works.COST[Game.Works.FORT])
		else:
			text_at(bx, top + 110, L.t("hud.order_in_progress"), 17, LOW)
		return
	if i == 20 and (s.t < game.open_at or mine):
		text_at(bx, top + 45, L.t("hud.hold_the_beacon_for_60_seconds"), 23, BONE, head)
		var msg = (
			L.t("hud.opens_in") + fmt(game.open_at - s.t)
			if s.t < game.open_at
			else L.t("hud.victory_in") + fmt(60 - s.held)
		)
		text_at(bx, top + 77, msg, 20, GOLD, bold)
		text_at(bx, top + 110, L.t("hud.keep_a_route_to_your_capital"), 17, LOW)
		return
	if mine:
		var village = s.villages[i]
		var stage = Game.Hearth.stage(village)
		var next = Game.Hearth.next_growth(village)
		var summary = L.t("growth.stage" + str(stage))
		if i not in game.connected(me):
			summary += "   ·   " + L.t("hud.cut_off_from_the_capital")
		elif next > 0:
			summary += "   ·   " + L.t("growth.next") % next
		if s.build[i] == 0 or village.get("auto_build", 0):
			text_at(bx, top + 30, summary, 17, BONE, bold, 0, 447)
			var detail = L.t("growth.automatic")
			if s.build[i]:
				detail = L.t("growth.rebuild") % [L.t(Game.KINDS[s.build[i]]), L.t(["", "growth.food", "growth.wood", "hud.2_defense"][s.build[i]])]
			text_at(bx, top + 56, detail, 15, LOW, body, 0, 478)
			for n in 3:
				var xx = bx + n * 164
				btn(
					Rect2(xx, top + 68, 154, 40),
					"build" + str(n + 1),
					L.t(Game.KINDS[n + 1]),
					s.build[i] == n + 1,
					17,
					s.f[me].w < 6 or (n == 2 and s.build[i] == Game.Works.FORT)
				)
				center(
					xx + 77,
					top + 134,
					[L.t("hud.3_food"), L.t("hud.3_wood"), L.t("hud.2_defense")][n],
					16,
					LOW
				)
		else:
			var b = s.build[i]
			text_at(
				bx,
				top + 45,
				(
					L.t(Game.KINDS[b])
					+ "   ·   "
					+ ["", L.t("hud.3_food"), L.t("hud.3_wood"), L.t("hud.2_defense")][b]
				),
				23,
				BONE,
				head
			)
			text_at(
				bx,
				top + 88,
				summary,
				18,
				LOW
			)
		if i == game.capital(me) and Game.Plots.can_choose_home(game, me):
			btn(Rect2(left + 133, top + 85, 124, 38), "relocate_home", L.t("plot.move_home"), false, 15)
		if i != game.capital(me) and s.f[me].move > 0:
			btn(Rect2(left + 142, top + 84, 115, 43), "move", L.t("hud.move"), false, 15)
		return
	if f < 0 and i != Game.BEACON:
		selected = -1
		return
	if game.allied(me, f):
		text_at(bx, top + 39, L.t("teams.ally") + "   ·   " + game.country(f), 22, MINT, bold, 0, 439)
		text_at(bx, top + 71, L.t("teams.hint"), 18, BONE, body, 0, 448)
		if game.countries() > 2:
			btn(Rect2(bx, top + 91, 217, 45), "talk" + str(f), L.t("hud.diplomacy"), false, 17)
		return
	var r = game.rate(me, i, Game.ATTACK, assault_extra)
	var prompt = L.t("hud.take_the_beacon_2") if i == 20 else L.t("hud.launch_attack")
	var label = L.t("battle.frontier")
	if r.a >= 0:
		label = game.title(r.a) + "  →  " + game.title(i) + "    ·    " + str(r.time) + L.t("hud.s")
		label += L.t("hud.strength_defense") % [r.power, game.defence(i)]
	text_at(bx, top + 36, label, 18, BONE, bold, 0, 450)
	if r.a >= 0:
		var tx = bx + 80
		if moving < 0:
			text_at(bx, top + 70, L.t("hud.cost"), 16, LOW)
		for k in ["g", "w", "u"]:
			if r[k] > 0:
				icon({"g": "food", "w": "wood", "u": "guard"}[k], tx, top + 65, 26)
				text_at(tx + 21, top + 72, str(r[k]), 19, GOLD, bold)
				tx += 73
		btn(Rect2(bx + 286, top + 45, 41, 38), "march_less", "−", false, 21, assault_extra == 0)
		center(bx + 384, top + 70, L.t("battle.extra") % assault_extra, 16, GOLD if assault_extra else LOW, bold, 105)
		btn(Rect2(bx + 439, top + 45, 41, 38), "march_more", "+", false, 21, assault_extra >= 2 or r.u >= s.f[me].u)
	btn(Rect2(bx, top + 90, 261, 45), "confirm", r.err if r.err else prompt, not r.err, 17, not not r.err)
	if f >= 0 and not mine and game.countries() > 2:
		btn(Rect2(bx + 275, top + 90, 198, 45), "talk" + str(f), L.t("hud.diplomacy"), false, 17)


func zoom_to(pos: Vector2):
	sea.focus = pos
	sea.zoom = maxf(1.45, game.map_data.scale * .88)
	sea.change()


func look_at_site(i):
	builder.picked = -1
	assault_extra = 0
	citizen = []
	selected = i
	popup = ""
	moving = -1
	if sea.overview:
		zoom_to(game.positions[i])
		return
	var pt = sea.screen(game.positions[i])
	if pt.y < 150 or pt.y > size.y - 230 or pt.x < 100 or pt.x > size.x - 100:
		sea.focus = game.positions[i] + Vector2(0, 35. / sea.factor)
		sea.change()


func close_panel():
	builder.picked = -1
	if popup != "":
		popup = ""
	else:
		selected = -1
		moving = -1
		citizen = []


func tap(key, p):
	if hidden_hud and page == "":
		hidden_hud = false
		return
	if key == "block":
		return
	if key == "voice_setup":
		open_menu("settings")
		menu.audio_tab = true
		menu.settings_back = "pause"
		return
	if net.comms.handle(self, key):
		return
	if spectating and page == "":
		if key == "report" or (key == "esc" and selected < 0):
			selected = -1
			open_menu("result")
			return
		if key == "follow":
			follow_next()
			return
		if key not in ["", "close", "esc", "minus", "plus", "normal", "pause", "speed"]:
			return
	if running and (key.begins_with("alert") or key.begins_with("rally")):
		var site := int(key.substr(5))
		if site < 0 or site >= game.positions.size():
			return
		if key.begins_with("rally"):
			issue(Game.MILITIA, site)
		else:
			if page != "":
				close_menu()
			clear_claim()
			builder.close()
			zoom_to(game.positions[site])
			look_at_site(site)
		return
	if page == "title" and key == "watch_map":
		demo.enter(self, p, true)
		return
	if page == "watch":
		demo.handle(self, key, p)
		return
	if page != "":
		if key != "":
			if page == "atlas":
				atlas.handle(key)
			else:
				menu.handle(key)
		return
	var s = game.s
	var player = s.f[me]
	if builder.handle(self, key, p):
		return
	if key == "claim_ok" and quote:
		refresh_claim()
		if not quote.err and net.play_claim(line_points):
			play_fx("wood")
			clear_claim()
		elif not quote.err:
			toast(L.t("hud.the_border_has_shifted_check_your"))
		return
	if key == "claim_cancel" or (key == "esc" and (quote or sketching)):
		clear_claim()
		pressed = false
		drag = false
		return
	if quote and key not in ["pause", "speed", "normal", "minus", "plus"]:
		clear_claim()
	match key:
		"esc":
			if popup != "" or selected != -1 or moving != -1 or citizen or builder.picked >= 0:
				close_panel()
			else:
				open_menu("pause")
		"menu":
			open_menu("pause")
		"close":
			close_panel()
		"pause":
			if net.mode == 0:
				paused = not paused
		"speed":
			if net.mode == 0:
				speed = 2 * speed if speed < 4 else 1
				paused = false
		"home":
			if game.map_data.scale > 1:
				zoom_to(game.positions[game.capital(me)])
			look_at_site(game.capital(me))
		"focus":
			if s.beacon:
				look_at_site(20)
		"normal":
			if game.map_data.scale > 1:
				selected = -1
				citizen = []
				moving = -1
				popup = ""
			sea.reset_camera()
		"plus", "minus":
			sea.rescale(size * .5, sea.zoom * (1.34 if key == "plus" else .75))
		"cards":
			popup = (
				("" if popup == "draft" else "draft") if player.hand else ("" if popup == "book" else "book")
			)
			selected = -1
			moving = -1
			citizen = []
		"book":
			popup = "book"
		"news":
			popup = "" if popup == "news" else "news"
		"army":
			army.page = 0
			popup = "" if popup == "army" else "army"
			selected = -1
			citizen = []
		"army_prev":
			army.page -= 1
		"army_next":
			army.page += 1
		"guard":
			if not net.play(Game.GUARD, 0, int(not player.guard)):
				toast(L.t("hud.order_no_longer_available"))
		"relocate_home":
			builder.begin(self, Vector2.INF, game.capital(me))
		"march_less", "march_more":
			assault_extra = clampi(assault_extra + (1 if key == "march_more" else -1), 0, 2)
		"reinforce":
			if selected >= 0 and s.who[selected] == me:
				var pos = Game.Works.suggest(game, me, selected, Game.Works.FORT)
				builder.begin(self, pos)
				builder.kind = Game.Works.FORT
				builder.refresh(self, true)
		"confirm":
			if selected < 0:
				return
			if s.who[selected] >= 0 or selected == 20:
				issue(Game.ATTACK, selected, assault_extra)
		"move":
			builder.begin(self, Vector2.INF, selected)
		"defend":
			issue(8, selected)
		_:
			if key.begins_with("talk"):
				partner = int(key.substr(4))
				popup = "diplomacy"
				selected = -1
				moving = -1
				citizen = []
			elif key.begins_with("treaty"):
				var option = int(key.substr(6))
				if issue(Game.TREATY, partner, option):
					if option >= 4:
						popup = ""
					else:
						play_fx("paper")
			elif key.begins_with("build"):
				if selected >= 0:
					issue(Game.BUILD, selected, int(key.substr(5)))
			elif key.begins_with("take"):
				if issue(Game.PICK, int(key.substr(4)), player.draft):
					popup = ""
			elif key.begins_with("pin"):
				issue(Game.PIN, int(key.substr(3)))
			elif key == "":
				if popup != "":
					popup = ""
					return
				if spectating:
					var observed = site_at(p)
					if observed < 0 and sea.overview:
						zoom_to(sea.world(p))
					elif observed >= 0 and observed != selected:
						look_at_site(observed)
					else:
						close_panel()
					return
				if builder.pick(self, p):
					return
				if builder.picked >= 0:
					close_panel()
					return
				if sea.detail >= 1.5 and moving < 0:
					var who = sea.parish.nearby(sea.world(p))
					if who:
						citizen = who
						selected = -1
						return
				citizen = []
				var site = site_at(p)
				if sea.overview and site < 0:
					selected = -1
					zoom_to(sea.world(p))
				elif site >= 0 and site == selected and not sea.overview:
					selected = -1
				elif site >= 0:
					look_at_site(site)
				elif selected >= 0 or citizen:
					close_panel()
				elif sea.region_at(sea.world(p)) >= 0:
					builder.begin(self, sea.world(p))
				else:
					selected = -1


func start_input(p, button = 0):
	if page == "atlas" and atlas.press(p, button):
		pressed = false
		return
	pan_button = button
	pressed = true
	drag = false
	down = p
	pointer = p
	pressed_id = hit(p) if button == 0 else ""


func move_input(p):
	if page == "atlas":
		atlas.move(p)
	if pressed and pressed_id == "" and page in ["", "watch"] and popup == "":
		if not drag and down.distance_to(p) > 6:
			drag = true
			if (
				page == ""
				and not sea.overview
				and not hidden_hud
				and pan_button == 0
				and not builder.active
				and moving < 0
				and game.alive(me)
				and game.s.winner < 0
			):
				clear_claim()
				selected = -1
				citizen = []
				sketching = true
				extend_claim(down)
		if drag:
			if sketching:
				extend_claim(p)
			else:
				sea.focus -= (p - pointer) / sea.factor
				sea.change()
	pointer = p


func end_input(p):
	if page == "settings" and pressed and pressed_id.begins_with("level_"):
		menu.set_level(pressed_id, p.x)
		pressed = false
		pan_button = 0
		return
	if page == "atlas" and atlas.painting:
		atlas.release(p)
		pressed = false
		return
	if sketching and pressed:
		extend_claim(p, true)
		sketching = false
		refresh_claim()
	elif pressed and not drag and pan_button == MOUSE_BUTTON_RIGHT:
		tap("esc", p)
	elif pressed and not drag and not pan_button and p.distance_to(down) < 15 and hit(p) == pressed_id:
		tap(pressed_id, p)
	pressed = false
	drag = false
	pan_button = 0


func _input(e):
	if net == null or not net.comms:
		return
	if mic.input(self, e):
		get_viewport().set_input_as_handled()
		return
	if net.comms.input(self, e):
		return
	if page == "atlas" and e is InputEventKey and e.pressed and atlas.shortcut(e):
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_F2 and page == "":
			clear_claim()
			builder.close()
			hidden_hud = not hidden_hud
			selected = -1
			citizen = []
			popup = ""
			moving = -1
			pressed = false
			drag = false
			return
		if e.keycode == KEY_F11:
			get_window().mode = (
				Window.MODE_WINDOWED
				if get_window().mode == Window.MODE_FULLSCREEN
				else Window.MODE_FULLSCREEN
			)
			return
		if e.keycode == KEY_ESCAPE:
			tap("esc", pointer)
			get_viewport().set_input_as_handled()
			return
		if page == "watch" and demo.keypress(self, e.physical_keycode):
			get_viewport().set_input_as_handled()
			return
		if page != "":
			return
		if sketching:
			return
		match e.physical_keycode:
			KEY_ENTER, KEY_KP_ENTER:
				if builder.active:
					tap("plan_ok", pointer)
				elif quote:
					tap("claim_ok", pointer)
			KEY_B:
				tap("construct", pointer)
			KEY_A:
				tap("army", pointer)
			KEY_SPACE:
				tap("pause", pointer)
			KEY_C:
				tap("cards", pointer)
			KEY_TAB:
				tap("news", pointer)
			KEY_HOME:
				tap("home", pointer)
			KEY_0:
				tap("normal", pointer)
			KEY_1, KEY_2, KEY_3:
				if popup == "draft" and game.s.f[me].hand.size() == 3:
					tap("take" + str(game.s.f[me].hand[e.physical_keycode - KEY_1]), pointer)
			KEY_EQUAL:
				tap("plus", pointer)
			KEY_MINUS:
				tap("minus", pointer)
	elif e is InputEventScreenTouch:
		last_touch = time
		if e.pressed:
			fingers[e.index] = e.position
			if fingers.size() == 1:
				start_input(e.position)
			else:
				pinch = true
				pressed = false
				drag = false
				if sketching:
					clear_claim()
		else:
			fingers.erase(e.index)
			if not pinch:
				end_input(e.position)
			if fingers.is_empty():
				pinch = false
				drag = false
	elif e is InputEventScreenDrag:
		last_touch = time
		if pinch and fingers.size() == 2 and page in ["", "watch"]:
			var a = fingers.values()
			var d = a[0].distance_to(a[1])
			fingers[e.index] = e.position
			a = fingers.values()
			if d >= 5:
				sea.rescale((a[0] + a[1]) * .5, sea.zoom * a[0].distance_to(a[1]) / d)
		else:
			fingers[e.index] = e.position
			move_input(e.position)
	elif e is InputEventMouse:
		if last_touch > 0 and time - last_touch < .5:
			return
		if e is InputEventMouseMotion:
			move_input(e.position)
		elif e is InputEventMouseButton:
			match e.button_index:
				MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
					var button = 0 if e.button_index == MOUSE_BUTTON_LEFT else e.button_index
					if e.pressed and not pressed:
						start_input(e.position, button)
					elif not e.pressed and pan_button == button:
						end_input(e.position)
				MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
					if e.pressed and not sketching and page in ["", "watch"] and hit(e.position) == "":
						sea.rescale(
							e.position,
							sea.zoom * (1.22 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1. / 1.22)
						)
	elif e is InputEventMagnifyGesture and page in ["", "watch"]:
		sea.rescale(e.position, sea.zoom * e.factor)
	elif e is InputEventPanGesture and page in ["", "watch"]:
		sea.focus += e.delta * 12. / sea.factor
		sea.change()


func inspect_citizen():
	var i = citizen[0]
	var h = citizen[1]
	var s = game.s
	var v = s.villages[i]
	if s.who[i] < 0 or h >= v.n:
		citizen = []
		return
	var person = game.Hearth
	var k = person.role(v, h)
	var x = size.x * .5
	var y = size.y - 124
	var b = Rect2(x - 338, y, 676, 108)
	target(b, "block")
	panel(b, Color("10232af7"), GOLD, 7)
	var img = sea.parish.art["villager%d_0" % [[0, 4, 5, 1, 2, 0][k]]]
	draw_texture_rect(img, Rect2(x - 316, y + 24, 48, 60), false)
	text_at(x - 248, y + 38, person.name_for(v, h) + "   ·   " + L.t(person.JOB[k]), 23, BONE, head, 0, 325)
	text_at(x - 248, y + 71, person.task(v, h, now()), 19, MINT, bold, 0, 325)
	text_at(x + 110, y + 38, game.title(i), 18, C[s.who[i]], bold, 0, 157)
	text_at(x + 110, y + 70, L.t("hud.villagers") + str(v.n), 16, LOW)
	btn(Rect2(x + 282, y + 12, 40, 38), "close", "×", false, 22)
