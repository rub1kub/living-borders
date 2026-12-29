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
var serif = preload("res://fonts/Vollkorn.ttf")
var body = preload("res://fonts/GolosText.ttf")
var bold = FontVariation.new()
var head = FontVariation.new()
var sounds = {}
var ambient = AudioStreamPlayer.new()
var audible = true
var last_sound = -1.
const DEFAULTS = {
	"language": "ru",
	"ui": 80,
	"text": 100,
	"soft": 65,
	"volume": 80,
	"names": true,
	"resources": true,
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
	options.volume = clampi(options.volume, 0, 100)
	apply_options()


func apply_options():
	if L.current != options.language:
		notice = ""
	options.language = L.select(options.language)
	if is_instance_valid(addr):
		addr.placeholder_text = L.t("common.host_ip")
	audible = options.sound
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


func restore_options():
	options = DEFAULTS.duplicate()
	set_option("ui", 80)


func gain():
	return linear_to_db(maxf(.001, float(options.volume) / 80.))


var addr: LineEdit
var last_deal = 0
var last_tick = 0
var old_log = []
var was_alive = true
var last_result = false
var fingers = {}
var last_touch = 0.
var pinch = false


func _exit_tree():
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
	bold.base_font = body
	bold.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("weight"): 600}
	head.base_font = serif
	head.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("weight"): 650}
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
	set_audio()
	get_viewport().size_changed.connect(layout)
	layout()


func layout():
	sea.change()
	sea.queue_redraw()
	queue_redraw()


func set_audio():
	add_child(ambient)
	for k in ["harbour", "paper", "wood"]:
		var path = "res://audio/" + k + ".wav"
		if ResourceLoader.exists(path):
			sounds[k] = load(path)
	if sounds.has("harbour") and not OS.get_cmdline_user_args().has("--silent"):
		ambient.stream = sounds.harbour
		ambient.stream.loop_begin = 0
		ambient.stream.loop_end = 1543500
		ambient.stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		ambient.volume_db = -40
		ambient.play()


func play_fx(k, is_move = false):
	if (
		not audible
		or not options.volume
		or not sounds.has(k)
		or time - last_sound < .13
		or OS.get_cmdline_user_args().has("--silent")
	):
		return
	if is_move and time - last_move_sound < .35:
		return
	if is_move:
		last_move_sound = time
	last_sound = time
	var a = AudioStreamPlayer.new()
	add_child(a)
	a.stream = sounds[k]
	a.volume_db = (-10. if is_move else -7.) + gain()
	a.pitch_scale = randf_range(.952, 1.035)
	a.finished.connect(a.queue_free)
	a.play()


func now():
	return game.s.t + frac


func toast(msg):
	notice = msg
	until = time + 3.4


func reset(ready_image: Image = null):
	clear_claim()
	citizen = []
	hidden_hud = false
	game = Game.new(0, chosen_world)
	if sea.map_data != chosen_world:
		sea.set_world(chosen_world, ready_image)
	frac = 0.
	me = 0
	last_tick = 0
	last_deal = 0
	was_alive = true
	last_result = false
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
		sea.focus = game.map_data.sites[game.capital(me)].lerp(sea.world_size * .5, .42 / game.map_data.scale)
		sea.change()
	page = ""
	paused = false
	addr.hide()


func open_menu(k):
	clear_claim()
	if k == "title":
		demo.show_title(self)
	if k != "atlas":
		atlas.hide()
	page = k
	paused = net.mode == 0
	popup = ""
	addr.visible = k == "join"


