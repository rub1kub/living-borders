extends Control
const L = preload("res://i18n/catalog.gd")

const Game = preload("res://game.gd")
const Sea = preload("res://sea.gd")
const Insignia = preload("res://insignia.gd")
const Heraldry = preload("res://heraldry.gd")
var C: Array:
	get:
		return sea.INKS
const INK = Color("10232a")
const DARK = Color("0a181f")
const LINE = Color("786849")
const GOLD = Color("ebc57c")
const BONE = Color("ffefd2")
const LOW = Color("afc2bc")
const DIM = Color("81948e")
const RED = Color("ff9b7d")
const MINT = Color("bad6a3")
var ledger = preload("res://ui/ledger.gd").new()
var overview = preload("res://ui/overview.gd").new()
const Room = preload("res://ui/room.gd")
var room = Room.new()
var demo = preload("res://ui/demo.gd").new()
var _remote_build: Thread
var chosen_world = Game.World.new()
var game
var sea = Sea.new()
var atlas = preload("res://ui/atlas.gd").new()
var hotkeys = preload("res://hotkeys.gd").new()
var window_mode := preload("res://window_mode.gd").new()
var soft_light = preload("res://soft_light.gd").new()
var claim_preview = PackedInt32Array()
var line_points = PackedVector2Array()
var quote = {}
var sketching = false
var pan_button = 0
var quoted_at = -1
var last_preview_ms = 0
var net
var directory := preload("res://directory.gd").new()
var discord := preload("res://discord_activity.gd").new()
var _last_presence := -1
var menu
var recap = preload("res://recap.gd").new()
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
var battle_until := 0.
var last_battle := {}
var pointer = Vector2(-1, -1)
var _placement_pointer := false
var down = Vector2.ZERO
var drag = false
var pressed = false
var pressed_id = ""
var _pressed_hand := -1
var _pressed_training := PackedInt64Array()
var _pressed_claim := PackedInt64Array()
var orders := preload("res://ui/map_orders.gd").new()
var _outline_drag := false
var buttons = []
var icons = {}
var almanac = preload("res://ui/cards.gd").new()
var layers = preload("res://ui/layers.gd").new()
const Fonts = preload("res://fonts/typefaces.gd")
var body := Fonts.body
var bold := Fonts.bold
var serif := Fonts.serif
var head := Fonts.head
var soundscape = preload("res://soundscape.gd").new()
var mic = preload("res://ui/voice_panel.gd").new()
var muted := false
var nickname := ""
var profile = preload("res://ui/profile.gd").new()
var steam = preload("res://steam_bridge.gd").new()
var army = preload("res://ui/army.gd").new()
var inspector = preload("res://ui/site.gd").new()
var combat = preload("res://ui/combat.gd").new()
var war_prompt := -1
var _war_checked := {}
var _war_until := 0.
var _war_message := ""
var march_origin := -1
var march := preload("res://ui/march.gd").new()
var bulletin := preload("res://ui/dialog_layout.gd").new()
const SIDE_PANELS := ["army", "news", "country", "diplomacy", "stock", "progress", "draft", "book", "plans"]
var builder = preload("res://ui/construction.gd").new()
var deliveries = preload("res://ui/deliveries.gd").new()
var counted_choices := 0
var last_era := 0
var last_beacon := -1
var beacon_until := 0.
var draw_time := -20.
var last_alert := -1
var last_attack := -1
var audible = true
const DEFAULTS = {
	"language": "ru",
	"window_mode": "",
	"window_back": "",
	"window_rect": Rect2i(),
	"window_screen": -1,
	"ui": 80,
	"text": 100,
	"soft": 65,
	"volume": 80,
	"names": true,
	"floaters": true,
	"nickname": "",
	"flag": "",
	"color": -1,
	"steam_name": false,
	"weather": true,
	"compact": true,
	"gentle_bots": true,
	"effects": 65,
	"ambience": 32,
	"music": 25,
	"spaced_music": true,
	"mic": false,
	"discord": true,
	"voice": 70,
	"hints": true,
	"notices": true,
	"day": true,
	"life": true,
	"sound": true
}
const PREFS = "user://interface.cfg"
var options = DEFAULTS.duplicate()

var hidden_hud = false


func load_options():
	hotkeys.load_bindings()
	var prefs = ConfigFile.new()
	if prefs.load(PREFS) == OK:
		for k in DEFAULTS:
			var value = prefs.get_value("interface", k, DEFAULTS[k])
			if typeof(value) == typeof(DEFAULTS[k]):
				options[k] = value
	var identity := Heraldry.preferences(options)
	options.color = identity.color
	options.flag = identity.flag.hex_encode()
	options.ui = clampi(options.ui, 65, 110)
	options.text = clampi(options.text, 90, 115)
	options.soft = clampi(options.soft, 0, 100)
	for key in ["volume", "music", "effects", "ambience", "voice"]:
		options[key] = clampi(options[key], 0, 100)
	window_mode.setup(get_window(), options)
	apply_options()


func apply_options():
	if L.current != options.language:
		notice = ""
	options.language = L.select(options.language)
	if is_instance_valid(addr):
		addr.placeholder_text = L.t("directory.entry" if directory.configured else "directory.ip")
	audible = options.sound
	if is_inside_tree():
		soundscape.apply_levels(self)
	nickname = steam.nickname() if options.steam_name else ""
	if not nickname:
		nickname = Game.clean_name(options.nickname)
	if nickname.is_empty():
		nickname = L.t("room.player")
	soft_light.set_softness(options.soft)
	get_window().content_scale_size = Vector2i((Vector2(1440, 840) * 100. / float(options.ui)).round())
	if is_inside_tree():
		queue_redraw()
	if discord.is_inside_tree():
		configure_presence()


