extends "first_input.gd"
## godot --headless --path prototype --script ../tools/chat_check.gd
## Use the real HUD, input path and fonts without starting a game or loading preferences.


class Hud extends "res://main.gd":
	var chat
	var commands := []

	func _ready():
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		sea.hide()
		sea.add_child(sea.frontier)
		sea.add_child(sea.districts)
		add_child(discord)
		add_child(sea)
		add_child(soft_light)
		game = Game.new()
		net = preload("res://net.gd").new()
		net.app = self
		add_child(net)
		chat = net.comms
		net.mode = net.HOST
		net._active = true
		net.player_limit = 4
		net._seats = {1: 0}
		page = ""
		running = true
		game.s.jobs = [{"f": 1, "kind": Game.ATTACK, "b": game.capital(0), "power": 6, "start": 0, "clash": 4, "end": 10}]

	func _process(delta):
		time += delta
		queue_redraw()

	func _draw():
		buttons.clear()
		chat.draw(self)
		if builder.active:
			btn(Rect2(160, 420, 210, 42), "plan_ok", "Build")
		elif quote and not quote.err:
			btn(Rect2(160, 420, 210, 42), "claim_ok", "Claim")
		var incoming = danger()
		if incoming:
			combat.warning(self, incoming)

	func tap(id, point):
		if id.begins_with("chat_"):
			super.tap(id, point)
		elif not chat.handle(self, id):
			commands.append(id)


func visible(id: String) -> bool:
	return app.buttons.any(func(b): return b[1] == id and app.hit(b[0].get_center()) == id)


func type_keys(value: String):
	for i in value.length():
		for pressed in [true, false]:
			var e := InputEventKey.new()
			e.pressed = pressed
			e.unicode = value.unicode_at(i)
			e.keycode = value[i].to_upper().unicode_at(0)
			e.physical_keycode = e.keycode
			Input.parse_input_event(e)
		await process_frame
	await frame()


func touch(id: String):
	for b in app.buttons:
		if b[1] == id:
			var point: Vector2 = root.get_final_transform() * b[0].get_center()
			for down in [true, false]:
				var e := InputEventScreenTouch.new()
				e.position = point
				e.pressed = down
				Input.parse_input_event(e)
				await frame()
			return
	check(false, "Missing touch target " + id)


# Hotkeys filter repeated confirmations by monotonic wall time.
# A simulated quarter-second can be just a few frames with --fixed-fps.
func after_submit():
	var deadline := Time.get_ticks_msec() + 250
	while Time.get_ticks_msec() < deadline:
		await process_frame


func closed() -> bool:
	var chat = app.chat
	return not chat.opened and not chat._field and chat._editors.is_empty() and chat.get_child_count() == 0


func channel_drafts():
	var chat = app.chat
	await button("chat_open")
	await type_keys("Север")
	var team: LineEdit = chat._field
	await button("chat_all")
	# Undo must not restore a line that was typed for allies.
	for down in [true, false]:
		var undo := InputEventKey.new()
		undo.keycode = KEY_Z
		undo.physical_keycode = KEY_Z
		undo.ctrl_pressed = true
		undo.pressed = down
		Input.parse_input_event(undo)
		await frame()
	check(chat._field.text.is_empty() and not team.visible, "All starts empty, including native undo")
	team.text_submitted.emit(team.text)
	check(chat._messages.is_empty(), "Ignore a late submission from the hidden editor")
	await key(KEY_ENTER)
	check(chat._messages.is_empty(), "Enter cannot forward the team draft to everyone")
	await type_keys("Привет")
	await button("chat_team")
	check(chat._field.text == "Север" and chat._field.has_focus(), "Restore the team draft")
	await button("chat_players")
	await button("chat_all")
	check(chat._field.text == "Привет", "Restore the public draft from the player list")
	await key(KEY_ESCAPE)
	check(closed(), "Esc drops both drafts and edit histories")
	await button("chat_open")
	check(chat._field.text.is_empty(), "No public draft after cancel")
	await button("chat_team")
	check(chat._field.text.is_empty(), "No team draft after cancel")
	await type_keys("Юг")
	await button("chat_all")
	await type_keys("Мир")
	app.net._seats.erase(13)
	await frame()
	check(chat.opened and chat._field.text == "Мир" and not chat._editors.has(true),
		"Losing the last ally clears the hidden team editor only")
	app.net._seats[13] = 2
	await frame()
	await button("chat_team")
	check(chat._field.text.is_empty(), "A new ally never revives a previous team draft")
	await button("chat_close")
	chat.clear()