func _process(dt):
	if net == null:
		return
	room.poll(self)
	time += dt
	if page in ["title", "watch"]:
		demo.advance(self, dt)
	sea.clock = now() if page in ["title", "watch"] else time
	if ambient.playing:
		ambient.volume_db = move_toward(
			ambient.volume_db, -13. + gain() if audible and options.volume else -80., dt * 80
		)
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
	observe()
	if page == "watch" or (page == "" and game.s.winner < 0):
		var d = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		if d.length() > 0 and not sketching:
			sea.focus += d * dt * 330. / sea.factor
			sea.change()
	if quote and not sketching and quoted_at != game.s.t:
		refresh_claim()
	sea.active = selected if page == "" else -1
	sea.hover = (
		site_at(pointer)
		if not hidden_hud and page == "" and hit(pointer) == "" and popup == "" and not drag and not quote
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
	if s.t != last_tick:
		if net.mode == 2:
			frac = 0.
		if popup == "diplomacy" and (not game.alive(partner) or game.countries() < 3):
			popup = ""
		last_tick = s.t
		if s.log.size() > 0 and s.log[0] != old_log:
			old_log = s.log[0]
			if options.notices or s.t in [game.open_at, game.cumulative_at]:
				toast(game.event_text(old_log))
	if s.deal != last_deal:
		last_deal = s.deal
		if game.alive(me) and s.f[me].hand.size() > 0:
			play_fx("paper")
			if options.notices:
				toast(L.t("hud.new_cards_c"))
	if not s.f[me].hand and popup == "draft":
		popup = ""
	if not game.alive(me) and was_alive:
		was_alive = false
		popup = ""
		selected = -1
	if not last_result and (s.winner >= 0 or not was_alive):
		last_result = true
		hidden_hud = false
		clear_claim()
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
			play_fx("paper")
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
	sz = font_pixels(sz)
	s = str(s)
	var xx = float(x)
	var len = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	if ww > 0 and len > ww:
		sz = maxi(13, int(sz * ww / len))
		len = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	if align == 1:
		xx -= len * .5
	elif align == 2:
		xx -= len
	var p = Vector2(round(xx), round(y))
	if outline > 0:
		draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, outline, Color("0d2022f0"))
	draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, c)


func center(x, y, s, sz = 20, c = BONE, f = null, ww = -1, outline = 0):
	text_at(x, y, s, sz, c, f, 1, ww, outline)


