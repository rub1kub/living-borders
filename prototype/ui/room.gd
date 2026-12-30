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
var beacon := false
var team_choice := 0
const MODES := ["teams.ffa", "teams.two", "teams.coop"]
var online := false
var bind_ip := "*"
var players := 2
var bots := 2
var solo_bots := 7
var rules_open := false
var draw_interval: int = Rules.DEFAULT_INTERVAL
var peace_until: int = Rules.DEFAULT_PEACE
var easy_online := false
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
	var classic := kind == "classic" and size_scale == 1
	deployment.setup(spots, capitals, size_scale, PackedByteArray() if classic else tiles)
	_failure = "" if capitals.size() == total() else "atlas.need_land"


func open(app, hosting: bool):
	online = hosting
	rules_open = false
	_starts()
	app.open_menu("network" if online else "setup")


func custom_rules() -> bool:
	return draw_interval != Rules.DEFAULT_INTERVAL or peace_until != Rules.DEFAULT_PEACE or (online and easy_online)


func _rule_action(key: String):
	if key.begins_with("match_draw_"):
		var interval := int(key.trim_prefix("match_draw_"))
		if interval in Rules.DRAW_INTERVALS:
			draw_interval = interval
	elif key.begins_with("match_peace_"):
		var duration := int(key.trim_prefix("match_peace_"))
		if duration in Rules.PEACE_TIMES:
			peace_until = duration
	elif online and key in ["match_easy", "match_normal"]:
		easy_online = key == "match_easy"
	elif key == "match_reset":
		draw_interval = Rules.DEFAULT_INTERVAL
		peace_until = Rules.DEFAULT_PEACE
		if online:
			easy_online = false


func handle(app, key: String):
	if key == "match_rules" or (rules_open and key == "esc"):
		rules_open = not rules_open
		return
	if key.begins_with("match_"):
		if rules_open:
			_rule_action(key)
		return
	var maximum := Rules.capacity(size_scale)
	if key in ["difficulty_easy", "difficulty_normal"]:
		if not online:
			app.set_option("gentle_bots", key == "difficulty_easy")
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
	world.capitals = capitals.duplicate()
	app.chosen_world = world
	_last_key = _draft_key
	_last_world = weakref(world)
	app.reset(ready_image)
	app.game.configure_match(draw_interval, peace_until, easy_online if online else app.options.gentle_bots)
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
		if app.net.placement.enabled():
			app.net.placement.begin(app)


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
	# The profile also draws a right-aligned caption up to 243 px wide.
	_ui.text_at(x, y + 54, L.t("deployment.new" if online else "room.solo"), 31, a.BONE, a.head, 0, 190)
	var tab := "match.main" if rules_open else "match.custom" if custom_rules() else "match.rules"
	_choice(a, Rect2(x + 200, y + 19, 138, 46), "match_rules", L.t(tab), rules_open or custom_rules())
	a.profile.draw(a, _ui.box(Rect2(end - 364, y + 19, 232, 46)), false, _ui.scale)
	_ui.btn(Rect2(end - 114, y + 19, 114, 46), "esc", L.t("menu.back"), false, 18)
	_ui.draw_line(Vector2(x, y + 84), Vector2(end, y + 84), a.LINE)
	var preview := Rect2(x, y + 171, 490, 280)
	_ui.text_at(x, y + 137, _ui.fit_name(map_title(), a.head, 25, 296), 25, a.BONE, a.head, 0, 296)
	_ui.btn(Rect2(x + 306, y + 105, 184, 46), "atlas", L.t("room.change_map"), false, 18)
	deployment.draw_map(_ui, preview, beacon)
	_ui.target(preview, "atlas")
	var selection := L.t("room.sites") % Rules.towns(size_scale)
	var helper := L.t("deployment.online_hint" if online else "room.size")
	_ui.text_at(x, y + 484, helper, 17, a.LOW if online else a.BONE, a.body if online else a.bold, 0, 310)
	_ui.text_at(x + 490, y + 484, selection, 17, a.LOW, a.body, 2, 172)
	for j in Rules.SCALES.size():
		var value = Rules.SCALES[j]
		var b := Rect2(x + j * 124, y + 497, 118, 44)
		_choice(a, b, "world_size_" + str(value), L.t(Rules.NAMES[value]), size_scale == value)

	if rules_open:
		_rules(a, rx, y)
	else:
		_roster(a, rx, y, end)
	_actions(a, x, rx, y, end)


func _difficulty(a, x: float, y: float):
	var easy: bool = easy_online if online else a.options.gentle_bots
	var prefix := "match_" if online else "difficulty_"
	var title := L.t("match.bots" if online else "difficulty.label")
	_ui.text_at(x, y + 30, title, 19, a.BONE, a.bold, 0, 137)
	_choice(a, Rect2(x + 144, y, 142, 43), prefix + "easy", L.t("difficulty.easy"), easy)
	_choice(a, Rect2(x + 294, y, 142, 43), prefix + "normal", L.t("difficulty.normal"), not easy)
	var detail := L.t("difficulty.normal_hint")
	if easy:
		detail = L.t("difficulty.easy_hint") % [
			a.fmt(a.game.planner.GENTLE_OPENING), a.fmt(a.game.planner.GENTLE_SIEGE)
		]
	_ui.text_at(x, y + 68, detail, 17, a.LOW, a.body, 0, 436)


func _timing(a, x: float, y: float, key: String, options: Array, selected: int, hint: String):
	_ui.text_at(x, y + 20, L.t("match." + key), 19, a.BONE, a.bold, 0, 436)
	var step := 444. / options.size()
	for i in options.size():
		var duration: int = options[i]
		_choice(a, Rect2(x + i * step, y + 35, step - 8, 47), "match_" + key + "_" + str(duration),
			L.t("match.seconds") % duration, selected == duration)
	_ui.text_at(x, y + 108, hint, 17, a.LOW, a.body, 0, 436)


func _rules(a, x: float, y: float):
	var first: int = a.game.FIRST
	_timing(a, x, y + (105 if online else 127), "draw", Rules.DRAW_INTERVALS, draw_interval,
		L.t("match.draw_hint") % [a.fmt(first), a.fmt(first + draw_interval)])
	_timing(a, x, y + (241 if online else 296), "peace", Rules.PEACE_TIMES, peace_until,
		L.t("match.peace_hint") % a.fmt(peace_until))
	if online:
		_difficulty(a, x, y + 381)
	_ui.btn(Rect2(x + 202, y + 494, 234, 47), "match_reset", L.t("match.reset"), false, 18, not custom_rules())


func _roster(a, rx: float, y: float, end: float):
	var limit := Rules.capacity(size_scale)
	if online:
		_stepper(a, rx, y + 105, "players", L.t("room.people"), players, 2, limit - bots)
		_stepper(a, rx, y + 165, "bots", L.t("room.bots"), bots, 0, limit - players)
	else:
		_stepper(a, rx, y + 105, "bots", L.t("room.opponents"), solo_bots, 1, limit - 1)
		_difficulty(a, rx, y + 161)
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


func _actions(a, x: float, rx: float, y: float, end: float):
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
		_ui.text_at(x, y + 602, L.t("deployment.online_hint"), 18, a.LOW, a.body, 0, 490)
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
