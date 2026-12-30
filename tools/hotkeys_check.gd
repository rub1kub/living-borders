extends "first_input.gd"
## godot --headless --path prototype --script ../tools/hotkeys_check.gd -- --silent
## Real input dispatch. This fixture never opens a device, peer or public lobby.
const Keys = preload("res://hotkeys.gd")


class FakeMic extends "res://ui/voice_panel.gd":
	func _open_device() -> int:
		return 960


func event(code: int, down: bool, echo := false, logical := 0):
	var e := InputEventKey.new()
	e.physical_keycode = code & KEY_CODE_MASK
	e.keycode = logical if logical else e.physical_keycode
	e.pressed = down
	e.echo = echo
	e.ctrl_pressed = bool(code & KEY_MASK_CTRL)
	e.shift_pressed = bool(code & KEY_MASK_SHIFT)
	e.alt_pressed = bool(code & KEY_MASK_ALT)
	Input.parse_input_event(e)


func combo(code: int, repeat := false, logical := 0):
	event(code, true, false, logical)
	if repeat:
		event(code, true, true, logical)
	event(code, false, false, logical)
	if repeat:
		event(code, true, false, logical)
		event(code, false, false, logical)
	await frame()


class LocalDirectory extends "res://directory.gd":
	var copied_count := 0
	var join_count := 0

	func join(_app, _value: String):
		join_count += 1

	func invite(_app):
		copied_count += 1


func focus_button(id: String, code := KEY_TAB) -> bool:
	for _i in app.buttons.size() + 1:
		await combo(code)
		if app.hotkeys._focus == id:
			return app.hotkeys._valid_focus(app)
	return false


func navigation():
	var keys = app.hotkeys
	await combo(KEY_ENTER)
	check(app.page == "title" and not keys._focus, "Enter alone never selects or starts a match")
	await combo(KEY_TAB)
	check(keys._focus == "online", "Tab explicitly starts menu navigation")
	await combo(KEY_MASK_SHIFT | KEY_TAB)
	check(keys._focus == "profile", "Reverse wraps to last available button")
	await combo(KEY_ENTER, true)
	check(app.page == "profile" and not keys._focus, "Select profile once, clear focus on transition")
	await key(KEY_ESCAPE)
	await combo(KEY_F1)
	check(app.page == "help", "Help from title")
	await key(KEY_ESCAPE)
	await combo(KEY_O)
	await combo(KEY_K)
	check(keys.panel.active and app.page == "settings", "Keyboard settings via menu shortcuts")
	await combo(KEY_F6)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(32, 26)
	motion.relative = Vector2(4, 2)
	Input.parse_input_event(motion)
	await frame()
	check(not keys._focus, "Pointer takes focus away from keyboard")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	await combo(KEY_M)
	check(app.page == "atlas", "Atlas from title")
	await key(KEY_ESCAPE)
	await combo(KEY_S)
	check(app.page == "setup" and not app.running, "Single-player shortcut only opens setup")
	if check(await focus_button("difficulty_normal"), "Bot difficulty reachable"):
		await combo(KEY_ENTER)
		check(not app.options.gentle_bots and not app.running, "Difficulty changed without starting a match")
	await key(KEY_ESCAPE)
	await combo(KEY_N)
	check(app.page == "servers" and not app.directory.configured, "Offline room browser")
	await combo(KEY_J)
	check(app.page == "join" and app.addr.has_focus(), "Join opens the address editor")
	app.addr.release_focus()
	await combo(KEY_TAB)
	check(keys._focus == "@address", "Address is explicitly reachable")
	await combo(KEY_TAB)
	await combo(KEY_F7)
	check(app.profile.field.has_focus(), "Nickname is separately reachable from join")
	await combo(KEY_ENTER, true)
	check(app.addr.has_focus() and app.directory.join_count == 0 and app.page == "join",
		"Submitting nickname twice cannot connect")
	await key(KEY_ESCAPE)
	await combo(KEY_C, true)
	check(app.page == "network" and not app.net._peer, "Create opens setup, never publishes it")
	var before: int = app.room.players
	if check(await focus_button("players_more", KEY_F6), "Universal keys reach setup buttons"):
		await combo(KEY_F7, true)
		check(app.room.players == before + 1 and not keys._focus, "Universal activation only once")
	if check(await focus_button("players_less"), "Previously disabled control is available"):
		app.room.players = 2
		await frame()
		check(not keys._focus and not keys._target(app, "players_less"), "Disabled button loses focus")
	await key(KEY_ESCAPE)
	await combo(KEY_TAB)
	app.open_menu("title")
	await frame()
	check(not keys._focus, "External menu transition drops navigation focus")
	await combo(KEY_TAB)
	app._focus_lost()
	check(not keys._focus, "Window focus loss cancels selection")
	check(keys.assign("menu_next", KEY_F4), "Menu navigation can be reassigned")
	await combo(KEY_TAB)
	check(not keys._focus, "Removed menu shortcut stays inactive")
	await combo(KEY_F4)
	check(keys._focus == "online", "New shortcut moves keyboard focus")
	keys.assign("menu_next", KEY_TAB)
	await combo(KEY_P)
	check(app.page == "profile", "Profile from title")
	await combo(KEY_TAB)
	await combo(KEY_ENTER)
	await combo(KEY_F6)
	check(app.profile.field.has_focus() and not keys._focus, "Nickname reachable, then editor owns all shortcuts")
	await key(KEY_ESCAPE)