func configure_presence():
	var id := OS.get_environment("TIDE_DISCORD_ID")
	if id.is_empty():
		id = ProjectSettings.get_setting("tide/discord/application_id", "")
	var available := DisplayServer.get_name() != "headless" and "--silent" not in OS.get_cmdline_user_args()
	discord.configure(id, options.discord and available)
	_last_presence = -1


func _update_presence():
	# Send only built-in, translated labels. The room ID belongs in an
	# invitation and never in a player's public activity.
	var now_ms := Time.get_ticks_msec()
	if now_ms < _last_presence or discord.status in ["off", "missing"]:
		return
	_last_presence = now_ms + 1000
	var first := "menu.main_menu"
	var second := ""
	var online: bool = net.mode != net.SOLO
	if running:
		first = "menu.multiplayer" if online else "room.solo"
		second = "presence.watching" if spectating else "presence.result" if page == "result" else Room.MODES[game.s.team_mode]
	elif page == "lobby":
		first = "menu.lobby"
		second = Room.MODES[net.team_mode]
	elif page in ["network", "servers", "join", "connecting"]:
		first = "menu.multiplayer"
	elif page == "atlas":
		first = "presence.atlas"
	elif page == "watch":
		first = "presence.watching"
	elif page == "setup":
		first = "room.solo"
	discord.set_activity(L.t(first), L.t(second) if second else "", "",
		net.humans if online else 0, net.player_limit if online else 0)


func _focus_lost():
	march.reset()
	hotkeys.clear_focus()
	# Alt-tab and the desktop overlay must release push-to-talk and pointer
	# captures. Do not accidentally finish a building or border on refocus.
	mic.stop()
	profile.release()
	pressed = false
	drag = false
	pinch = false
	pan_button = 0
	fingers.clear()
	if sketching:
		clear_claim()


func set_option(k, v):
	options[k] = v
	window_mode.capture(options)
	save_options()
	apply_options()


func save_options():
	var prefs = ConfigFile.new()
	for setting in options:
		prefs.set_value("interface", setting, options[setting])
	prefs.save(PREFS)


func set_nickname(value: String):
	options.steam_name = false
	set_option("nickname", Game.clean_name(value))


func restore_options():
	var previous = options
	options = DEFAULTS.duplicate()
	for k in ["nickname", "flag", "color", "steam_name"]:
		options[k] = previous[k]
	window_mode.reset()
	set_option("ui", 80)


func gain(channel: String):
	return linear_to_db(maxf(.0001, float(options.volume) * options[channel] / 10000.))


var addr: LineEdit
var last_deal = 0
var last_sets := []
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
	if window_mode.capture(options):
		save_options()
	steam.stop()
	directory.stop()
	mic.stop()
	room.shutdown()
	if _remote_build != null:
		_remote_build.wait_to_finish()
		_remote_build = null


func _ready():
	steam.setup()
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
	for k in ["gold", "science", "army", "diplomacy", "layers", "trade", "alarm", "defence", "attack", "era", "sea", "magic", "craft", "nomads"]:
		icons[k] = Insignia.icon(k)
	add_child(sea)
	sea.setup(self)
	add_child(soft_light)
	net = load("res://net.gd").new()
	add_child(net)
	net.app = self
	directory.setup()
	add_child(discord)
	configure_presence()
	menu = load("res://ui/folio.gd").new()
	menu.app = self
	atlas.setup(self)
	addr = LineEdit.new()
	addr.visible = false
	addr.placeholder_text = L.t("directory.entry" if directory.configured else "directory.ip")
	addr.alignment = HORIZONTAL_ALIGNMENT_CENTER
	addr.add_theme_font_override("font", body)
	addr.add_theme_font_size_override("font_size", 21)
	addr.max_length = 64
	addr.context_menu_enabled = false
	add_child(addr)
	profile.setup(self)
	set_audio()
	get_window().focus_exited.connect(_focus_lost)
	get_viewport().size_changed.connect(layout)
	layout()


func layout():
	sea.change()
	sea.queue_redraw()
	queue_redraw()


func set_audio():
	muted = OS.get_cmdline_user_args().has("--silent")
	if not muted:
		soundscape.setup(self)


func play_fx(k, is_move = false, channel = "effects"):
	soundscape.cue(self, k, is_move, channel)


func now():
	return game.s.t + frac


func toast(msg):
	notice = msg
	until = time + 3.4


func reset(ready_image: Image = null):
	march.reset()
	march_origin = -1
	war_prompt = -1
	_war_checked.clear()
	_war_until = 0.
	_war_message = ""
	mic.stop()
	clear_claim()
	builder.close()
	inspector.reset()
	deliveries.clear()
	layers.mode = layers.WORLD
	layers.resource = 0
	last_alert = -1
	last_attack = -1
	combat.shown = PackedInt64Array()
	combat.pressed = PackedInt64Array()
	combat.support_terms.clear()
	combat.held_support = PackedInt64Array()
	last_battle = {}
	battle_until = 0.

	hidden_hud = false
	game = Game.new(0, chosen_world)
	Heraldry.solo(game, options)
	game.set_nick(0, nickname)
	game.s.beacon = room.beacon
	if sea.map_data != chosen_world:
		sea.set_world(chosen_world, ready_image)
	frac = 0.
	me = 0
	last_tick = 0
	last_deal = 0
	last_sets = []
	last_sets.resize(Game.FAMILIES.size())
	last_sets.fill(0)
	counted_choices = 0
	last_era = 0
	last_beacon = -1
	beacon_until = 0.
	draw_time = -20.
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
	directory.stop()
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
	march.reset()
	war_prompt = -1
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
	menu.history.open = false
	paused = net.mode == 0
	popup = ""
	addr.visible = k == "join"
	profile.update(self)