func run():
	root.size = Vector2i(960, 540)
	app = Hud.new()
	root.add_child(app)
	await frame()
	var chat = app.chat
	check(app.hit(Vector2(30, 140)) == "chat_open", "Chat at 22,130")
	app.builder.active = true
	await frame()
	await key(KEY_ENTER)
	app.builder.active = false
	app.quote = {"err": ""}
	await after_submit()
	await frame()
	await key(KEY_ENTER)
	app.quote = {"err": "disabled"}
	await after_submit()
	await frame()
	await key(KEY_ENTER)
	app.quote = {}
	await frame()
	check(not chat.opened and app.commands == ["plan_ok", "claim_ok"], "Keep both confirmation shortcuts")
	app.commands.clear()
	await key(KEY_ENTER)
	if not check(chat.opened and chat._field.has_focus(), "Enter opens native editor"):
		return finish()
	check(not visible("chat_team"), "Free-for-all has no team button")
	await type_keys("Ёж abc 12")
	check(chat._field.text == "Ёж abc 12" and app.commands.is_empty(), "Typing never orders units or opens cards")
	await key(KEY_ENTER)
	check(chat._messages.size() == 1 and chat._field.text.is_empty(), "Enter sends once")
	await type_keys("xyz")
	check(chat._field.text == "xyz", "Keep editing after Enter")
	await key(KEY_ENTER)
	check(chat._messages.size() == 1 and chat._field.text == "xyz", "Cooldown preserves draft")
	chat._next.clear()
	chat._send_after = 0
	await frame()
	await button("chat_send")
	check(chat._messages.size() == 2 and chat._field.text.is_empty(), "Mouse sends")
	await key(KEY_ESCAPE)
	check(closed() and app.commands.is_empty(), "Esc closes only chat")
	app.net._seats = {1: 0, 12: 1, 13: 2, 14: 3}
	app.game.set_teams(app.Game.TWO_TEAMS, 4)
	chat.clear()
	await frame()
	await channel_drafts()
	await button("chat_open")
	await type_keys("Восток")
	await touch("chat_pin")
	check(chat.marking and not chat._field.visible, "Tap to aim at the map")
	await touch("chat_guard")
	check(chat.marking and chat.mark_kind == "guard", "Choose defence without sending a map order")
	var town: int = app.game.capital(0)
	var on_warning := false
	for entry in app.buttons:
		if entry[1] != "alert" + str(town):
			continue
		app.pointer = entry[0].get_center()
		on_warning = chat._signal_point(app, chat.mark_kind) == app.game.positions[town]
		break
	check(on_warning, "The warning points to the attacked town instead of the land below the HUD")
	chat._send_after = Time.get_ticks_msec() + 1000
	await touch("alert" + str(town))
	check(chat.marking and not app.commands, "A signal on cooldown never triggers the battle control")
	chat._send_after = 0
	await touch("chat_attack")
	check(chat.marking and chat.mark_kind == "attack", "Change the signal before sending")
	app.tap("confirm", Vector2.ZERO)
	await frame()
	check(chat.opened and not chat.marking and not app.commands and chat._field.text == "Восток",
		"Conflicting tap returns to chat without spending troops")
	await touch("chat_pin")
	check(chat.marking and chat.mark_kind == "", "Fresh signal defaults to a regular ping")
	await key(KEY_ESCAPE)
	var repeat := InputEventKey.new()
	repeat.pressed = true
	repeat.echo = true
	repeat.keycode = KEY_ESCAPE
	Input.parse_input_event(repeat)
	await frame()
	check(chat.opened and chat._field.text == "Восток", "Escape repeat preserves the draft")
	await touch("chat_pin")
	await touch("chat_back")
	check(not chat.marking and chat._field.text == "Восток", "Return without losing a team draft")
	await touch("chat_pin")
	app.net._seats.erase(13)
	await frame()
	check(not chat.marking and closed(), "Losing the last ally cancels placement and destroys the draft")
	app.net._seats[13] = 2
	chat.clear()
	app.last_touch = -1.
	await frame()
	for scale in [[65, 90], [110, 115]]:
		app.options.text = scale[1]
		root.content_scale_size = Vector2i((Vector2(1440, 840) * 100. / scale[0]).round())
		await frame()
		await button("chat_open")
		check(visible("chat_team") and chat._team, "Team channel selected on first open")
		chat._receive(2, true, "W".repeat(chat.LIMIT))
		await frame()
		check("".join(chat._messages[0].lines).ends_with("W".repeat(chat.LIMIT)), "Full long message")
		controls_fit("chat %d" % scale[0])
		check(chat._field.get_rect().end.x < app.size.x * .5 and chat._field.position.y > 82, "Outside centre and warning")
		await button("chat_all")
		check(not chat._team and chat._field.has_focus(), "Switch to public")
		await button("chat_team")
		await button("chat_players")
		await button("chat_mute_2")
		chat._receive(2, true, "x")
		chat._receive(1, false, "x")
		check(chat._messages.size() == 1 and chat._messages[0].seat == 1, "Selective mute and history removal")
		await button("chat_mute_2")
		chat._receive(2, true, "x")
		check(chat._messages.size() == 2, "Unmute")
		await button("chat_players")
		await button("chat_close")
		check(closed(), "Close button")
		chat.clear()
	await key(KEY_ENTER)
	chat._field.text = "x"
	app.net._seats.erase(13)
	await frame()
	check(closed(), "Discard team draft after last ally leaves")
	await key(KEY_ENTER)
	check(not visible("chat_team") and chat._field.text.is_empty(), "No stale draft in public channel")
	app.page = "result"
	await frame()
	check(closed(), "Hide editor on defeat")
	app.page = ""
	app.net._seats[13] = 2
	chat.clear()
	await frame()
	await touch("chat_open")
	await touch("chat_all")
	check(chat.opened and not chat._team, "Touch opens and switches")
	app.net._seats = {1: 0}
	chat._field.text = "x"
	await touch("chat_send")
	check(chat._messages.size() == 1, "Touch sends")
	await touch("alert" + str(app.game.capital(0)))
	check(not chat.opened and app.commands.back().begins_with("alert"), "Attack warning remains actionable")
	for i in 8:
		chat._receive(1, false, str(i))
	await frame()
	check(chat._messages.size() == 4 and chat._messages[0].text == "7", "Four recent entries only")
	for msg in chat._messages:
		msg.time -= chat.View.PREVIEW_MS
	await frame()
	check(app.hit(Vector2(45, 190)) == "", "Expired preview releases the map")
	chat.clear()
	app.net.mode = app.net.SOLO
	await key(KEY_ENTER)
	check(not visible("chat_open") and not chat.opened and chat._messages.is_empty(), "No chat in solo")
	finish()
