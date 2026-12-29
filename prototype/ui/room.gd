extends RefCounted
## A draft survives browsing the atlas and leaving an unstarted lobby.
## The live session is replaced only after a valid map is ready.
const Rules = preload("res://match_rules.gd")
const World = preload("res://maps/world.gd")
const Atlas = preload("res://ui/atlas.gd")
const Landscape = preload("res://maps/landscape.gd")
const L = preload("res://i18n/catalog.gd")

var size_scale := Rules.DEFAULT_SCALE
var kind := "random"
var label := ""
var seed_value := 12071
var density := 55
var tiles := PackedByteArray()
var spots := []
var capitals := []
var _preview: ImageTexture
var beacon := false
var team_choice := 0
const MODES := ["teams.ffa", "teams.two", "teams.coop"]
var online := false
var bind_ip := "*"
var players := 2
var bots := 2
var solo_bots := 7
var worker: Thread
var _cancelled := false
var _return_to := "title"
var _failure := ""
var _draft_key := []
var _last_key := []
var _last_world: WeakRef
var _layouts := {}
var plan
var _preferred_players := 2
var _preferred_bots := 2
var _preferred_solo := 7


func setup():
	select(kind, seed_value, density, "", World.make_tiles(kind, seed_value, density), size_scale)


func humans() -> int:
	return players if online else 1


func opponents() -> int:
	return bots if online else solo_bots


func total() -> int:
	return humans() + opponents()


func map_title() -> String:
	return label if not label.is_empty() else L.t("atlas.continents" if kind == "random" else "atlas." + kind)


func select(
	key: String,
	map_seed: int,
	amount: int,
	title: String,
	canvas: PackedByteArray,
	new_scale: int,
	places: Array = [],
	planned = null
):
	kind = key
	seed_value = map_seed
	density = amount
	label = title
	tiles = canvas.duplicate()
	_layouts.clear()
	_preview = ImageTexture.create_from_image(Atlas.terrain_image(tiles))
	_resize(new_scale, places, planned)


func _resize(new_scale: int, places: Array = [], planned = null):
	size_scale = new_scale
	var limit := Rules.capacity(size_scale)
	players = clampi(_preferred_players, 2, limit)
	bots = clampi(_preferred_bots, 0, limit - players)
	solo_bots = clampi(_preferred_solo, 1, limit - 1)
	if kind == "classic" and size_scale == 1:
		spots = World.Basin.SITES
	elif not places.is_empty():
		spots = places
	elif _layouts.has(size_scale):
		spots = _layouts[size_scale].sites
		planned = _layouts[size_scale].plan
	else:
		spots = World.Layout.arrange(tiles, seed_value, kind, size_scale)
	plan = planned if planned != null else World.Starts.new(spots, tiles, size_scale, kind)
	_layouts[size_scale] = {"sites": spots, "plan": plan}
	_starts()


func team_mode() -> int:
	if total() < 3 or (team_choice == 2 and (not online or bots == 0)):
		return 0
	return team_choice


func _starts():
	capitals = plan.pick(total())
	_failure = "" if capitals.size() == total() else "atlas.need_land"


func open(app, hosting: bool):
	online = hosting
	_starts()
	app.open_menu("network" if online else "setup")


func handle(app, key: String):
	var maximum := Rules.capacity(size_scale)
	if key.begins_with("world_size_"):
		var value := int(key.trim_prefix("world_size_"))
		if value in Rules.SCALES and value != size_scale:
			_resize(value)
		return
	match key:
		"team_0", "team_1", "team_2":
			var mode := int(key.right(1))
			if mode == 0 or (total() >= 3 and (mode == 1 or (online and bots > 0))):
				team_choice = mode
			return
		"goal_capitals", "goal_beacon":
			beacon = key == "goal_beacon"
			return
		"players_less", "players_more":
			players = clampi(players + (1 if key == "players_more" else -1), 2, maximum - bots)
			_preferred_players = players
		"bots_less", "bots_more":
			var delta := 1 if key == "bots_more" else -1
			if online:
				bots = clampi(bots + delta, 0, maximum - players)
				_preferred_bots = bots
			else:
				solo_bots = clampi(solo_bots + delta, 1, maximum - 1)
				_preferred_solo = solo_bots
		"host", "play_solo":
			launch(app, key == "host")
			return
		"public", "private", "direct":
			if online and (app.directory.configured or key == "direct"):
				app.directory.online = key != "direct"
				app.directory.public_room = key == "public"
			return
		"esc":
			if online:
				app.directory.open(app)
			else:
				app.open_menu("title")
			online = false
			_starts()
			return
	_starts()


func _key() -> Array:
	return [kind, seed_value, label, density, size_scale, total(), tiles]