func _process(dt):
	if net == null:
		return
	room.poll(self)
	directory.poll(self)
	steam.update(self, dt)
	sea.sync_identity(game)
	_update_presence()
	time += dt
	if page in ["title", "watch"]:
		demo.advance(self, dt)
	sea.clock = now() if running or page in ["title", "watch"] else time
	soundscape.mix(self, dt)
	mic.mix(self)
	profile.update(self)
	if net.placement.active:
		net.placement.update(self, dt)
		return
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
	march.validate(self)
	deliveries.update(self, dt)
	builder.refresh(self)
	if page == "watch" or (page == "" and game.s.winner < 0 and not net.comms.opened):
		var d = hotkeys.pan(self)
		if d.length() > 0 and not sketching and march.source < 0:
			sea.focus += d * dt * 330. / sea.factor
			sea.change()
	if quote and not sketching and quoted_at != game.s.t:
		refresh_claim()
	orders.update(self)
	sea.active = (march.target if march.source >= 0 else selected) if page == "" else -1
	if orders.hover.has("q") and orders.hover.site >= 0:
		sea.active = orders.hover.site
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


func _check_wars():
	var s = game.s
	# A declaration can arrive without a tick advancing, including on a
	# guest. Track the public declaration time, independent of the log cap.
	var names := PackedStringArray()
	for declaration in s.get("wars", {}).values():
		if declaration[1] != me or declaration[2] <= _war_checked.get(declaration[0], -1):
			continue
		_war_checked[declaration[0]] = declaration[2]
		if declaration[2] + 4 >= s.t:
			names.append(game.country(declaration[0]))
	if not names.is_empty() and game.alive(me):
		_war_message = L.t("war.declared") % names[0] if names.size() == 1 else L.t("war.several") % ", ".join(names)
		_war_until = time + 4.5
		play_fx("bell")


