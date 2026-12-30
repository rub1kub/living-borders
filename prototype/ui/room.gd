extends RefCounted
## A draft survives browsing the atlas and leaving an unstarted lobby.
## The live session is replaced only after a valid map is ready.
const Rules = preload("res://match_rules.gd")
const World = preload("res://maps/world.gd")
const Deployment = preload("res://deployment.gd")
const Landscape = preload("res://maps/landscape.gd")
const L = preload("res://i18n/catalog.gd")
var _ui = preload("res://ui/dialog_layout.gd").new()

var size_scale := Rules.DEFAULT_SCALE
var kind := "random"
var label := ""
var seed_value := 12071
var density := 55
var tiles := PackedByteArray()
var spots := []
var capitals := []
var deployment = Deployment.new()
var solo_site := -1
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
	if kind != key or seed_value != map_seed or tiles != canvas:
		solo_site = -1
	kind = key
	seed_value = map_seed
	density = amount
	label = title
	tiles = canvas.duplicate()
	_layouts.clear()
	_resize(new_scale, places, planned)


func _resize(new_scale: int, places: Array = [], planned = null):
	if size_scale != new_scale:
		solo_site = -1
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
	if not online and solo_site not in capitals:
		solo_site = -1
	var classic := kind == "classic" and size_scale == 1
	deployment.setup(spots, capitals, size_scale, PackedByteArray() if classic else tiles)
	_failure = "" if capitals.size() == total() else "atlas.need_land"


func open(app, hosting: bool):
	online = hosting
	_starts()
	app.open_menu("network" if online else "setup")


func handle(app, key: String):
	var maximum := Rules.capacity(size_scale)
	if key in ["difficulty_easy", "difficulty_normal"]:
		if not online:
			app.set_option("gentle_bots", key == "difficulty_easy")
		return
	if not online and key.begins_with("deploy_"):
		if key == "deploy_auto":
			solo_site = -1
		elif key.substr(7).is_valid_int():
			var slot := int(key.substr(7))
			if slot >= 0 and slot < capitals.size():
				solo_site = capitals[slot]
		return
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
	# A cached world may have been deployed differently in its last match.
	# Restore the balanced order before another host exports it.
	var slot := capitals.find(solo_site)
	world.capitals = capitals.duplicate() if online or slot < 0 else Deployment.arranged(capitals, PackedInt32Array([slot]))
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
		# A fresh planner belongs to this match. Never change the demo or
		# put a private solo preference into a shared world or lobby.
		app.game.planner.gentle = app.options.gentle_bots
		app.running = true
		app.close_menu()


func _stepper(a, x, y, key, title, count, minimum, maximum):
	_ui.text_at(x, y + 31, title, 19, a.BONE, a.bold, 0, 260)
	_ui.btn(Rect2(x + 272, y, 49, 47), key + "_less", "−", false, 24, count <= minimum)
	_ui.center(x + 354, y + 32, str(count), 23, a.BONE, a.bold)
	_ui.btn(Rect2(x + 387, y, 49, 47), key + "_more", "+", false, 24, count >= maximum)


# One bright primary action. Selected rules use a quieter, inset tint so that
# players can see both the current setup and the next step at a glance.
func _choice(a, rect: Rect2, key: String, title: String, selected: bool, disabled := false):
	var hover: bool = _ui.target(rect, "block" if disabled else key) and not disabled
	var fill := Color("253d41") if hover else Color("13282f")
	var tone: Color = a.DIM if disabled else a.BONE if hover else a.LOW
	if selected:
		fill = Color("384239") if not hover else Color("4c513c")
		tone = a.GOLD
	_ui.panel(rect, fill, a.GOLD if selected or hover else a.LINE, 4, false)
	_ui.center(rect.get_center().x, rect.get_center().y + 6, title, 18, tone, a.bold, rect.size.x - 12)