func launch(app, hosting: bool):
	app.profile.commit(app)
	if worker != null and (not _cancelled or _draft_key != _key()):
		return
	online = hosting
	_starts()
	if not _failure.is_empty() or not Rules.valid(size_scale, humans(), opponents()):
		app.toast(L.t("atlas.need_land"))
		return
	app.net.leave()
	_return_to = app.page if app.page in ["title", "network", "setup"] else "title"
	_draft_key = _key()
	_cancelled = false
	app.open_menu("loading")
	if worker != null:
		return
	# Replays keep the current immutable terrain and regenerate just the match.
	if (
		_last_world != null
		and _last_world.get_ref() == app.chosen_world
		and _last_key == _draft_key
		and app.sea.map_data == app.chosen_world
	):
		_start(app, app.chosen_world, null)
		return
	worker = Thread.new()
	var task = _build.bind(kind, seed_value, label, tiles.duplicate(), spots.duplicate(), size_scale, total())
	if worker.start(task) != OK:
		worker = null
		_finish(app, task.call())


static func _build(
	key: String,
	value: int,
	title: String,
	canvas: PackedByteArray,
	positions: Array,
	world_scale: int,
	seats: int
) -> Dictionary:
	if key == "classic" and world_scale == 1:
		return {"world": World.new(seats), "image": null}
	var next := World.new()
	if not next.configure(key, value, title, canvas, positions, world_scale, seats):
		return {}
	return _terrain(next)


static func decode(payload: Dictionary) -> Dictionary:
	var next := World.new()
	if not next.load_wire(payload):
		return {}
	return _terrain(next)


static func _terrain(next) -> Dictionary:
	if next.classic:
		return {"world": next, "image": null}
	var image := Landscape.bake(next.tiles, next.sites, next.seed, next.scale, next.edges)
	if not image or image.is_empty():
		return {}
	return {"world": next, "image": image}


func poll(app):
	if worker != null and not worker.is_alive():
		var result = worker.wait_to_finish()
		worker = null
		if not _cancelled:
			_finish(app, result)


func cancel(app):
	_cancelled = true
	app.open_menu(_return_to)


func shutdown():
	if worker != null:
		worker.wait_to_finish()
		worker = null


func _finish(app, result):
	if not result or not result is Dictionary:
		_failure = "atlas.need_land"
		app.open_menu(_return_to)
		app.toast(L.t(_failure))
		return
	result.world.density = density
	_start(app, result.world, result.image)


func _start(app, world, ready_image):
	app.chosen_world = world
	_last_key = _draft_key
	_last_world = weakref(world)
	app.reset(ready_image)
	app.game.s.beacon = beacon
	app.game.set_teams(team_mode(), humans())
	if online:
		if app.directory.online and bind_ip == "*":
			app.directory.host(app)
		elif app.net.host(players, bots, bind_ip):
			app.open_menu("lobby")
		else:
			app.open_menu("network")
			app.toast(app.net.status)
	else:
		app.running = true
		app.close_menu()


func _stepper(a, x, y, key, title, count, minimum, maximum):
	a.text_at(x, y + 30, title, 19, a.BONE, a.bold, 0, 214)
	a.btn(Rect2(x + 222, y, 46, 46), key + "_less", "−", false, 23, count <= minimum)
	a.center(x + 299, y + 31, str(count), 23, a.BONE, a.bold)
	a.btn(Rect2(x + 329, y, 46, 46), key + "_more", "+", false, 22, count >= maximum)