func observe():
	var s = game.s
	if not running:
		return
	recap.update(game, me)
	var incoming = danger()
	if incoming and (incoming.start != last_alert or incoming.b != last_attack):
		last_alert = incoming.start
		last_attack = incoming.b
		play_fx("march" if incoming.f == me else "bell")
		if incoming.b == game.capital(me):
			hidden_hud = false
	elif not incoming:
		last_alert = -1
		last_attack = -1
	if s.t != last_tick:
		if net.mode == 2:
			frac = 0.
		if popup in ["diplomacy", "country"] and not game.alive(partner):
			popup = ""
		last_tick = s.t
		if s.log.size() > 0 and s.log[0] != old_log:
			old_log = s.log[0]
			var objective: bool = s.beacon and s.t in [game.open_at, game.cumulative_at]
			var notable: bool = old_log[1] in ["event.fallen", "event.alliance", "event.alliance_end"]
			if time >= battle_until and time >= beacon_until and (objective or options.notices and (not options.compact or notable)):
				toast(game.event_text(old_log))
		elif options.notices and time >= battle_until and time >= beacon_until:
			var arrival = game.nomads.arrival(game, me)
			if arrival:
				toast(arrival)
		var returned: Dictionary = s.f[me].get("plot_return", {})
		if returned.get("at", -1) == s.t and time >= battle_until and time >= beacon_until:
			toast(L.t("plot.move_cancelled" if returned.moved else "plot.refunded"))
	if s.has("wars") and not s.wars.is_empty():
		_check_wars()
	if s.beacon and last_beacon != s.who[Game.BEACON]:
		last_beacon = s.who[Game.BEACON]
		beacon_until = time + 7.
		play_fx("signal")
		if last_beacon >= 0:
			toast(L.t("signal.taken") % game.country(last_beacon))
		else:
			toast(L.t("signal.free"))
	if last_era != s.f[me].era:
		last_era = s.f[me].era
		if game.alive(me) and time >= beacon_until and time >= battle_until:
			toast(L.t("era.reached") % Game.Chronicle.title(last_era))
			play_fx("ice")
	if s.deal != last_deal:
		last_deal = s.deal
		draw_time = time
		if game.alive(me) and s.f[me].hand.size() > 0:
			play_fx("deal")
	if last_sets.size() != Game.FAMILIES.size():
		last_sets.resize(Game.FAMILIES.size())
		last_sets.fill(0)
	if s.f[me].choices != counted_choices:
		counted_choices = s.f[me].choices
		for k in Game.FAMILIES.size():
			var level = game.family(me, k)
			if level > last_sets[k] and options.notices and game.alive(me) and time >= battle_until and time >= beacon_until:
				toast(L.t(Game.BONUSES[k]) + " ×" + str(level) + "   ·   " + game.bonus(k, level))
			last_sets[k] = level
	var history: Array = s.f[me].reports
	if history and history[0] != last_battle:
		last_battle = history[0]
		toast(combat.report(self, last_battle))
		battle_until = until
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
	if kind == Game.TRAIN:
		if net.training_pending(i):
			return false
		var held: bool = pressed and pressed_id == "train_" + str(i)
		ok = net.play(kind, i, v, _pressed_training if held else PackedInt64Array())
	elif net.mode:
		ok = net.play(kind, i, v)
	else:
		ok = game.act(me, kind, i, v)
	if ok:
		if kind == Game.PICK:
			play_fx("ice" if game.path_index(i) == 0 else "paper")
		elif kind == Game.TRAIN or (kind == Game.MUSTER and v in [Game.Muster.ADD, Game.Muster.CANCEL]):
			play_fx("coin")
		elif kind in [Game.MILITIA, Game.NAVAL]:
			play_fx("march")
		elif kind == Game.TREATY:
			play_fx("coin" if v == game.treaties.ACCEPT else "paper")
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
	if px < 18:
		px += 1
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
	if net.placement.active:
		_placement_pointer = true
		net.placement.draw(self)
		return
	if _placement_pointer:
		# The confirm button can sit directly over a building on the new
		# HUD. Forget this hover once, including after a network wait.
		pointer = Vector2(-1, -1)
		_placement_pointer = false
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
		layers.marks(self)
		world_marks()
		net.comms.draw_marks(self)
		if (sketching or quote) and march.target < 0:
			draw_claim_outline()
		hud()
		if march.source >= 0:
			march.draw(self)
		elif march.choosing:
			march.choices(self)
		elif popup == "plans":
			builder.menu.catalogue(self)
		elif popup == "layers":
			layers.menu(self)
		elif builder.active:
			builder.draw(self)
		elif quote and not sketching:
			draw_claim_panel()
		elif sketching:
			pass
		elif popup == "draft":
			almanac.draft(self)
		elif popup == "book":
			almanac.collection(self)
		elif popup == "army":
			army.draw(self)
		elif popup == "news":
			news()
		elif popup == "country":
			diplomacy.inspect(self, partner)
		elif popup == "stock":
			ledger.details(self)
		elif popup == "progress":
			ledger.progress(self)
		elif popup == "diplomacy":
			diplomacy.draw(self, partner)
		elif builder.picked >= 0:
			builder.draw_picked(self)
		elif selected >= 0:
			if spectating:
				demo.inspect(self, game, selected, "close")
			else:
				inspector.draw(self)
		elif moving >= 0:
			hint(L.t("plot.move_hint"))
		elif layers.mode != layers.WORLD:
			layers.legend(self)
		elif sea.overview and options.hints and not quote and game.s.t < (18 if options.compact else 60) and not game.s.f[me].settled:
			hint(L.t("hud.zoom_here"))
		elif _first_border_hint():
			hint(L.t("hud.hold_lmb_and_circle_land_along"))
		if popup == "" and not spectating and march.source < 0:
			orders.draw(self)
			warnings()
			if not quote and not sketching and not march.choosing and builder.source < 0:
				builder.menu.help(self)
		net.comms.draw(self)
		mic.draw(self)
	# The centre is shared. An active threat always gets the only alert slot.
	var urgent: bool = running and game.alive(me) and game.s.winner < 0 and (page == "" or net.mode != 0)
	var current: Dictionary = danger() if urgent else {}
	if current:
		combat.warning(self, current)
	elif _show_receipt():
		combat.receipt(self, notice, last_battle)
	elif urgent and time < _war_until:
		var w := minf(size.x - 48, bold.get_string_size(_war_message, HORIZONTAL_ALIGNMENT_LEFT, -1, font_pixels(18)).x + 42)
		var pos: float = (x + minf(295., size.x * .19)) if popup in SIDE_PANELS else x
		pos = minf(pos, size.x - w * .5 - 12.)
		panel(Rect2(pos - w * .5, 84, w, 36), Color("2a1d1bf6"), RED, 4)
		center(pos, 109, _war_message, 18, BONE, bold, w - 26)
	elif notice != "" and popup not in SIDE_PANELS and time < until and until != battle_until and page in ["", "title", "join", "servers", "network", "setup", "lobby"]:
		var w = minf(size.x - 52, body.get_string_size(notice, HORIZONTAL_ALIGNMENT_LEFT, -1, font_pixels(17)).x + 38)
		panel(Rect2(x - w * .5, 84, w, 35), Color("10232af0"), LINE, 4)
		center(x, 108, notice, 17, BONE, body, w - 28)
	hotkeys.hint(self)
	var cur = hit(pointer)
	var mouse = (
		Input.CURSOR_POINTING_HAND if cur not in ["", "block"] or sea.hover >= 0 else Input.CURSOR_ARROW
	)
	if drag:
		mouse = Input.CURSOR_CROSS if sketching or march.source >= 0 else Input.CURSOR_DRAG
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
				combat.marker(self, job, pt + Vector2(0, dy + 14))
			else:
				var box = Rect2(pt.x - 42, pt.y + dy, 84, 28)
				panel(box, Color("10232af6"), C[job.f], 3)
				icon("wood", pt.x - 22, pt.y + dy + 14, 20)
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
				y = pt.y - 57 * sea.factor - font_pixels(23) * .5
				if y < 99:
					y = pt.y + 34 * sea.factor
			if sea.detail > 1.65 and i != 20:
				if i != selected and i != sea.hover:
					continue
				y = maxf(145. if time < until and notice else 106., pt.y - 57 * sea.factor - font_pixels(23) * .5)
			if i == 20 and f >= 0:
				nameplate += "   " + str(60 - s.held) + L.t("hud.s")
			var style: Dictionary = overview.caption(self, nameplate, 23, col)
			var inset: float = style.width * .5 + 8.
			center(clampf(pt.x, inset, size.x - inset), y + 4, nameplate, style.size, style.color, style.font, -1, 4)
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
	var attack = danger()
	var alert_slot: bool = not attack.is_empty() or _show_receipt()
	ledger.draw(self, alert_slot)
	if not alert_slot and not s.beacon and not options.compact:
		var objective := Rect2(x - 149, 19, 298, 54)
		var over = target(objective, "news")
		panel(objective, INK, GOLD if over else LINE)
		icon("flag", x - 118, 46, 29)
		var status = L.t("battle.surviving") % [game.countries(), game.seats]
		if s.teams:
			var friends = game.side_alive(me)
			status = L.t("teams.count") % [friends, game.countries() - friends]
		center(x + 13, 53, status, 18, BONE, bold, 223)
	elif not alert_slot and s.beacon:
		var l = Rect2(x - 173, 19, 346, 54)
		var over = target(l, "focus")
		var beacon_alert: bool = time < beacon_until
		panel(l, Color("3d2b26") if beacon_alert else INK, GOLD if beacon_alert or over else LINE)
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
		if who >= 0:
			sea.draw_banner(self, who, Rect2(x + 129, 37, 30, 18))
	if page == "settings":
		return
	var live: bool = net.mode != 0
	var width := 166 if live else 282
	var rx = size.x - width - 23
	target(Rect2(rx, 19, width, 54), "block")
	panel(Rect2(rx, 19, width, 54))
	text_at(rx + 19, 53, fmt(s.t), 20, MINT if live else BONE, bold, 0, 77)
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
	var small_hand: bool = not have and options.compact
	var cue_width := clampf((113. if small_hand else 129.) / maxf(.34, get_viewport_transform().get_scale().x), 184. if small_hand else 234., 285.)
	var shelf: Rect2 = builder.menu.rect(self)
	var height := maxf(53. if small_hand else 64., shelf.size.y)
	var cb := Rect2(22, y - height - 22, cue_width, height)
	var center_y := cb.get_center().y
	almanac.anchor = cb
	var oncard = target(cb, "cards")
	var fresh: bool = have and popup not in ["draft", "book"] and time - draw_time < 5.
	var urgent: bool = have and s.next - s.t <= 7
	if fresh:
		var ring := minf(1., (time - draw_time) / 1.6)
		stroke(cb.grow(1 + 6 * ring), Color(GOLD, .75 * (1. - ring)), 8., 2.)
	panel(cb, Color("482e21") if urgent else Color("3f3521") if have else INK, RED if urgent else GOLD if have or oncard else LINE)
	if small_hand:
		icon("cards", 50, center_y, 33)
		text_at(76, center_y + 6, L.t("hud.next_draw") + fmt(s.next - s.t), 17, BONE, bold, 0, cb.size.x - 65)
	else:
		icon("cards", 57, center_y, 42)
		text_at(87, center_y - 2, L.t("deal.open") if fresh else L.t("hud.pick_a_card") if have else L.t("hud.cards"),
			18, GOLD if have else BONE, bold, 0, cb.size.x - 75)
		text_at(87, center_y + 20, (L.t("hud.auto_pick") if have else L.t("hud.next_draw")) + fmt(s.next - s.t),
			16, RED if urgent else BONE if have else LOW, body, 0, cb.size.x - 75)
	var r = Rect2(size.x - 307, y - 76, 284, 53)
	target(r, "block")
	panel(r)
	layers.button(self, Rect2(r.position.x + 4, y - 73, 52, 48))
	for j in 4:
		var px = r.position.x + 86 + 56 * j
		var key = ["news", "minus", "normal", "plus"][j]
		var over_btn = target(Rect2(px - 26, y - 73, 52, 48), key)
		if j == 0:
			icon("flag", px, y - 50, 29)
		elif j == 2:
			var indicator = L.t("hud.map") if over_btn else str(roundi(sea.detail * 100)) + "%"
			center(px, y - 43, indicator, 16, GOLD if over_btn else BONE, bold, 52)
		else:
			center(px, y - 42, "−" if j == 1 else "+", 28, GOLD if over_btn else BONE, bold)
	var room_for_shelf: bool = popup in ["draft", "book"] and shelf.position.x >= cb.end.x
	if (not popup or room_for_shelf) and not quote and not sketching and not builder.active and builder.source < 0:
		builder.menu.shelf(self)
	if paused and (not notice or time >= until):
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


