extends RefCounted
## The mix follows the local camera, never the simulation's random stream.
## Play through each phrase, leave quiet intervals and keep orders audible.
const DAY := preload("res://day.gd")
const SONGS := {
	"coast": preload("res://audio/tide.ogg"),
	"night": preload("res://audio/tide_night.ogg"),
	"march": preload("res://audio/tide_march.ogg")
}
const TRIM := {"coast": 8., "night": -2., "march": 9.}
const CUES := {
	"tap": -7., "back": -3., "coin": -6., "deal": -1.,
	"wood": -11., "bell": -4., "signal": -1., "paper": -10.,
	"ice": -11., "shore": 2., "grove": -2.
}
var music: AudioStreamPlayer
var sounds := {}
var clocks := {}
var last_track := ""
var next_music := 0.
var next_place := 0.
var duck_to := 0.
var played_title := false
var was_running := false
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


func cue(app, key: String, moving := false, channel := "effects"):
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
		"coin":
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
	var db: float = CUES[key] - (6. if moving else 0.)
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


func _song(app, dt: float):
	var hear: bool = _listen(app, "music") and app.page != "watch"
	if was_running != app.running:
		was_running = app.running
		played_title = false
		next_music = app.time + (2. if was_running else 0.)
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
	if not hear or app.time < next_music:
		return
	var track := "coast"
	if app.running:
		var hour := fposmod(app.now(), DAY.CYCLE)
		if last_track != "march" and (app.last_attack >= 0 or app.time < app.battle_until + 16. and app.battle_until > 0.):
			track = "march"
		elif hour >= 70. and hour < 125.:
			track = "night"
		if track == last_track and app.time < next_music + 18.:
			return
	else:
		if played_title:
			return
		played_title = true
	last_track = track
	music.stream = SONGS[track]
	music.volume_db = app.gain("music") + TRIM[track] - 8.
	music.play()
	next_music = app.time + music.stream.get_length() + 13.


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


func mix(app, dt: float):
	if not app.muted and is_instance_valid(music):
		_song(app, dt)
		_place(app, dt)
