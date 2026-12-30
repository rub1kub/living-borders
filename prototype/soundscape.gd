extends RefCounted
## The mix follows the local camera, never the simulation's random stream.
## Play through each phrase, leave quiet intervals and keep orders audible.
const DAY := preload("res://day.gd")
const Battle = preload("res://battle_view.gd")
const SONGS := {
	"coast": preload("res://audio/tide.ogg"),
	"night": preload("res://audio/tide_night.ogg"),
	"march": preload("res://audio/tide_march.ogg")
}
# Measured source levels are -32.1, -21.2 and -33.3 LUFS respectively.
const TRIM := {"coast": 5., "night": -6., "march": 5.7}
const REST := 480.
const SHORT_REST := 180.
const CUES := {
	"tap": -7., "back": -3., "coin": -6., "deal": -1.,
	"wood": -11., "bell": -4., "signal": -1., "paper": -10.,
	"ice": -11., "shore": 2., "grove": -2.,
	"march": -4., "volley": -2., "volley_far": -1.
}
var music: AudioStreamPlayer
var sounds := {}
var clocks := {}
var _battle_game := -1
var _battle_at := -1.
var _town_tick := -1
var _town_game := -1
var _heard_goods := 0.
var last_track := ""
var _last_end := {}
var _rest_started := -INF
var _break := 0.
var _active := false
var _score_rng := RandomNumberGenerator.new()
var next_place := 0.
var duck_to := 0.
var ambience: AudioStreamPlayer


func setup(app):
	music = AudioStreamPlayer.new()
	app.add_child(music)
	music.volume_db = -70.
	for key in CUES:
		if key == "signal":
			continue
		var ext := ".ogg" if key in ["shore", "grove"] else ".wav"
		sounds[key] = load("res://audio/" + key + ext)
	sounds.signal = sounds.bell


func _listen(app, channel: String) -> bool:
	return not app.muted and app.audible and app.options.volume > 0 and app.options[channel] > 0


func apply_levels(app):
	if not is_instance_valid(music):
		return
	if music.playing and not _listen(app, "music"):
		music.stream_paused = true
	for player in app.get_children():
		if not player is AudioStreamPlayer or not player.has_meta("channel") or player.is_queued_for_deletion():
			continue
		var channel: String = player.get_meta("channel")
		if not _listen(app, channel):
			# stop() does not emit finished, so release interrupted cues here.
			player.stop()
			player.queue_free()
			if player == ambience:
				ambience = null
		elif channel != "ambience":
			# _place owns the camera attenuation and fade of an active scene.
			player.volume_db = player.get_meta("base_db") + app.gain(channel)


func _proximity(app) -> float:
	if not app.running or app.paused or app.page:
		return 0.
	return smoothstep(.55, 1.50, app.sea.detail)


func cue(app, key: String, moving := false, channel := "effects", trim := 0.):
	if not _listen(app, channel) or not sounds.has(key):
		return
	var near := _proximity(app) if channel == "ambience" else 1.
	if near <= 0.:
		return
	# Button clicks, card deals, warnings and local scenery have independent
	# cooldowns, so a mouse event never masks a change of Beacon control.
	var group := "order"
	var delay := .4 if moving else .18
	match key:
		"tap", "back":
			group = "ui"
			delay = .045
		"signal", "bell", "deal":
			group = key
			delay = 1.1
		"volley", "volley_far":
			group = "volley"
			delay = .23
		"march", "coin":
			group = key
			delay = .3
	if channel == "ambience":
		group = channel
	if app.time < clocks.get(group, -1.):
		return
	clocks[group] = app.time + delay
	if key in ["signal", "bell", "deal"]:
		duck_to = maxf(duck_to, app.time + (2.8 if key != "deal" else 1.4))
	var sound := AudioStreamPlayer.new()
	app.add_child(sound)
	sound.stream = sounds[key]
	var db: float = CUES[key] + trim - (6. if moving else 0.)
	sound.set_meta("channel", channel)
	sound.set_meta("base_db", db)
	sound.volume_db = db + app.gain(channel) + linear_to_db(near)
	sound.pitch_scale = 1. if key in ["signal", "deal", "coin", "bell"] else randf_range(.965, 1.025)
	if key == "signal":
		sound.pitch_scale = 1.17
	if channel == "ambience":
		ambience = sound
	sound.finished.connect(sound.queue_free)
	sound.play()


func button(app, key: String):
	if key == "" or key in ["block", "watch_map"] or key.begins_with("level_"):
		return
	cue(app, "back" if key in ["close", "esc", "plan_cancel", "claim_cancel"] else "tap")


# The menu, solos and network games share a listening history. Changing
# screens or speeding up the simulation must never advance the soundtrack.
func _piece(app) -> String:
	if not app.running:
		if last_track or app.page != "title":
			return ""
		return "coast" if _score_rng.randf() < .5 else "night"
	if app.paused or app.page:
		return ""
	var sparse: bool = app.options.spaced_music
	var wait := _break if sparse else _break * .33
	if app.time - _rest_started < wait:
		return ""
	var rest := REST if sparse else SHORT_REST
	var alarm: bool = app.last_attack >= 0 or (app.battle_until > 0. and app.time < app.battle_until + 16.)
	if alarm and app.time - _last_end.get("march", -INF) >= rest:
		return "march"
	var hour := fposmod(app.now(), DAY.CYCLE)
	var theme := "night" if hour >= 70. and hour < 125. else "coast"
	if app.time - _last_end.get(theme, -INF) < rest:
		return ""
	return theme