func _first_border_hint() -> bool:
	return (
		options.hints
		and game.s.t < (18 if options.compact else 45)
		and not game.s.f[me].settled
		and game.count(me) == 1
		and game.s.jobs.all(func(j): return j.f != me)
		and game.s.claims.all(func(claim): return claim.f != me)
	)


func hint(msg):
	if net.comms.marking:
		return
	var hovered: String = hit(pointer)
	if hovered == "construct" or hovered.begins_with("plan_tool_"):
		return
	var box = Rect2(size.x * .5 - 309, size.y - 142, 618, 45)
	if sea.overview and moving < 0:
		box = overview.hint_area
		if not box.has_area():
			return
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
		return closest if closest >= 0 else sea.flag_at(p)
	var i = sea.at(p)
	if i < 0:
		return sea.flag_at(p)
	var world = sea.world(p) - game.positions[i]
	var occupied = game.s.who[i] >= 0 or i == 20
	var radius = maxf(26 if occupied else 10, 21. / sea.factor)
	var offset = 12 if occupied else 4
	if Vector2(world.x, maxf(0, absf(world.y + offset) - offset)).length() <= radius:
		return i
	return sea.flag_at(p)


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
		summary = L.t("war.survey")
	elif quote.get("blocked", 0) > 0:
		summary = L.t("borders.partial")
	elif quote.get("remote", false):
		summary = L.t("land.remote")
	elif quote.get("stroke", false):
		summary = L.t("borders.strip")
	if quote.err:
		summary = quote.err
	text_at(b.position.x + 21, y + 35, summary, 20, RED if quote.err else BONE, bold, 0, 417)
	var tx = x - 308
	if quote.cells.size() > 0:
		for key in ["u", "g", "w"]:
			if quote[key] <= 0:
				continue
			icon("guard" if key == "u" else "food" if key == "g" else "wood", tx, y + 67, 23)
			text_at(tx + 17, y + 74, str(quote[key]), 18, GOLD, bold)
			tx += 63
		text_at(tx + 2, y + 73, L.t("hud.s_area") % [quote.time, quote.cells.size()], 16, LOW, body, 0, 192)
	elif quote.town >= 0:
		text_at(tx - 10, y + 73, game.title(quote.town), 18, GOLD, bold, 0, 390)
	else:
		text_at(tx - 10, y + 73, L.t("hud.draw_a_new_border_or_press"), 16, LOW)
	var action := Rect2(x + 112, y + 24, 152, 51)
	if quote.town >= 0:
		btn(action, "claim_city", L.t("war.locate"), true, 18)
	else:
		btn(action, "claim_ok", L.t("hud.claim"), not quote.err, 18, not not quote.err)
	btn(Rect2(x + 274, y + 24, 46, 51), "claim_cancel", "×", false, 22)


