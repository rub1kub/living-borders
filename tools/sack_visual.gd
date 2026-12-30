extends SceneTree
## Run with --headless for logic checks. With a renderer and a SACK_PREVIEW
## directory, also save day, night, street and wider shots of the real map.

const Game = preload("res://game.gd")
const Sea = preload("res://sea.gd")
var game
var sea = Sea.new()
var view = sea.siege_scene
var layers = preload("res://ui/layers.gd").new()
var moving = -1
var me = 0
var selected = -1
var claim_preview = PackedInt32Array()
var page = "watch"
var running = true
var hidden_hud = true
var icons = {"guard": preload("res://art/icons/guard.png")}
var options = {"soft": 65, "life": true, "day": true, "weather": false}
var vp := SubViewport.new()
var size := Vector2(1200, 736)
var tick := 0.
var failed := 0
var checks := 0
var folder := OS.get_environment("SACK_PREVIEW")
var focus_site := 0


func now() -> float:
	return tick


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)


func _run() -> void:
	vp.size = Vector2i(size)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	game = Game.new(51)
	vp.add_child(sea)
	sea.setup(self)
	sea.model = game
	sea.sync_identity(game)
	vp.add_child(preload("res://soft_light.gd").new())
	if DisplayServer.get_name() == "headless":
		folder = ""
	elif not folder.is_empty():
		_check(DirAccess.make_dir_recursive_absolute(folder) == OK, "cannot create frame directory")
	await _defence()
	await _capture()
	print("sack_visual checks=", checks, " failed=", failed)
	quit(1 if failed else 0)


func _raid(target: int, start: int, power: int) -> Dictionary:
	var f := 1 if target == 0 else 0
	var a := 3 if target == 0 else 0
	var state: Dictionary = game.s
	state.t = start
	state.jobs.clear()
	state.aftermath.clear()
	state.who[8] = 1
	state.who[a] = f
	state.who[target] = 1 - f
	for town in [3, 8]:
		for cell in game.frontier.grid.disc(game.positions[town], 49.):
			game.frontier.place(state, cell, state.who[town])
	state.land_rev += 1
	if not game.at_war(f, state.who[target]):
		_check(game.act(f, Game.TREATY, state.who[target], game.treaties.WAR), "declare before raid")
	var village: Dictionary = state.villages[target]
	village.n = 18
	village.saved = 20
	village.alert = start
	village.paused = 11
	game.start_job(f, Game.ATTACK, target, 0, {"a": a, "time": 17, "u": 12, "power": power})
	focus_site = target
	sea.focus = sea.sites[target]
	sea.zoom = 4.75
	sea.change()
	sea.parish.begin(sea)
	if sea.parish.spots[target] == null:
		sea.parish._place(sea, target)
	return state.jobs.back()


func _finish(job: Dictionary, won: bool) -> Dictionary:
	game.s.t = job.end
	game.finish(job)
	var village: Dictionary = game.s.villages[job.b]
	village.alert = -1
	village.safe = game.s.t
	_check(game.s.aftermath.size() == 1, "city battle should give one public report")
	var result: Dictionary = game.s.aftermath.back()
	_check(result.won == won, "unexpected outcome")
	return result


func _events(at: float) -> Dictionary:
	return view._events(sea, at, game.s.aftermath)