func lobby_navigation():
	# No peer or system clipboard. Exercise the actual room renderer and handlers.
	var link = app.net
	link.mode = link.HOST
	link.map_kind = "classic"
	link.local_ip = "127.0.0.1"
	link.player_limit = 2
	link.humans = 2
	link.member_names = PackedStringArray(["Host", "Guest"])
	link._seats = {1: 0, 2: 1}
	app.open_menu("lobby")
	await frame()
	await combo(KEY_I)
	check(app.directory.copied_count == 1, "Visible Invite uses the lobby handler")
	link.entry_locked = true
	await frame()
	await combo(KEY_U)
	await combo(KEY_I)
	check(app.menu.servers._manage and app.directory.copied_count == 1, "Manage players works, locked invitation stays disabled")
	await key(KEY_ESCAPE)
	check(app.page == "lobby" and not app.menu.servers._manage, "Escape leaves moderation before lobby")
	link.leave()
	app.open_menu("title")
	await frame()


func panel():
	var keys = app.hotkeys
	var initial: Dictionary = keys.bindings.duplicate()
	var consistent := true
	for id in initial:
		if not keys.valid(initial[id]) or keys.conflicts(id, initial[id]) or not keys.label(initial[id]):
			consistent = false
	check(consistent and initial.size() >= 100, "Default shortcuts have no simultaneous conflicts")
	check(not keys.assign("pause", KEY_ESCAPE) and not keys.assign("pause", KEY_SHIFT), "Escape is reserved")
	check(not keys.valid(-2) and not keys.valid("A") and not keys.valid(KEY_UNKNOWN), "Invalid mappings rejected")
	await button("settings")
	await button("settings_keys")
	check(app.page == "settings" and keys.panel.active, "Keyboard settings reachable")
	for lang in ["en", "ru"]:
		app.options.language = lang
		app.apply_options()
		for index in keys.GROUPS.size():
			await button("key_group_" + str(index))
			var group: String = keys.GROUPS.keys()[index]
			var seen := {}
			var good: bool = not app.L.t("keys.section." + group).begins_with("keys.")
			for row in app.buttons:
				var box: Rect2 = row[0]
				if not row[1].begins_with("key_"):
					continue
				if app.hit(box.get_center()) != row[1] or not Rect2(Vector2.ZERO, app.size).encloses(box):
					good = false
				seen[row[1]] = true
			for row in keys.GROUPS[group]:
				if not seen.has("key_bind_" + row[0]) or app.L.t("keys.action." + row[0]).begins_with("keys."):
					good = false
			check(good, "All bindings visible in " + lang + " / " + group)
	await button("key_group_0")
	await button("key_bind_pause")
	await combo(KEY_C)
	check(keys.panel.capturing() and keys.bindings == initial, "Conflict waits for consent")
	await key(KEY_ESCAPE)
	check(keys.panel.active and keys.bindings == initial, "Escape cancels only capture")
	await button("key_bind_pause")
	await combo(KEY_C)
	if check(await focus_button("key_confirm"), "Conflict dialog accepts keyboard selection"):
		await combo(KEY_ENTER, true)
	check(keys.bindings.pause == KEY_C and not keys.bindings.cards, "Explicit conflict replacement")
	await button("key_bind_pause")
	for row in app.buttons:
		if row[1] != "key_clear":
			continue
		var transform = root.get_final_transform() * app.get_global_transform_with_canvas()
		for down in [true, false]:
			var tap := InputEventScreenTouch.new()
			tap.index = 3
			tap.position = transform * row[0].get_center()
			tap.pressed = down
			Input.parse_input_event(tap)
			await frame()
		break
	check(not keys.panel.capturing() and not keys.bindings.pause, "A tap clears the binding in its dialog")
	await create_timer(.55).timeout
	await button("key_bind_pause")
	check(not app.buttons.any(func(row): return row[1] == "key_clear"), "Unbound actions have no redundant clear button")
	await key(KEY_ESCAPE)
	var cold := Keys.new()
	cold.load_bindings()
	check(not cold.bindings.pause and not cold.bindings.cards, "Cleared keys persist")
	await button("key_reset")
	await button("key_cancel")
	check(not keys.bindings.pause, "Declining reset preserves edits")
	await button("key_reset")
	await button("key_confirm")
	check(keys.bindings == initial, "Reset restores every category")
	await button("key_bind_pause")
	await combo(KEY_K, false, KEY_X)
	cold.load_bindings()
	check(cold.bindings.pause == KEY_K and cold.bindings == keys.bindings, "Physical position saved across layouts")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	check(app.page == "title", "Keyboard panel returns through settings")


