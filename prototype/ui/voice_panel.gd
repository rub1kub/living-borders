extends RefCounted
## Microphone capture is opt-in and scoped to a held key, mouse or finger.
## No input bus is mixed into the speakers and no samples go into saved state.
const L = preload("res://i18n/catalog.gd")
const Voice = preload("res://voice.gd")
const COMMON := "voice_all"
const ALLIES := "voice_team"

var held := ""
var _held_mods := 0
var channel := ""
var _enabled_before := false
var _hardware := false
var _last_data := 0
var _input_count := 0
var _floor := 0.


func _available(app) -> bool:
	return (
		app.net.mode != app.net.SOLO and app.net._active and app.running
		and app.page == "" and app.game.s.winner < 0 and not app.net.comms.opened
		and not app.hidden_hud and not app.popup and not app.quote and not app.builder.active
		and not app.sketching
	)


func _open_device() -> int:
	if DisplayServer.get_name() == "headless":
		return 0
	_enabled_before = ProjectSettings.get_setting("audio/driver/enable_input", false)
	ProjectSettings.set_setting("audio/driver/enable_input", true)
	if AudioServer.set_input_device_active(true) != OK:
		ProjectSettings.set_setting("audio/driver/enable_input", _enabled_before)
		return 0
	_hardware = true
	# A previous push-to-talk session must never leak into another channel.
	var stale := AudioServer.get_input_frames_available()
	if stale > 0:
		AudioServer.get_input_frames(stale)
	return roundi(AudioServer.get_input_mix_rate() * Voice.FRAME_MS * .001)


func stop():
	if _hardware:
		AudioServer.set_input_device_active(false)
		ProjectSettings.set_setting("audio/driver/enable_input", _enabled_before)
		_hardware = false
	_input_count = 0
	_floor = 0.
	channel = ""
	held = ""
	_held_mods = 0


func _start(app, button: String, token: String):
	if held or app.muted or not _available(app):
		return
	if not app.options.mic or not app.options.sound or not app.options.volume:
		app.toast(L.t("voice.enable"))
		return
	if button == ALLIES and not app.net.comms.has_team():
		app.toast(L.t("voice.no_team"))
		return
	_input_count = _open_device()
	if _input_count < 1:
		stop()
		app.toast(L.t("voice.unavailable"))
		return
	_last_data = Time.get_ticks_msec()
	channel = button
	held = token


func input(app, e: InputEvent) -> bool:
	var token := ""
	var action := ""
	var pressed := false
	if e is InputEventKey:
		var scan: int = app.hotkeys.physical(e)
		token = "key" + str(scan)
		pressed = e.pressed
		if not pressed and _held_mods & int(app.hotkeys.MODIFIERS.get(scan, 0)):
			stop()
			return true
		if pressed:
			if e.echo:
				return false
			action = app.hotkeys.action(app, e)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		action = app.hit(e.position)
		# Godot sends an emulated mouse press before the original touch.
		# It must never become the owner of a push-to-talk session.
		if e.device == InputEvent.DEVICE_ID_EMULATION:
			return held.begins_with("finger") or action in [COMMON, ALLIES]
		token = "mouse"
		pressed = e.pressed
	elif e is InputEventScreenTouch:
		token = "finger" + str(e.index)
		action = app.hit(e.position)
		pressed = e.pressed and not e.canceled
	elif e is InputEventScreenDrag:
		return held == "finger" + str(e.index)
	else:
		return false
	if token == held and not pressed:
		stop()
		if e is InputEventScreenTouch:
			app.last_touch = app.time
		return true
	if not pressed or action not in [COMMON, ALLIES] or not _available(app):
		return false
	if e is InputEventScreenTouch:
		app.last_touch = app.time
	_start(app, action, token)
	if e is InputEventKey and held == token:
		_held_mods = int(e.get_modifiers_mask()) & app.hotkeys.MODS
	return true


func downsample(input_frames: PackedVector2Array) -> PackedFloat32Array:
	# Area-weighted resampling keeps the packet duration stable for both
	# 44.1 and 48 kHz hardware. DC and very low frequencies are attenuated.
	var mono := PackedFloat32Array()
	mono.resize(Voice.FRAME_SAMPLES)
	var step := float(input_frames.size()) / Voice.FRAME_SAMPLES
	if step <= 0.:
		return mono
	for i in Voice.FRAME_SAMPLES:
		var left := i * step
		var right := left + step
		var total := 0.
		for n in range(floori(left), mini(input_frames.size(), ceili(right))):
			var weight := minf(right, n + 1.) - maxf(left, n)
			total += (input_frames[n].x + input_frames[n].y) * .5 * weight
		var value := total / step
		_floor += .025 * (value - _floor)
		mono[i] = clampf((value - _floor) * 1.25, -1., 1.)
	return mono


func mix(app):
	var on: bool = not app.muted and app.options.sound and app.options.volume > 0
	var gain: float = float(app.options.volume * app.options.voice) / 10000. if on else 0.
	app.net.voice.set_gain(gain)
	if not held:
		return
	if not on or not app.options.mic or not _available(app) or (channel == ALLIES and not app.net.comms.has_team()):
		stop()
		return
	if not _hardware:
		return
	var available := AudioServer.get_input_frames_available()
	if available > _input_count * Voice.BURST:
		AudioServer.get_input_frames(available - _input_count * Voice.BURST)
	for k in Voice.BURST:
		if AudioServer.get_input_frames_available() < _input_count:
			break
		var data := AudioServer.get_input_frames(_input_count)
		if data.size() != _input_count:
			break
		_last_data = Time.get_ticks_msec()
		if not app.net.voice.send_frame(downsample(data), channel == ALLIES):
			break
	if Time.get_ticks_msec() - _last_data > 1800:
		stop()
		app.toast(L.t("voice.unavailable"))


func draw(app):
	if not _available(app):
		return
	if app.ledger.bounds.has_point(app.pointer) and not held:
		return
	var x := 120.
	if not app.options.mic or not app.options.sound or not app.options.volume:
		app.btn(Rect2(x, 130, 106, 40), "voice_setup", L.t("voice.title"), false, 17)
		x += 115.
	else:
		for k in [COMMON, ALLIES]:
			if k == ALLIES and not app.net.comms.has_team():
				continue
			var label = app.hotkeys.prefix(k) + L.t("voice.public" if k == COMMON else "voice.allies")
			if channel == k:
				label = L.t("voice.on_air")
			app.btn(Rect2(x, 130, 152, 40), k, label, channel == k, 16)
			x += 160.
	var names := PackedStringArray()
	for f in app.net.voice.active_speakers():
		if f != app.me:
			names.append(app.game.country(f))
	if not names.is_empty():
		app.panel(Rect2(22, 87, 378, 36), app.INK, app.MINT, 6)
		app.text_at(32, 112, L.t("voice.speaking") % ", ".join(names), 16, app.MINT, app.bold, 0, 355)