func danger():
	return combat.danger(self)


func _show_receipt() -> bool:
	return (
		running and page == "" and popup == "" and selected < 0 and not spectating
		and not builder.active and not quote and not sketching and not net.comms.opened
		and not last_battle.is_empty() and until == battle_until and time < battle_until and notice != ""
	)


func warnings():
	var s = game.s
	for v in s.offers.values():
		if v[1] == me and popup != "diplomacy":
			var title = diplomacy.offer_title(v[3])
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


func news():
	var b := bulletin.side(self, L.t("hud.island_news"), 548., 518.)
	var s = game.s
	var x := b.position.x + 22.
	var y := b.position.y
	var w := b.size.x - 44.
	bulletin.text_at(x, y + 84, L.t("hud.nations_left") + str(game.countries()) + " / " + str(game.seats),
		19, GOLD, bold, 0, w)
	var rule := "hud.capture_every_capital_or_hold_the" if s.beacon else "teams.capital_hint" if s.teams else "room.capital_hint"
	bulletin.text_at(x, y + 116, L.t(rule), 18, BONE, body, 0, w)
	var tip: String = L.t("hud.cumulative_from") % fmt(game.cumulative_at) if s.beacon else L.t("battle.defend")
	bulletin.text_at(x, y + 144, tip, 17, LOW, body, 0, w)
	for j in s.log.size():
		var v = s.log[j]
		var row: float = y + 192 + 40 * j
		bulletin.text_at(x, row, fmt(v[0]), 17, GOLD, bold, 0, 61)
		bulletin.text_at(x + 72, row, game.event_text(v), 18, BONE, body, 0, w - 72.)
	if not s.log:
		bulletin.text_at(x, y + 202, L.t("hud.all_is_quiet_at_sea"), 20, LOW, serif, 0, w)


func zoom_to(pos: Vector2):
	sea.focus = pos
	sea.zoom = maxf(1.45, game.map_data.scale * .88)
	sea.change()


func look_at_site(i, origin := -1):
	march_origin = -1
	if origin >= 0 and origin < game.positions.size() and game.s.who[origin] == me and origin != Game.BEACON \
			and game.s.has("wars") and game.s.who[i] != me:
		march_origin = origin
	war_prompt = -1
	inspector.reset()
	builder.picked = -1
	assault_extra = game.suggest_attack(me, i, 2, -1, march_origin)
	combat.shown = PackedInt64Array()

	selected = i
	popup = ""
	moving = -1
	if sea.overview:
		zoom_to(game.positions[i])
		return
	var pt = sea.screen(game.positions[i])
	if pt.y < 150 or pt.y > inspector.top(self) - 57 or pt.x < 100 or pt.x > size.x - 100:
		sea.focus = game.positions[i] + Vector2(0, 35. / sea.factor)
		sea.change()


func close_panel():
	march_origin = -1
	war_prompt = -1
	inspector.reset()
	if popup == "diplomacy":
		diplomacy.reset()
	builder.picked = -1
	if popup != "":
		popup = ""
	else:
		selected = -1
		moving = -1