func type_text(value: String):
	for n in value.length():
		for state in [true, false]:
			var e := InputEventKey.new()
			e.physical_keycode = KEY_K
			e.keycode = value[n].to_upper().unicode_at(0)
			e.unicode = value.unicode_at(n)
			e.pressed = state
			Input.parse_input_event(e)
		await frame()


func text_entry():
	await button("profile")
	app.profile.field.grab_focus()
	await frame()
	var original_mode := root.mode
	app.profile.field.clear()
	await type_text("Кирилл")
	check(app.profile.field.text == "Кирилл", "Cyrillic nickname entered without shortcuts")
	await combo(KEY_F11)
	check(app.profile.field.has_focus() and app.page == "profile" and root.mode == original_mode, "Nickname editor blocks global shortcuts")
	await key(KEY_ESCAPE)
	app.open_menu("join")
	await frame()
	app.addr.clear()
	app.addr.grab_focus()
	await type_text("10.1.0.8")
	await combo(KEY_F11)
	check(app.addr.text == "10.1.0.8" and app.page == "join" and root.mode == original_mode, "Address editor owns input")
	app.open_menu("title")
	await frame()
	await button("atlas")
	await combo(KEY_E)
	check(app.atlas.editing, "Map editor shortcut")
	app.atlas.field.grab_focus()
	await combo(KEY_B)
	check(not app.atlas.bucket and app.atlas.field.has_focus(), "Typing a map name cannot change the brush")
	await key(KEY_ESCAPE)
	await combo(KEY_B)
	check(app.atlas.bucket and app.page == "atlas", "First Escape releases the editor field")
	await combo(KEY_4)
	check(app.atlas.brush == 3, "Number keys use the terrain context")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)


func play():
	app.page = ""
	app.chosen_world = app.Game.World.new(4)
	app.reset()
	app.running = true
	app.paused = true
	await frame()
	await combo(KEY_F6)
	check(not app.hotkeys._focus.is_empty(), "Universal traversal on map")
	await combo(KEY_TAB)
	check(app.popup == "news" and not app.hotkeys._focus, "Tab in match remains news")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	await combo(KEY_O)
	check(app.page == "settings", "Settings from pause")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	check(app.page == "" and not app.paused, "Returning from the pause menu resumes play")
	app.paused = true
	await combo(KEY_SPACE)
	check(app.paused, "Old pause key inactive")
	await combo(KEY_K, false, KEY_X)
	check(not app.paused and not app.popup, "Layout-independent pause")
	await combo(KEY_K)
	var clean := true
	for k in range(1, 12):
		await combo(app.hotkeys.bindings["plan_tool_" + str(k)])
		if not app.builder.active or app.builder.kind != k:
			clean = false
	await key(KEY_ESCAPE)
	check(clean and not app.game.s.works, "All building types selectable without purchasing")
	await combo(KEY_L)
	await combo(KEY_F6)
	check(app.hotkeys._focus in ["layers", "layer_0"], "Layer sheet excludes intercepted HUD buttons")
	await combo(KEY_3)
	check(app.layers.mode == app.layers.SUPPLY and app.popup == "", "Layer-specific selection")
	await combo(KEY_D)
	check(app.popup == "diplomacy" and app.partner != app.me, "Open diplomacy")
	await combo(KEY_F6)
	check(app.hotkeys._focus == "close", "Modal traversal skips covered buttons and the backdrop")
	await combo(KEY_2)
	check(app.diplomacy._tab == 1, "Trade tab")
	await key(KEY_ESCAPE)
	app.game.draw(0)
	await combo(KEY_C)
	var before: int = app.game.s.f[0].choices
	await combo(KEY_1, true)
	check(app.game.s.f[0].choices == before + 1 and not app.builder.active, "Double tap picks just one card")