func _defence() -> void:
	var job := _raid(0, 300, 1)
	var at: float = job.clash
	_check(_events(at - .001).is_empty(), "no pre-arrival fire")
	_check(_events(at).has(0), "arrival starts a clash")
	_check(_events(job.end).is_empty(), "end is exclusive")
	_check(not view._city(sea, Game.BEACON, 0), "beacon")
	_check(not view._city(sea, 2, 0), "empty site")
	var sites: Array = sea.sites
	sea.sites = sea.sites.duplicate()
	sea.sites[0] = Vector2.ZERO
	_check(_events(at).is_empty(), "water")
	sea.sites = sites
	game.s.who[job.a] = -1
	_check(_events(at).is_empty(), "lost source")
	game.s.who[job.a] = job.f
	var previous := {
		"time": at - 2.,
		"source": 1,
		"target": 0,
		"defender": 0,
		"won": false,
		"loot": 2,
		"attacker": 1
	}
	_check(view._events(sea, at, [previous])[0].has("duration"), "current clash over repairs")
	_check(not view._events(sea, at - 1., [previous])[0].load, "loss cannot generate loot")
	sea.moving[0] = true
	_check(_events(at).is_empty(), "moving city")
	sea.moving.clear()
	sea.focus = sea.sites[5]
	sea.change()
	_check(_events(at).is_empty(), "offscreen town")
	sea.focus = sea.sites[0]
	sea.change()
	var yard: Dictionary = view._layout(sea, job.b, job.a)
	_check(yard.people and yard.roofs.size() == 2, "two real wings and a rescue route")
	for roof in yard.roofs:
		_check(sea.parish._dry(sea, roof - Vector2(0, 5), Vector2i(5, 6)), "flame over water")
	for lane in [yard.lane, yard.away, yard.shelter, yard.repair]:
		_check(lane.size() == 3, "a complete dry lane")
		var dry := true
		for n in 50:
			var point: Vector2 = view._walk(lane, n / 49.)
			dry = dry and sea.parish.solid(sea, 0, point.round())
		_check(dry, "wet street")
	options.life = false
	_check(not view._layout(sea, 0, 1).people, "life toggle")
	options.life = true
	await _shot("approach", 4.75, at - .2)
	await _shot("day", 4.75, at + 1.17)
	await _shot("bucket", 4.75, at + 1.84)
	await _shot("midday", 2.15, at + 3.95)
	await _shot("embers", 4.75, at + 5.62)
	var report := _finish(job, false)
	_check(not _events(report.time + 1.)[0].load, "defender keeps the stores")
	_check(_events(report.time + 10.).is_empty(), "no stale repairs")
	await _shot("repelled", 4.75, report.time + 3.8)
	await _shot("restored", 4.75, report.time + 10.1)


func _capture() -> void:
	running = false
	page = "title"
	var job := _raid(3, 360, 99)
	game.s.f[1].gold = Game.START_GOLD + 4
	var at: float = job.clash
	await _shot("demo", 4.75, at + 1.13)
	page = "watch"
	await _shot("night", 4.75, at + 1.35)
	await _shot("night_mid", 2.15, at + 2.42)
	await _shot("night_far", 1., at + 3.88)
	await _shot("night_bucket", 4.75, at + 4.86)
	var report := _finish(job, true)
	sea.parish._place(sea, 3)
	var result: Dictionary = _events(report.time + 2.)[3]
	_check(result.load and not result.has("duration"), "capture yields only cargo and repairs")
	_check(not view._layout(sea, 3, 0).away.is_empty(), "cargo route")
	var none := report.duplicate()
	none.loot = 0
	_check(not view._events(sea, report.time + 2., [none])[3].load, "no invented treasure")
	_check(view._events(sea, report.time - .05, [report]).is_empty(), "future report")
	await _shot("capture", 4.75, report.time + 2.15)
	await _shot("repair", 4.75, report.time + 5.24)
	var end: int = report.time + Game.HOLD_GROUND
	_check(game.occupation(3, end - 1) == 2 and not game.occupation(3, end), "two guards until expiry")
	await _shot("garrison", 3.25, report.time + 10.5)
	await _shot("garrison_far", 1., report.time + 10.5)
	await _shot("garrison_exit", 3.25, end - .7)
	await _shot("garrison_gone", 3.25, end)
	game.s.who[3] = 1
	_check(_events(report.time + 6.).is_empty(), "outdated owner")


func _shot(label: String, zoom: float, at: float) -> void:
	if folder.is_empty():
		return
	game.s.t = floori(at)
	tick = at
	sea.clock = at
	sea.focus = sea.sites[focus_site]
	sea.zoom = zoom
	sea.change()
	sea.queue_redraw()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	_check(view._yards.has(focus_site) == _events(at).has(focus_site), "draw timing " + label)
	var img := vp.get_texture().get_image()
	_check(img.save_png(folder.path_join(label + ".png")) == OK, "save " + label)