func tap(key, p):
	if hidden_hud and page == "":
		hidden_hud = false
		return
	if key == "block":
		return
	if key == "esc" and march.source >= 0:
		march.reset()
		clear_claim()
		pressed = false
		drag = false
		return
	soundscape.button(self, key)
	if key == "voice_setup" and not net.comms.marking:
		open_menu("settings")
		menu.preferences.open("pause", true)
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
	if running and (key.begins_with("relief") or key.begins_with("dispatch")):
		var site := int(key.trim_prefix("relief").trim_prefix("dispatch"))
		var order: PackedInt64Array = combat.held_support if pressed and pressed_id == key else combat.support_terms.get(key, PackedInt64Array())
		if not net.play(Game.RELIEF, site, 0, order):
			toast(L.t("battle.recheck"))
		else:
			if key.begins_with("relief"):
				combat.sent(self, key)
			play_fx("march")
		return
	if running and (key.begins_with("alert") or key.begins_with("rally") or key.begins_with("front_next")):
		var site := int(key.trim_prefix("front_next")) if key.begins_with("front_next") else int(key.substr(5))
		if site < 0 or site >= game.positions.size():
			return
		if key.begins_with("rally"):
			if issue(Game.MILITIA, site):
				combat.sent(self, key)
		else:
			if page != "":
				close_menu()
			clear_claim()
			builder.close()
			zoom_to(game.positions[site])
			look_at_site(site)
			combat.focus(self, site)
		return
	if page == "title" and key == "watch_map":
		demo.enter(self, p, true)
		return
	if page == "watch":
		demo.handle(self, key, p)
		return
	if page != "":
		if key != "":
			if page in ["profile", "result"] and menu.history.open:
				menu.history.handle(key, p)
				if page == "profile" and not menu.history.open:
					profile.field.visible = true
				return
			if page == "atlas":
				atlas.handle(key)
			else:
				menu.handle(key)
		return
	var s = game.s
	var player = s.f[me]
	# Choosing a view does not spend or abandon an outstanding order.
	if key == "layers" and popup in ["", "layers", "draft", "book", "plans"]:
		popup = "" if popup == "layers" else "layers"
		return
	if popup == "layers":
		if key == "weather":
			set_option("weather", not options.weather)
			return
		if key.begins_with("resource_"):
			layers.resource = clampi(int(key.trim_prefix("resource_")), 0, 3)
			layers.mode = layers.RESOURCES
			return
		if key.begins_with("layer_"):
			layers.mode = clampi(int(key.trim_prefix("layer_")), 0, layers.LABELS.size() - 1)
		popup = ""
		return
	if key.begins_with("declare_") and key.trim_prefix("declare_").is_valid_int():
		var other := int(key.trim_prefix("declare_"))
		var peer: int = partner if popup in ["diplomacy", "country"] else s.who[selected] if selected >= 0 else -1
		if peer != other or not game.can_declare(me, other):
			war_prompt = -1
			return
		if war_prompt != other:
			war_prompt = other
		else:
			war_prompt = -1
			if not net.play(Game.TREATY, other, game.treaties.WAR):
				toast(L.t("hud.order_no_longer_available"))
			else:
				play_fx("paper")
		return
	if war_prompt >= 0:
		war_prompt = -1
		if key in ["war_back", "esc"]:
			return
	if march.handle(self, key, p):
		return
	if inspector.handle(self, key):
		return
	if builder.handle(self, key, p):
		return
	if key.begins_with("army_plant_"):
		army.open(army.PRODUCTION)
		army.line = clampi(int(key.trim_prefix("army_plant_")), 0, 2)
		popup = "army"
		builder.close()
		selected = -1
		return
	if army.handle(self, key) or ledger.handle(self, key):
		return
	if popup == "book" and almanac.handle(key):
		return
	if key.begins_with("navy_"):
		issue(Game.NAVAL, int(key.trim_prefix("navy_")))
		return
	if key.begins_with("train_"):
		issue(Game.TRAIN, int(key.trim_prefix("train_")))
		return
	if key == "claim_city" and quote:
		var town: int = quote.town
		clear_claim()
		if town >= 0 and game.s.who[town] >= 0:
			look_at_site(town)
		return
	if key == "claim_ok" and quote:
		var terms: PackedInt64Array = _pressed_claim if pressed and pressed_id == "claim_ok" else game.frontier.terms(quote)
		refresh_claim()
		if not terms.is_empty() and terms == game.frontier.terms(quote) and net.play_claim(line_points, terms):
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
			if popup != "" or selected != -1 or moving != -1 or builder.picked >= 0:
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

				moving = -1
				popup = ""
			sea.reset_camera()
		"plus", "minus":
			sea.rescale(size * .5, sea.zoom * (1.34 if key == "plus" else .75))
		"stock", "progress":
			ledger.era_page = 0
			popup = "" if popup == key else key
			selected = -1
			moving = -1
		"cards":
			if not player.hand:
				almanac.begin(player)
			popup = (
				("" if popup == "draft" else "draft") if player.hand else ("" if popup == "book" else "book")
			)
			selected = -1
			moving = -1

		"book":
			almanac.begin(player)
			popup = "book"
		"news":
			popup = "" if popup == "news" else "news"
		"army":
			army.open()
			popup = "" if popup == "army" else "army"
			selected = -1

		"battle_report":
			army.open(army.HISTORY, last_battle)
			popup = "army"
			selected = -1
			notice = ""
		"guard":
			if not net.play(Game.GUARD, 0, int(not player.guard)):
				toast(L.t("hud.order_no_longer_available"))
		"relocate_home":
			builder.begin(self, Vector2.INF, game.capital(me))
		"bridgehead":
			inspector.approach(self)
		"march_siege":
			assault_extra = 0 if assault_extra == Game.SIEGE else Game.SIEGE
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
			var terms: PackedInt64Array = combat.pressed if pressed and pressed_id in ["confirm", ""] else combat.shown
			if terms.is_empty() or not net.play(Game.ATTACK, selected, assault_extra, terms):
				toast(L.t("battle.recheck"))
			else:
				play_fx("march")
				selected = -1
				moving = -1
		"move":
			builder.begin(self, Vector2.INF, selected)
		"defend":
			issue(8, selected)
		_:
			if diplomacy.handle(self, key):
				return
			if key.begins_with("talk"):
				partner = int(key.substr(4))
				popup = "diplomacy"
				selected = -1
				moving = -1

			elif key.begins_with("treaty"):
				var option = int(key.substr(6))
				if issue(Game.TREATY, partner, option):
					if option in [game.treaties.ACCEPT, game.treaties.DECLINE, game.treaties.DISSOLVE]:
						popup = ""
			elif key.begins_with("take"):
				if popup != "draft":
					return
				if not almanac.current(player):
					toast(L.t("deal.changed"))
				elif issue(Game.PICK, int(key.substr(4)), almanac.shown_draft):
					popup = ""
			elif key.begins_with("pin"):
				issue(Game.PIN, int(key.substr(3)))
			elif key == "":
				if popup != "":
					var direct: bool = popup in SIDE_PANELS and site_at(p) >= 0
					close_panel()
					if not direct:
						return
					builder.close()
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
				if orders.send(self, p):
					return
				var site = site_at(p)
				if sea.overview and site < 0:
					selected = -1
					zoom_to(sea.world(p))
				elif site >= 0 and site == selected and not sea.overview:
					if (pressed and site_at(down) == site and combat.pressed and game.can_march(me, site)
						and not game.job_at(site)):
						tap("confirm", p)
					else:
						selected = -1
				elif site >= 0:
					look_at_site(site, selected)
				elif selected >= 0:
					close_panel()
				else:
					selected = -1


