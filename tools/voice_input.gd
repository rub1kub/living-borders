extends "first_input.gd"
## --headless --audio-driver Dummy --script ../tools/voice_input.gd -- --silent
## No hardware calls. Feed keyboard and touch events into the real controls.

class FakeMic extends "res://ui/voice_panel.gd":
	var starts := 0

	func _open_device() -> int:
		starts += 1
		return 960


func press(code: Key, down: bool):
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	await frame()


func contact(action: String, down: bool):
	var point := Vector2(400, 400)
	for b in app.buttons:
		if b[1] == action:
			point = b[0].get_center()
	var e := InputEventScreenTouch.new()
	e.index = 5
	e.position = root.get_final_transform() * app.get_global_transform_with_canvas() * point
	e.pressed = down
	Input.parse_input_event(e)
	await frame()


func run():
	if DisplayServer.get_name() != "headless" or not isolate_profile():
		quit(1)
		return
	root.size = Vector2i(960, 540)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	var mic = FakeMic.new()
	app.mic = mic
	root.focus_exited.connect(mic.stop)
	if not await start_classic():
		return finish()
	app.paused = true
	app.muted = false
	app.game.s.t = 0
	app.game.set_teams(app.Game.TWO_TEAMS, 4)
	app.net.mode = app.net.HOST
	app.net._active = true
	app.net.player_limit = 4
	app.net._seats = {1: 0, 2: 1, 3: 2, 4: 3}
	await frame()
	await press(KEY_V, true)
	await press(KEY_V, false)
	check(not app.options.mic and mic.starts == 0, "Default microphone is off")
	await button("voice_setup")
	check(app.page == "settings" and app.menu.preferences.audio_tab, "Go straight to audio")
	await button("toggle_mic")
	check(app.options.mic and not mic.held and mic.starts == 0, "Enabling does not record")
	await button("esc")
	await button("resume")
	app.paused = true
	await frame()
	await press(KEY_V, true)
	check(mic.channel == mic.COMMON and mic.starts == 1, "Hold for all players")
	await press(KEY_G, true)
	await press(KEY_G, false)
	check(mic.channel == mic.COMMON and mic.starts == 1, "Do not change recipients while talking")
	await press(KEY_V, false)
	check(not mic.held, "Release stops voice")
	await press(KEY_G, true)
	check(mic.channel == mic.ALLIES, "Hold for team")
	app.net._seats.erase(3)
	await frame()
	check(not mic.held, "No public fallback when last ally leaves")
	await press(KEY_G, false)
	await press(KEY_G, true)
	check(not mic.held and mic.starts == 2, "No microphone without allies")
	await press(KEY_G, false)
	app.net._seats[3] = 2
	await button("chat_open")
	await press(KEY_V, true)
	await press(KEY_V, false)
	check(not mic.held and mic.starts == 2, "Typing in chat never speaks")
	await button("chat_players")
	await button("chat_mute_1")
	check(app.net.voice.is_muted(1), "Text mute also silences voice")
	await button("chat_mute_1")
	check(not app.net.voice.is_muted(1), "Voice unmuted")
	await button("chat_close")
	await contact("voice_team", true)
	check(mic.channel == mic.ALLIES and mic.held == "finger5" and not app.pressed, "Touch to talk never draws a border")
	await contact("", false)
	check(not mic.held, "Release outside stops voice " + mic.held)
	check(app.fingers.is_empty(), "No dangling touch " + str(app.fingers))
	await contact("voice_all", true)
	root.focus_exited.emit()
	check(not mic.held, "Focus loss stops voice")
	await contact("", false)
	await press(KEY_V, true)
	app.open_menu("pause")
	check(not mic.held, "Opening menu stops voice")
	app.close_menu()
	app.paused = true
	await press(KEY_V, false)
	await press(KEY_G, true)
	app.options.sound = false
	await frame()
	check(not mic.held and app.net.voice._gain == 0., "Master mute also stops microphone")
	for rate in [8000, 16000, 22050, 44100, 48000, 96000]:
		var frames := PackedVector2Array()
		for i in rate / 50:
			frames.append(Vector2.ONE * (.3 * sin(TAU * 410. * i / rate) + .12 * cos(TAU * 250. * i / rate)))
		var pcm = mic.downsample(frames)
		var energy := 0.
		for x in pcm:
			energy += x * x
		check(pcm.size() == 320 and energy > 4. and energy < 60., "20 ms frame at %d Hz" % rate)
	app.net._seats.clear()
	app.net.mode = app.net.SOLO
	app.net._active = false
	app.muted = true
	finish()