func _song(app, dt: float):
	var hear: bool = _listen(app, "music") and app.page != "watch"
	if music.playing or music.stream_paused:
		music.stream_paused = not hear
		if not hear:
			return
		var near: float = smoothstep(.50, 2.1, app.sea.detail) if app.running else 0.
		var target: float = app.gain("music") + TRIM[last_track] - 3. * near
		if app.time < duck_to:
			target -= 7.
		elif app.page and app.running:
			target -= 3.
		music.volume_db = move_toward(music.volume_db, target, dt * 29.)
		return
	# Count from actual playback end. A mute or a visit to the spectator
	# screen can pause a piece for much longer than its nominal duration.
	if _active:
		_active = false
		_last_end[last_track] = app.time
		_rest_started = app.time
		_break = _score_rng.randf_range(75., 115.)
	if not hear:
		return
	var track := _piece(app)
	if not track:
		return
	last_track = track
	music.stream = SONGS[track]
	music.volume_db = app.gain("music") + TRIM[track] - 8.
	music.play()
	_active = true


func _place(app, dt: float):
	var sea = app.sea
	var near := _proximity(app)
	var active := near > 0. and _listen(app, "ambience")
	if is_instance_valid(ambience):
		var target := -80.
		if active:
			target = ambience.get_meta("base_db") + app.gain("ambience") + linear_to_db(near)
		ambience.volume_db = move_toward(ambience.volume_db, target, dt * 44.)
		if not active and ambience.volume_db <= -70.:
			ambience.queue_free()
		return
	if not active or app.time < next_place or app.time < duck_to:
		return
	next_place = app.time + 5.
	for i in sea.visible_sites:
		if app.game.s.who[i] < 0 or i == app.game.BEACON:
			continue
		var v: Dictionary = app.game.s.villages[i]
		if v.alert < 0 and (app.game.s.t - v.last < 3 or app.game.job_at(i).get("kind", -1) == app.game.BUILD):
			cue(app, "wood", true, "ambience")
			next_place = app.time + 17.
			return
	var site: int = sea.region_at(sea.focus)
	if site < 0:
		cue(app, "shore", false, "ambience")
	elif app.game.biome(site) == 1 and fposmod(app.now(), DAY.CYCLE) < 75.:
		cue(app, "grove", false, "ambience")
	else:
		return
	next_place = app.time + 24.


# Use the exact pose clock of battle_view. A delayed snapshot, a resume
# and the first frame of a match only establish a new baseline.
func _battle(app):
	var g = app.game
	var t: float = app.now()
	var match_id: int = g.get_instance_id()
	var previous := _battle_at
	_battle_at = t
	if _battle_game != match_id or not app.running or app.page or app.paused or not _listen(app, "effects"):
		_battle_game = match_id
		return
	if t <= previous or t - previous > 1.05 or g.s.winner >= 0:
		return
	var volume := -100.
	var take := ""
	var center: Vector2 = app.size * .5
	# Several simultaneous flashes share the loudest cue, never a pile of samples.
	for j in g.s.jobs:
		if j.kind != g.ATTACK or j.get("guns", 0) <= 0 or j.get("siege", 0) <= 0:
			continue
		var clash: float = j.get("clash", j.end - 6)
		if t < clash or t >= j.end:
			continue
		var duration := maxf(.001, j.end - clash)
		for n in Battle.VOLLEY_TIMES.size():
			var at: float = clash + Battle.VOLLEY_TIMES[n] * duration / 6.
			if previous >= at or t < at or t - at > .45:
				continue
			var delta: Vector2 = (app.sea.screen(g.positions[j.b]) - center) / center
			var edge := maxf(absf(delta.x), absf(delta.y))
			if edge > 1.10:
				continue
			var zoom := smoothstep(.18, 1.45, app.sea.detail)
			if zoom < .10 and app.me != j.f and app.me != g.s.who[j.b]:
				continue
			var db := -14. * (1. - zoom) - 10. * smoothstep(.45, 1.1, edge)
			if db > volume:
				volume = db
				take = "volley" if (j.b + j.start + n) % 2 == 0 else "volley_far"
	if take:
		cue(app, take, false, "effects", volume)


# A real payment or finished building gets one quiet sound when the player
# is looking at it. Do not make the map noisy as the number of towns grows.
func _town(app):
	var g = app.game
	var t: int = g.s.t
	var id: int = g.get_instance_id()
	if _town_tick == t and _town_game == id:
		return
	var next: bool = _town_game == id and _town_tick + 1 == t
	_town_tick = t
	_town_game = id
	if not next or app.time < duck_to or _proximity(app) < .30 or not _listen(app, "effects"):
		return
	var view := Rect2(Vector2.ZERO, app.size)
	for b in g.s.works:
		if b.f != app.me or not (b.end == t or b.get("upgrade_end", -1) == t or b.get("keep_end", -1) == t):
			continue
		if view.has_point(app.sea.screen(b.pos)):
			cue(app, "wood")
			return
	if app.time < _heard_goods:
		return
	for ship in g.s.fleet:
		if ship.f == app.me and ship.pay > 0 and ship.paid_on == t and view.has_point(app.sea.screen(ship.p)):
			cue(app, "coin", true)
			_heard_goods = app.time + 5.
			return


func mix(app, dt: float):
	if not app.muted and is_instance_valid(music):
		_song(app, dt)
		_place(app, dt)
		_battle(app)
		_town(app)