func draw(a):
	var frame = Rect2(((a.size - Vector2(962, 706)) * .5).round(), Vector2(962, 706))
	var x = frame.position.x
	var y = frame.position.y
	a.draw_rect(Rect2(Vector2.ZERO, a.size), Color("06141c9c"))
	a.panel(frame, a.INK, a.LINE, 10)
	a.text_at(x + 34, y + 55, L.t("menu.multiplayer" if online else "room.solo"), 36, a.BONE, a.head, 0, 268)
	a.profile.draw(a, Rect2(x + 576, y + 20, 282, 44))
	a.btn(Rect2(x + 879, y + 20, 48, 44), "esc", "×", false, 25)
	a.draw_line(frame.position + Vector2(31, 82), frame.position + Vector2(930, 82), a.LINE)
	var preview = Rect2(x + 35, y + 111, 476, 272)
	var hover = a.target(preview, "atlas")
	a.panel(preview.grow(4), a.DARK, a.GOLD if hover else a.LINE, 4, false)
	if kind == "classic" and size_scale == 1:
		a.draw_texture_rect_region(preload("res://art/basin.png"), preview, Rect2(150, 150, 840, 480))
	else:
		a.draw_texture_rect(_preview, preview, false)
	Atlas.draw_starts(a, preview, spots, capitals, size_scale, 7)
	a.text_at(x + 34, y + 426, map_title(), 25, a.GOLD, a.head, 0, 314)
	a.btn(Rect2(x + 349, y + 397, 164, 46), "atlas", L.t("room.change_map"), false, 17)
	var rx = x + 551
	var limit := Rules.capacity(size_scale)
	a.text_at(rx, y + 127, L.t("room.size"), 21, a.BONE, a.bold)
	for j in Rules.SCALES.size():
		var value = Rules.SCALES[j]
		var b = Rect2(rx + (j % 2) * 192, y + 147 + (j / 2) * 58, 183, 50)
		a.btn(
			b,
			"world_size_" + str(value),
			L.t(Rules.NAMES[value]) + "  ·  " + str(Rules.towns(value)),
			size_scale == value,
			17
		)
	a.text_at(rx, y + 282, L.t("room.limit") % [Rules.towns(size_scale), limit], 16, a.LOW, a.body, 0, 377)
	if online:
		_stepper(a, rx, y + 313, "players", L.t("room.people"), players, 2, limit - bots)
		_stepper(a, rx, y + 385, "bots", L.t("room.bots"), bots, 0, limit - players)
	else:
		_stepper(a, rx, y + 321, "bots", L.t("room.opponents"), solo_bots, 1, limit - 1)
		a.wrap_text(rx, y + 403, L.t("atlas.legend" if beacon else "room.solo_detail"), 372, 17, a.LOW, 22)
	a.draw_line(frame.position + Vector2(31, 456), frame.position + Vector2(930, 456), a.LINE)
	a.text_at(x + 35, y + 499, L.t("room.goal"), 19, a.BONE, a.bold, 0, 116)
	a.btn(Rect2(x + 158, y + 469, 202, 45), "goal_capitals", L.t("room.capitals"), not beacon, 17)
	a.btn(Rect2(x + 371, y + 469, 143, 45), "goal_beacon", L.t("hud.beacon"), beacon, 17)
	var mode := team_mode()
	var goal := "room.beacon_hint" if beacon else "teams.capital_hint" if mode else "room.capital_hint"
	a.wrap_text(rx, y + 485, L.t(goal), 374, 16, a.LOW, 21)
	a.text_at(x + 35, y + 566, L.t("teams.format"), 19, a.BONE, a.bold, 0, 116)
	for n in (3 if online else 2):
		var slot := 171 if online else 201
		var disabled := n > 0 and (total() <= 2 or (n == 2 and bots == 0))
		a.btn(Rect2(x + 158 + n * slot, y + 536, slot - 9, 45),
			"team_" + str(n), L.t(MODES[n]), n == mode, 17, disabled)
	var note := L.t("teams.desc2" if mode == 2 else "teams.desc0")
	if total() == 2:
		note = L.t("teams.duel")
	elif mode == 1:
		note = L.t("teams.split") % [ceili(total() * .5), floori(total() * .5)]
	var info_x: float = x + 680 if online else x + 585
	a.wrap_text(info_x, y + 550, note, x + 926 - info_x, 16, a.LOW, 21)
	a.draw_line(frame.position + Vector2(31, 596), frame.position + Vector2(930, 596), a.LINE)
	a.draw_line(frame.position + Vector2(31, 528), frame.position + Vector2(930, 528), a.LINE)
	if _failure:
		a.wrap_text(x + 35, y + 638, L.t(_failure), 498, 17, a.RED, 21)
	elif online:
		var d = a.directory
		if d.configured:
			a.btn(Rect2(x + 34, y + 621, 153, 55), "public", L.t("directory.share"), d.online and d.public_room, 17)
			a.btn(Rect2(x + 197, y + 621, 162, 55), "private", L.t("directory.secret"), d.online and not d.public_room, 17)
			a.btn(Rect2(x + 369, y + 621, 144, 55), "direct", L.t("directory.direct"), not d.online, 17)
		else:
			a.btn(Rect2(x + 34, y + 621, 164, 55), "esc", L.t("menu.back"), false, 17)
			a.center(x + 363, y + 654, L.t("directory.direct"), 17, a.LOW, a.body, 293)
	else:
		a.btn(Rect2(x + 33, y + 621, 164, 55), "esc", L.t("menu.back"), false, 18)
	var finishing := worker != null and (not _cancelled or _draft_key != _key())
	var caption := (
		L.t("room.cancelling") if finishing else L.t("menu.host_a_lobby" if online else "menu.start_match")
	)
	a.btn(
		Rect2(rx, y + 621, 375, 55),
		"host" if online else "play_solo",
		caption,
		true,
		21,
		not _failure.is_empty() or finishing
	)


func loading(a):
	var p = a.size * .5
	a.draw_rect(Rect2(Vector2.ZERO, a.size), Color("03151acd"))
	a.panel(Rect2(p - Vector2(260, 113), Vector2(520, 226)), a.INK, a.LINE, 8)
	a.center(p.x, p.y - 55, L.t("room.loading"), 30, a.BONE, a.head, 460)
	a.center(
		p.x,
		p.y - 9,
		map_title() + "   ·   " + L.t("room.sites") % Rules.towns(size_scale),
		19,
		a.GOLD,
		a.body,
		466
	)
	for j in 5:
		a.diamond(p + Vector2((j - 2) * 18, 21), 4, a.GOLD if j == int(a.time * 4) % 5 else a.LINE)
	a.btn(Rect2(p.x - 75, p.y + 48, 150, 44), "esc", L.t("menu.back"), false, 17)