func font_pixels(sz):
	return roundi(sz * options.text * .01) if sz <= 32 else sz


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
		if quote and not sketching:
			draw_claim_panel()
		elif sketching:
			pass
		elif popup == "draft":
			draft()
		elif popup == "book":
			collection()
		elif popup == "news":
			news()
		elif popup == "diplomacy":
			diplomacy.draw(self, partner)
		elif citizen:
			inspect_citizen()
		elif selected >= 0:
			inspector()
		elif moving >= 0:
			hint(L.t("hud.choose_adjacent_unclaimed_land_for_the"))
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
		warnings()
	if (
		notice != ""
		and time < until
		and page in ["", "title", "join", "network", "setup", "lobby"]
		and (not notice.begins_with(L.t("hud.new_cards")) or popup == "" and game.s.f[me].hand)
	):
		var w = body.get_string_size(notice, HORIZONTAL_ALIGNMENT_LEFT, -1, font_pixels(17)).x + 38
		panel(Rect2(x - w * .5, 84, w, 35), Color("10232af0"), LINE, 4)
		center(x, 108, notice, 17, BONE)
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
	var near = game.reach(me)
	for i in sea.visible_sites:
		var pt = sea.screen(game.map_data.sites[i])
		if pt.x < 0 or pt.x > size.x or pt.y < 25 or pt.y > size.y - 18:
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
			var box = Rect2(pt.x - 42, pt.y + dy, 84, 28)
			panel(box, Color("10232af6"), C[job.f], 3)
			icon("guard" if job.kind == 2 else "wood", pt.x - 22, pt.y + dy + 14, 20)
			center(pt.x + 10, pt.y + dy + 20, str(job.end - s.t) + L.t("hud.s"), 16, BONE, bold)
			if not labelled:
				continue
		if f >= 0 and i == game.capital(f) or i == 20:
			if not options.names and i != 20 and i != selected:
				continue
			var nameplate = L.t("hud.beacon") if i == 20 else game.title(i)
			var col = C[f] if f >= 0 else BONE
			var y = pt.y + 15 + minf(9, sea.zoom * 3)
			if i != 20:
				y = pt.y - 56 * sea.factor
				if y < 99:
					y = pt.y + 34 * sea.factor
			if sea.detail > 1.65 and i != 20:
				if i != selected and i != sea.hover:
					continue
				y = pt.y - 59 * sea.factor
			if i == 20 and f >= 0:
				nameplate += "   " + str(60 - s.held) + L.t("hud.s")
			center(pt.x, y + 4, nameplate, 23, col, head, -1, 6)
			if i == game.capital(me):
				var width = head.get_string_size(nameplate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_pixels(23)).x
				for q in [-1, 1]:
					diamond(Vector2(pt.x + (width * .5 + 11) * q, y - 4), 6, DARK)
					diamond(Vector2(pt.x + (width * .5 + 11) * q, y - 4), 3, GOLD)
		elif f == -1 and (i in near or moving >= 0 and i in game.adj[moving]):
			if i == selected:
				var dims = (sea.sprites["town" + str(me)].get_size() * sea.factor).round()
				draw_texture_rect(
					sea.sprites["town" + str(me)],
					Rect2((pt - Vector2(dims.x * .5, dims.y)).round(), dims),
					false,
					Color(1., 1., .86, .79)
				)
				continue
			var q = pt - Vector2(0, 4)
			var h = i == sea.hover or selected == i
			if options.resources or h or moving >= 0:
				var marked = quote and i in quote.towns
				draw_circle(q, 16 if marked else 14, GOLD if marked else Color("18302ca8"))
				draw_circle(q, 13, Color("152a29df"))
				icon("food" if game.is_crop(i) else "wood", q.x, q.y, 22)
		elif f >= 0 and options.names and (sea.detail > 1.5 and sea.detail < 2.4 or i == sea.hover):
			center(pt.x, pt.y + 24, game.title(i), 17, BONE, bold, 176, 5)
	if sea.hover >= 0 and sea.hover != selected and s.who[sea.hover] < 0 and sea.hover != 20:
		var idx = sea.hover
		var pt = sea.screen(game.map_data.sites[idx])
		var desc = L.t("hud.fields") if game.is_crop(idx) else L.t("hud.forest")
		var q = Rect2(pt.x - 110, pt.y - 78, 220, 34)
		panel(q, INK, LINE, 4)
		center(pt.x, q.position.y + 23, game.title(idx) + "   ·   " + desc, 17, BONE, bold, 204)