# Right drag pans. A tap on neutral ground never opens the system menu.
func context_at(p: Vector2):
	if net.comms.marking:
		net.comms.handle(self, "chat_back")
		return
	if march.choosing:
		march.reset()
		return
	war_prompt = -1
	if page != "" or hidden_hud or spectating:
		return
	if builder.active or quote or (popup and popup not in SIDE_PANELS) or builder.picked >= 0:
		tap("esc", p)
		return
	if hit(p) != "":
		return
	var site: int = site_at(p)
	var cell: int = game.frontier.grid.index_of(sea.world(p))
	var owner: int = game.s.who[site] if site >= 0 else game.s.land[cell] - 1 if cell >= 0 else -1
	if owner < 0:
		var ship: Dictionary = builder.ship_at(self, p)
		owner = ship.get("f", -1)
	if owner >= 0 and owner != me and game.alive(owner):
		diplomacy.reset()
		partner = owner
		selected = -1
		popup = "country"
	elif selected != -1:
		close_panel()


func start_input(p, button = 0, outline := false):
	_placement_pointer = net.placement.active
	_outline_drag = outline
	orders.pressed = {}
	if not march.choosing:
		march.reset()
	if page == "profile" and profile.press(p, button):
		pan_button = button
		pressed = false
		return
	if page == "atlas" and atlas.press(p, button):
		pressed = false
		return
	pan_button = button
	pressed = true
	drag = false
	down = p
	pointer = p
	pressed_id = hit(p) if button == 0 else ""
	if not button and running and combat.repeated(self, p):
		pressed_id = "block"
	combat.held_support = combat.support_terms.get(pressed_id, PackedInt64Array())
	_pressed_hand = almanac.revision if pressed_id.begins_with("take") else -1
	_pressed_training = (
		net.training_terms(me, int(pressed_id.trim_prefix("train_")))
		if pressed_id.begins_with("train_") else PackedInt64Array()
	)
	_pressed_claim = game.frontier.terms(quote) if pressed_id == "claim_ok" else PackedInt64Array()
	if not button and not pressed_id and not outline:
		orders.begin(self, p)
	if pressed_id == "confirm" or (not pressed_id and selected >= 0):
		combat.pressed = combat.shown


func move_input(p):
	_placement_pointer = net.placement.active
	if page == "profile":
		profile.paint(p)
	if page == "atlas":
		atlas.move(p)
	if pressed and pressed_id == "" and page in ["", "watch"] and (popup == "" or popup in SIDE_PANELS):
		if not drag and down.distance_to(p) > 6:
			drag = true
			if (
				page == ""
				and not hidden_hud
				and pan_button == 0
				and _outline_drag
				and not net.comms.opened
				and not net.placement.active
				and not march.choosing
				and not builder.active
				and moving < 0
				and game.alive(me)
				and game.s.winner < 0
			):
				if popup:
					close_panel()
					builder.close()
				# Keep the full stroke even when it begins on a town. Only
				# a release over another settlement can order a march.
				march.begin(self, down)
				clear_claim()
				selected = -1
				war_prompt = -1
				sketching = true
				extend_claim(down)
		if drag:
			if sketching:
				if march.source >= 0:
					march.point_at(self, p)
				extend_claim(p)
			else:
				sea.focus -= (p - pointer) / sea.factor
				sea.change()
	pointer = p


func end_input(p):
	if net.placement.active:
		net.placement.release(self, p)
		return
	if page == "profile" and profile.painting:
		profile.paint(p)
		profile.release()
		pressed = false
		return
	if page == "settings" and pressed and pressed_id.begins_with("level_"):
		menu.preferences.set_level(pressed_id, p.x)
		pressed = false
		pan_button = 0
		return
	if page == "atlas" and atlas.painting:
		atlas.release(p)
		pressed = false
		return
	if march.source >= 0 and march.target >= 0 and pressed:
		clear_claim()
		march.release(self, p)
	elif sketching and pressed:
		march.reset()
		extend_claim(p, true)
		sketching = false
		refresh_claim()
	elif pressed and not drag and pan_button == MOUSE_BUTTON_RIGHT:
		context_at(p)
	elif pressed and not drag and not pan_button and p.distance_to(down) < 15:
		if _pressed_hand >= 0 and (_pressed_hand != almanac.revision or not almanac.current(game.s.f[me])):
			toast(L.t("deal.changed"))
		elif hit(p) == pressed_id:
			tap(pressed_id, p)
		elif pressed_id == "confirm" and selected >= 0 and combat.shown != combat.pressed:
			toast(L.t("battle.recheck"))
	orders.pressed = {}
	pressed = false
	drag = false
	pan_button = 0


func _input(e):
	if net == null or not net.comms:
		return
	if e is InputEventKey:
		if net.placement.active:
			net.placement.key_input(self, e)
			get_viewport().set_input_as_handled()
			return
		if hotkeys.input(self, e):
			get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseButton or e is InputEventScreenTouch or e is InputEventScreenDrag or (
		e is InputEventMouseMotion and (e.relative != Vector2.ZERO or e.position != pointer)
	):
		hotkeys.clear_focus()
	if mic.input(self, e):
		get_viewport().set_input_as_handled()
		return
	elif e is InputEventScreenTouch:
		last_touch = time
		if e.pressed:
			fingers[e.index] = e.position
			if fingers.size() == 1:
				start_input(e.position)
			else:
				pinch = true
				march.reset()
				profile.release()
				if page == "atlas" and atlas.painting:
					atlas.release(atlas.cursor)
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
		if pinch and (fingers.size() != 2 or page not in ["", "watch"]):
			return
		if pinch:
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
						start_input(e.position, button, e.shift_pressed)
					elif not e.pressed and pan_button == button:
						end_input(e.position)
				MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
					if e.pressed and not sketching and march.source < 0 and page in ["", "watch"] and hit(e.position) == "":
						sea.rescale(
							e.position,
							sea.zoom * (1.22 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1. / 1.22)
						)
	elif e is InputEventMagnifyGesture and page in ["", "watch"]:
		sea.rescale(e.position, sea.zoom * e.factor)
	elif e is InputEventPanGesture and page in ["", "watch"]:
		sea.focus += e.delta * 12. / sea.factor
		sea.change()