func draw(a):
	var frame: Rect2 = _ui.fit(a, Vector2(1036, 636))
	var x := frame.position.x + 34
	var y := frame.position.y
	var rx := frame.end.x - 470
	var end := frame.end.x - 34
	a.draw_rect(Rect2(Vector2.ZERO, a.size), Color("06141c9c"))
	_ui.panel(frame, a.INK, a.LINE, 10)
	_ui.text_at(x, y + 56, L.t("deployment.new" if online else "room.solo"), 35, a.BONE, a.head, 0, 322)
	a.profile.draw(a, _ui.box(Rect2(end - 364, y + 19, 232, 46)), false, _ui.scale)
	_ui.btn(Rect2(end - 114, y + 19, 114, 46), "esc", L.t("menu.back"), false, 18)
	_ui.draw_line(Vector2(x, y + 84), Vector2(end, y + 84), a.LINE)
	# Map and size stay together. A solo click moves your actual starting
	# capital. Online players pick their own homeland in the shared lobby.
	var preview := Rect2(x, y + 171, 490, 280)
	_ui.text_at(x, y + 137, _ui.fit_name(map_title(), a.head, 25, 296), 25, a.BONE, a.head, 0, 296)
	_ui.btn(Rect2(x + 306, y + 105, 184, 46), "atlas", L.t("room.change_map"), false, 18)
	var picks := PackedInt32Array([capitals.find(solo_site)])
	var color = a.options.get("color", -1)
	var index: int = color if color is int and color >= 0 and color < Deployment.Heraldry.COUNT else 0
	deployment.draw_map(_ui, preview, beacon, picks, -1 if online else 0, not online, PackedInt32Array([index]))
	if online:
		_ui.target(preview, "atlas")
	var selection := L.t("room.sites") % Rules.towns(size_scale)
	var helper := L.t("deployment.online_hint" if online else "room.size")
	_ui.text_at(x, y + 484, helper, 17, a.LOW if online else a.BONE, a.body if online else a.bold, 0, 310)
	_ui.text_at(x + 490, y + 484, selection, 17, a.LOW, a.body, 2, 172)
	for j in Rules.SCALES.size():
		var value = Rules.SCALES[j]
		var b := Rect2(x + j * 124, y + 497, 118, 44)
		_choice(a, b, "world_size_" + str(value), L.t(Rules.NAMES[value]), size_scale == value)

	var limit := Rules.capacity(size_scale)
	if online:
		_stepper(a, rx, y + 105, "players", L.t("room.people"), players, 2, limit - bots)
		_stepper(a, rx, y + 165, "bots", L.t("room.bots"), bots, 0, limit - players)
	else:
		_stepper(a, rx, y + 105, "bots", L.t("room.opponents"), solo_bots, 1, limit - 1)
		var easy: bool = a.options.gentle_bots
		_ui.text_at(rx, y + 191, L.t("difficulty.label"), 19, a.BONE, a.bold, 0, 137)
		_choice(a, Rect2(rx + 144, y + 161, 142, 43), "difficulty_easy", L.t("difficulty.easy"), easy)
		_choice(a, Rect2(rx + 294, y + 161, 142, 43), "difficulty_normal", L.t("difficulty.normal"), not easy)
		var detail := L.t("difficulty.normal_hint")
		if easy:
			detail = L.t("difficulty.easy_hint") % [
				a.fmt(a.game.planner.GENTLE_OPENING), a.fmt(a.game.planner.GENTLE_SIEGE)
			]
		_ui.text_at(rx, y + 229, detail, 17, a.LOW, a.body, 0, 436)
	var mode := team_mode()
	var divider := y + (237 if online else 243)
	_ui.draw_line(Vector2(rx, divider), Vector2(end, divider), a.LINE)
	_ui.text_at(rx, y + 274, L.t("teams.format"), 19, a.BONE, a.bold)
	var summary := L.t("deployment.total") % [total(), limit]
	if mode == 1:
		summary = L.t("deployment.split") % [ceili(total() * .5), floori(total() * .5)]
	elif mode == 2:
		summary = L.t("deployment.split") % [players, bots]
	_ui.text_at(end, y + 274, summary, 17, a.LOW, a.body, 2, 230)
	var steps := [0, 164, 304, 444] if online else [0, 222, 444]
	for n in steps.size() - 1:
		var disabled := n > 0 and (total() <= 2 or (n == 2 and bots == 0))
		_choice(a, Rect2(rx + steps[n], y + 290, steps[n + 1] - steps[n] - 8, 47),
			"team_" + str(n), L.t(MODES[n]), n == mode, disabled)
	_ui.text_at(rx, y + 389, L.t("room.goal"), 19, a.BONE, a.bold)
	_choice(a, Rect2(rx, y + 405, 256, 47), "goal_capitals", L.t("room.capitals"), not beacon)
	_choice(a, Rect2(rx + 264, y + 405, 172, 47), "goal_beacon", L.t("hud.beacon"), beacon)
	var goal := "room.beacon_hint" if beacon else "teams.capital_hint" if mode else "room.capital_hint"
	_ui.wrap_text(rx, y + 490, L.t(goal), 432, 18, a.LOW, 23)

	_ui.draw_line(Vector2(x, y + 557), Vector2(end, y + 557), a.LINE)
	if _failure:
		_ui.wrap_text(x, y + 594, L.t(_failure), 490, 17, a.RED, 21)
	elif online:
		var d = a.directory
		if d.configured:
			_choice(a, Rect2(x, y + 572, 154, 47), "public", L.t("directory.share"), d.online and d.public_room)
			_choice(a, Rect2(x + 162, y + 572, 182, 47), "private", L.t("directory.secret"), d.online and not d.public_room)
			_choice(a, Rect2(x + 352, y + 572, 138, 47), "direct", L.t("directory.direct"), not d.online)
		else:
			_ui.text_at(x, y + 601, L.t("deployment.lan"), 18, a.LOW, a.body, 0, 490)
	else:
		var slot := picks[0]
		var label_y := y + (586 if slot < 0 else 601)
		_ui.text_at(x, label_y, L.t("deployment.yours") % (maxi(0, slot) + 1), 19, a.GOLD, a.bold, 0, 317)
		if slot < 0:
			_ui.text_at(x, y + 612, L.t("deployment.solo_hint"), 17, a.LOW, a.body, 0, 490)
		else:
			_ui.btn(Rect2(x + 331, y + 572, 159, 47), "deploy_auto", L.t("deployment.auto"), false, 17)
	var finishing := worker != null and (not _cancelled or _draft_key != _key())
	var caption := L.t("room.cancelling" if finishing else "menu.host_a_lobby" if online else "menu.start_match")
	_ui.btn(Rect2(rx, y + 570, 436, 51), "host" if online else "play_solo", caption,
		true, 21, not _failure.is_empty() or finishing)


func loading(a):
	_ui.fit(a, Vector2(520, 196))
	var p = a.size * .5
	a.draw_rect(Rect2(Vector2.ZERO, a.size), Color("03151acd"))
	_ui.panel(Rect2(p - Vector2(260, 98), Vector2(520, 196)), a.INK, a.LINE, 8)
	_ui.center(p.x, p.y - 43, L.t("room.loading"), 30, a.BONE, a.head, 460)
	_ui.center(
		p.x,
		p.y - 1,
		_ui.fit_name(map_title(), a.body, 19, 238) + "   ·   " + L.t("room.sites") % Rules.towns(size_scale),
		19,
		a.GOLD,
		a.body,
		466
	)
	_ui.btn(Rect2(p.x - 75, p.y + 30, 150, 44), "esc", L.t("menu.back"), false, 17)