func production():
	var g = app.game
	var player = g.s.f[0]
	var home: int = g.capital(0)
	var point: Vector2 = g.positions[home]
	g.s.works.append({"kind": g.Works.BARRACKS, "f": 0, "home": home, "pos": point, "launch": point, "start": 0, "end": 0})
	player.gold = 0
	player.g = 20
	await combo(KEY_A)
	await combo(KEY_W)
	await combo(KEY_1)
	check(app.popup == "army" and app.army.tab == app.army.PRODUCTION, "Production tab and first line")
	var add := KEY_MASK_SHIFT | KEY_ENTER
	await combo(add)
	check(not player.production[0].quantity, "Disabled button cannot spend")
	player.gold = 12
	await frame()
	await combo(add, true)
	check(player.production[0].quantity == 1 and player.gold == 11 and player.g == 18, "Double press and echo pay once")
	await combo(KEY_DELETE)
	check(not player.production[0].quantity and player.gold == 12, "Cancel selected queue")
	await combo(KEY_3)
	await combo(add)
	check(not player.production[2].quantity and not app.builder.active, "Missing facility cannot enqueue")
	await key(KEY_ESCAPE)


func social():
	app.mic = FakeMic.new()
	app.muted = false
	app.options.mic = true
	app.net.mode = app.net.HOST
	app.net._active = true
	app.net.player_limit = 4
	app.net._seats = {1: 0, 2: 1, 3: 2, 4: 3}
	app.game.set_teams(app.Game.TWO_TEAMS, 4)
	check(app.hotkeys.assign("voice_all", KEY_MASK_CTRL | KEY_K), "Rebind push to talk")
	await frame()
	event(KEY_MASK_CTRL | KEY_K, true)
	await frame()
	check(app.mic.channel == app.mic.COMMON, "Voice uses remapped key")
	event(KEY_CTRL, false)
	await frame()
	check(not app.mic.held, "Releasing modifier ends voice")
	event(KEY_K, false)
	event(KEY_G, true)
	await frame()
	check(app.mic.channel == app.mic.ALLIES, "Hold team voice")
	event(KEY_SHIFT, true)
	event(KEY_MASK_SHIFT | KEY_G, false)
	event(KEY_SHIFT, false)
	await frame()
	check(not app.mic.held, "Releasing the held key with a new modifier stops voice")
	await combo(KEY_ENTER)
	check(app.net.comms.opened and not app.popup, "Enter remains chat during play")
	await key(KEY_ESCAPE)
	await combo(KEY_MASK_SHIFT | KEY_ENTER)
	if not check(app.net.comms.opened and not app.net.comms._team, "Explicit public chat"):
		return
	await type_text("Чат")
	await combo(KEY_TAB)
	check(app.net.comms._field.has_focus() and app.net.comms._field.text == "Чат" and app.popup == "", "Tab keeps the draft and focus in chat")
	await combo(KEY_MASK_CTRL | KEY_K)
	await combo(KEY_A)
	check(app.net.comms.opened and not app.mic.held and not app.popup, "Chat owns keyboard input")
	await key(KEY_ESCAPE)
	check(not app.net.comms.opened and app.page == "" and not app.popup, "Escape closes chat only")
	await combo(KEY_MASK_CTRL | KEY_T)
	check(app.net.comms.opened and app.net.comms._team, "Explicit team chat")
	await key(KEY_ESCAPE)
	for pair in [[KEY_H, "chat_pin"], [KEY_MASK_SHIFT | KEY_H, "chat_guard"], [KEY_MASK_CTRL | KEY_H, "chat_attack"]]:
		var shortcut := InputEventKey.new()
		shortcut.physical_keycode = pair[0] & KEY_CODE_MASK
		shortcut.ctrl_pressed = bool(pair[0] & KEY_MASK_CTRL)
		shortcut.shift_pressed = bool(pair[0] & KEY_MASK_SHIFT)
		check(app.hotkeys.action(app, shortcut) == pair[1] and pair[1] in app.net.comms.SIGNALS,
			"Team map shortcut " + pair[1])
	app.muted = true
	app.net._active = false
	app.net.mode = app.net.SOLO


func run():
	if not isolate_profile() or ProjectSettings.globalize_path(Keys.PATH) != profile.path_join("_keys.cfg"):
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(960, 540)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.directory = LocalDirectory.new()
	app.directory.configure("")
	await frame()
	await navigation()
	await lobby_navigation()
	await panel()
	await text_entry()
	await play()
	await production()
	await social()
	if FileAccess.file_exists(Keys.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Keys.PATH))
	finish()