func hud():
	var s = game.s
	var p = s.f[me]
	var x = size.x * .5
	var y = size.y
	var b = Rect2(22, 19, 370, 62)
	panel(b)
	icon("banner", 57, 52, 46)
	var hovering = target(b, "home")
	for j in 3:
		var px = 112 + 94 * j
		if j > 0:
			draw_line(Vector2(px - 26, 36), Vector2(px - 26, 65), Color("40504c"))
		icon(["food", "wood", "guard"][j], px, 49, 32)
		var val = [str(p.g), str(p.w), str(p.u) + "/" + str(game.cap(me))][j]
		text_at(px + 22, 58, val, 22, BONE, bold, 0, 53)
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
				(L.t("hud.holding") if who == me else game.title(game.capital(who)))
				+ "   ·   "
				+ str(s.held)
				+ L.t("hud.of_60_s")
			)
		elif attempt:
			message = (
				(L.t("hud.your_squad") if attempt.f == me else game.title(game.capital(attempt.f)))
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
	var rx = size.x - 305
	panel(Rect2(rx, 19, 282, 54))
	text_at(rx + 19, 53, fmt(s.t), 20, BONE, bold)
	for j in 3:
		var a = Vector2(rx + 118 + 59 * j, 46)
		var q = Rect2(a.x - 26, a.y - 22, 52, 44)
		var high = target(q, ["pause", "speed", "menu"][j] if net.mode == 0 or j == 2 else "block")
		var tint = GOLD if high or (not j and paused) else BONE
		if j != 2 and net.mode != 0:
			tint = DIM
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
	var cb = Rect2(22, y - 87, 216, 64)
	var oncard = false
	if popup != "draft":
		oncard = target(cb, "cards")
		panel(cb, Color("253331") if have else INK, GOLD if have or oncard else LINE)
		icon("cards", 57, y - 55, 42)
		text_at(
			87, y - 57, L.t("hud.pick_a_card") if have else L.t("hud.cards"), 18, GOLD if have else BONE, bold
		)
		text_at(
			87, y - 35, (L.t("hud.auto_pick") if have else L.t("hud.next_draw")) + fmt(s.next - s.t), 15, LOW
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
	if hovering:
		var inc = game.income(me)
		panel(Rect2(22, 90, 373, 112))
		text_at(
			38,
			117,
			game.title(game.capital(me)) + "   ·   " + str(game.count(me)) + L.t("hud.village_s"),
			20,
			C[me],
			head
		)
		text_at(38, 143, L.t("hud.in_s_food_wood") % [15 - s.t % 15, inc[0], inc[1]], 17, BONE)
		text_at(38, 166, L.t("hud.replacing_a_squad_costs_2_food"), 16, LOW)
		text_at(38, 187, L.t("hud.click_to_find_your_capital"), 15, DIM)
	if oncard:
		btn(
			Rect2(23, y - 133, 215, 38),
			"block",
			"C   ·   " + (L.t("hud.pick_a_card_2") if have else L.t("hud.collection")),
			false,
			16
		)
	if paused:
		center(x, 150 if time < until and notice else 111, L.t("hud.paused"), 25, GOLD, head, -1, 5)


func hint(msg):
	var box = Rect2(size.x * .5 - 255, size.y - 78, 510, 49)
	panel(box, Color("10232ae9"), LINE)
	center(box.get_center().x, box.end.y - 17, msg, 18, BONE, bold, 485)


func site_at(p):
	if sea.overview and moving < 0:
		var label = overview.pick(p)
		if label >= 0 and label < game.s.who.size():
			return label
		var closest = -1
		var best = INF
		for id in sea.visible_sites:
			var owner = game.s.who[id]
			if owner < 0 and id != Game.BEACON:
				continue
			var radius = 19.0 if id == Game.BEACON or game.capital(owner) == id else 11.0
			var score = sea.screen(game.map_data.sites[id]).distance_squared_to(p) / (radius * radius)
			if score < 1. and score < best:
				closest = id
				best = score
		return closest
	var i = sea.at(p)
	if i < 0:
		return -1
	var world = sea.world(p) - game.map_data.sites[i]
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
	if line_points.size() >= 3:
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
	if quote.towns:
		var i = quote.towns[0]
		summary = (
			(L.t("hud.found_a_village") if game.s.who[i] < 0 else L.t("hud.attack")) + " · " + game.title(i)
		)
		if quote.towns.size() > 1:
			summary += "  +" + str(quote.towns.size() - 1)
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


func warnings():
	var s = game.s
	for j in s.jobs:
		if j.kind == Game.ATTACK and s.who[j.b] == me:
			var extra = "   ·   " + str(j.end - s.t) + L.t("hud.s")
			var str1 = L.t("hud.militia") if j.get("militia", false) else L.t("hud.under_attack")
			btn(
				Rect2(size.x - 334, 85, 310, 42),
				"alert" + str(j.b),
				str1 + "   " + game.title(j.b) + extra,
				true,
				16
			)
			return
	for v in s.offers.values():
		if v[1] == me and popup != "diplomacy":
			var title = [L.t("hud.truce"), L.t("hud.trade"), L.t("hud.trade"), L.t("hud.gift")][v[3]]
			btn(
				Rect2(size.x - 344, 85, 320, 42),
				"talk" + str(v[0]),
				(
					title
					+ "   ·   "
					+ game.title(game.capital(v[0]))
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
	var y = size.y - 453
	panel(Rect2(x - 535, y, 1070, 433), Color("0c2029f9"), GOLD, 8)
	target(Rect2(x - 535, y, 1070, 433), "block")
	text_at(x - 508, y + 43, L.t("hud.your_nation_s_fate"), 29, BONE, head)
	center(x + 40, y + 39, L.t("hud.pick_one_of_three_auto_pick") + fmt(s.next - s.t), 17, LOW)
	btn(Rect2(x + 326, y + 13, 133, 38), "book", L.t("hud.cards_held"), false, 16)
	btn(Rect2(x + 472, y + 13, 42, 38), "close", "×", false, 22)
	for j in 3:
		var i = p.hand[j]
		var k = int(i / 3)
		var a = Rect2(x - 510 + j * 346, y + 67, 328, 344)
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
				top + 285,
				"+ " + L.t(Game.BONUSES[k]) + " ×" + str(game.family(me, k) + 1),
				16,
				GOLD,
				bold,
				0,
				299
			)
		btn(Rect2(left + 14, top + 295, 300, 37), "take" + str(i), L.t("hud.take"), h, 17)


func collection():
	var p = game.s.f[me]
	var b = base_window(L.t("hud.your_nation_s_cards"), 990, 568)
	var l = b.position.x
	var top = b.position.y
	center(size.x * .5, top + 77, L.t("hud.star_a_card_to_see_it"), 17, LOW)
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
	text_at(x, b.position.y + 123, L.t("hud.capture_every_capital_or_hold_the"), 17, BONE)
	text_at(
		x, b.position.y + 149, L.t("hud.cumulative_from") % fmt(game.cumulative_at), 17, LOW, body, 0, 590
	)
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
		info = L.t("hud.your_land") if mine else game.title(game.capital(f))
		if i == game.capital(f):
			info = L.t("hud.capital") + (L.t("hud.yours") if mine else L.t("hud.rival"))
		if i == 20:
			info = L.t("hud.held_by") + game.title(game.capital(f))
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
		text_at(bx, top + 39, what + "   ·   " + game.title(game.capital(job.f)), 21, C[job.f], bold, 0, 440)
		var msg = L.t("hud.s_left") % (job.end - s.t)
		if job.kind == 2:
			msg += L.t("hud.strength_defense") % [job.power, game.defence(i)]
		text_at(bx, top + 69, msg, 18, BONE)
		if mine and job.kind == 2 and job.b == i:
			var r = game.rate(me, i, 8)
			btn(
				Rect2(bx, top + 86, 365, 45),
				"defend",
				r.err if r.err else L.t("hud.militia_2_squads_2_defense"),
				not r.err,
				17,
				not not r.err
			)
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
		if s.build[i] == 0:
			text_at(bx, top + 38, L.t("hud.special_building_6_wood_9_s"), 18, BONE, bold)
			for n in 3:
				var xx = bx + n * 164
				btn(
					Rect2(xx, top + 55, 154, 42),
					"build" + str(n + 1),
					L.t(Game.KINDS[n + 1]),
					false,
					18,
					s.f[me].w < 6
				)
				center(
					xx + 77,
					top + 119,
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
				L.t("hud.route_open") if i in game.connected(me) else L.t("hud.cut_off_from_the_capital"),
				18,
				LOW
			)
		if i != game.capital(me) and s.f[me].move > 0:
			btn(Rect2(left + 142, top + 84, 115, 43), "move", L.t("hud.move"), false, 15)
		return
	var settle = f < 0 and i != 20
	if settle and moving < 0:
		text_at(bx, top + 46, L.t("hud.outline_a_site_for_your_village"), 23, BONE, head)
		text_at(bx, top + 79, L.t("hud.left_drag_to_include_part_of"), 17, LOW, body, 0, 455)
		text_at(bx, top + 111, L.t("hud.circle_the_resource_icon_cost_scales"), 17, LOW, body, 0, 455)
		return
	var r = game.rate(me, i, Game.SETTLE if settle else Game.ATTACK)
	var prompt = (
		L.t("hud.found_a_village_2")
		if settle
		else L.t("hud.take_the_beacon_2") if i == 20 else L.t("hud.launch_attack")
	)
	var label = ""
	if r.a >= 0:
		label = game.title(r.a) + "  →  " + game.title(i) + "    ·    " + str(r.time) + L.t("hud.s")
		if not settle:
			label += L.t("hud.strength") + str(r.power)
	else:
		label = L.t("hud.claim_neighboring_land_first")
	if moving >= 0:
		r = game.rate(me, i, Game.MOVE, moving)
		prompt = L.t("hud.relocate")
		label = game.title(moving) + "   →   " + game.title(i)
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
		if game.iced(r.a, i):
			text_at(tx + 2, top + 70, L.t("hud.ice_road"), 17, LOW)
	btn(Rect2(bx, top + 90, 261, 45), "confirm", r.err if r.err else prompt, not r.err, 17, not not r.err)
	if f >= 0 and not mine and game.countries() > 2:
		btn(Rect2(bx + 275, top + 90, 198, 45), "talk" + str(f), L.t("hud.diplomacy"), false, 17)


func zoom_to(pos: Vector2):
	sea.focus = pos
	sea.zoom = maxf(1.45, game.map_data.scale * .88)
	sea.change()


func look_at_site(i):
	citizen = []
	selected = i
	popup = ""
	moving = -1
	if sea.overview:
		zoom_to(game.map_data.sites[i])
		return
	var pt = sea.screen(game.map_data.sites[i])
	if pt.y < 150 or pt.y > size.y - 230 or pt.x < 100 or pt.x > size.x - 100:
		sea.focus = game.map_data.sites[i] + Vector2(0, 35. / sea.factor)
		sea.change()


func close_panel():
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
	if page == "title" and key in ["watch", "watch_map"]:
		demo.enter(self, p, key == "watch_map")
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
			if popup != "" or selected != -1 or moving != -1 or citizen:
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
				zoom_to(game.map_data.sites[game.capital(me)])
			look_at_site(game.capital(me))
		"focus":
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
		"confirm":
			if selected < 0:
				return
			if moving >= 0:
				issue(Game.MOVE, selected, moving)
			elif s.who[selected] >= 0 or selected == 20:
				issue(Game.ATTACK, selected)
		"move":
			moving = selected
			selected = -1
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
				issue(Game.BUILD, selected, int(key.substr(5)))
			elif key.begins_with("take"):
				if issue(Game.PICK, int(key.substr(4)), player.draft):
					popup = ""
			elif key.begins_with("pin"):
				issue(Game.PIN, int(key.substr(3)))
			elif key.begins_with("alert"):
				look_at_site(int(key.substr(5)))
			elif key == "":
				if popup != "":
					popup = ""
					return
				if sea.detail >= 1.5 and moving < 0:
					var who = sea.parish.nearby(sea.world(p))
					if who:
						citizen = who
						selected = -1
						return
				citizen = []
				var site = site_at(p)
				if moving >= 0:
					if site >= 0 and site in game.adj[moving] and s.who[site] < 0 and site != 20:
						selected = site
					else:
						toast(L.t("hud.you_need_adjacent_unclaimed_land_to"))
				elif sea.overview and site < 0:
					selected = -1
					zoom_to(sea.world(p))
				elif site == selected and not sea.overview:
					selected = -1
				elif site >= 0:
					look_at_site(site)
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
	if net == null:
		return
	if page == "atlas" and e is InputEventKey and e.pressed and atlas.shortcut(e):
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_F2 and page == "":
			clear_claim()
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
				if quote:
					tap("claim_ok", pointer)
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
