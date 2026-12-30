extends "first_input.gd"
## Run via test_lobby.ps1. Both processes use main.tscn, isolated preferences
## and ordinary mouse/key events. Only the transport bind address is overridden.
const LOOPBACK := "127.0.0.1"
const LAND_BYTES := 2520 * 1440
const WAIT_MS := 45000
const L = preload("res://i18n/catalog.gd")


# Test-only messages carry observations, never commands or simulation inputs.
class Receipts:
	extends Node
	var reviewer := 0
	var host_waiting := false
	var reports := []
	var matched := false
	var ready_for_pin := false

	@rpc("authority", "call_remote", "reliable")
	func on_map():
		ready_for_pin = true

	@rpc("any_peer", "call_remote", "reliable")
	func lobby_seen():
		if multiplayer.is_server():
			reviewer = multiplayer.get_remote_sender_id()

	@rpc("authority", "call_remote", "reliable")
	func start_blocked():
		host_waiting = true

	@rpc("any_peer", "call_remote", "reliable")
	func report(seat: int, world: Dictionary, revision: int, land: PackedByteArray):
		if multiplayer.is_server():
			reports.append([seat, world, revision, land])

	@rpc("authority", "call_remote", "reliable")
	func accepted():
		matched = true


var receipts := Receipts.new()
var hosting := false
var bots := 0
var locale := ""


func has_button(id: String) -> bool:
	return app.buttons.any(func(entry): return entry[1] == id)


func server_list() -> bool:
	return check(
		app.page == "servers" and not app.running and app.net.mode == app.net.SOLO
		and not app.directory.online and not app.directory.busy and not app.addr.visible
		and has_button("server_create") and has_button("join_page") and not has_button("host"),
		"Server list offers both LAN entry points"
	)


func expect(condition: Callable, label: String) -> bool:
	var until := Time.get_ticks_msec() + WAIT_MS
	while not condition.call() and Time.get_ticks_msec() < until:
		await process_frame
	await frame()
	return check(condition.call(), label)


func lobby_ok(amount: int) -> bool:
	var net = app.net
	var caption := (
		L.t("network.host_lobby") % [amount, 2] if hosting else L.t("network.client_lobby") % [2, amount, 2]
	)
	if hosting:
		caption = LOOPBACK + " · " + caption
	return check(
		(
			app.page == "lobby"
			and not app.running
			and not app.directory.online
			and app.directory.code.is_empty()
			and app.directory.invitation(app) == LOOPBACK
			and has_button("invite")
			and net.status == caption
			and net.humans == amount
			and net.player_limit == 2
			and net.bot_count == bots
			and net.map_scale == 9
			and net.map_kind == "wall"
			and net.deployment.schedule == ({"draw": 150, "peace": 120, "easy": true} if bots else {})
			and net.map_name == ""
			and app.me == (0 if hosting else 1)
			and has_button("begin") == hosting
			and L.t("atlas.wall") == ("Стенка на стенку" if hosting else "Head to head")
		),
		"%s · %s · %s" % [caption, L.t("atlas.wall"), L.t("room.summary") % [L.t("size.huge"), 540, bots]]
	)


func create_room() -> bool:
	await button("server_create")
	if not check(
		app.page == "network" and has_button("host") and not has_button("join_page")
		and not app.directory.online, "Host setup defaults to LAN"
	):
		return false
	controls_fit("network")
	await button("world_size_3")
	await button("world_size_9")
	await button("players_more")
	await button("players_less")
	if not check(app.room.players == 2 and not has_button("players_less"), "Two people including the host"):
		return false
	for _step in 16:
		if app.room.bots == bots:
			break
		await button("bots_more" if app.room.bots < bots else "bots_less")
	if not check(app.room.bots == bots and has_button("bots_less") == (bots > 0), "Set bot count"):
		return false
	await button("atlas")
	if not check(app.page == "atlas" and not has_button("play_map"), "Atlas keeps multiplayer context"):
		return false
	await button("map_wall")
	await button("use_map")
	if not check(
		(
			app.page == "network"
			and app.room.kind == "wall"
			and app.room.size_scale == 9
			and app.room.players == 2
			and app.room.bots == bots
			and app.room.capitals.size() == 2 + bots
		),
		"Selected wall map with lobby settings intact"
	):
		return false
	if not check(app.room.get("bind_ip") != null, "Loopback bind override available"):
		return false
	app.room.bind_ip = LOOPBACK
	if bots > 0:
		await button("team_2")
		await button("match_rules")
		await button("match_draw_150")
		await button("match_peace_120")
		await button("match_easy")
		await capture_frame("timing_host")
	await button("host")
	if not await expect(func(): return app.page == "lobby", "Host opened a lobby"):
		return false
	if not lobby_ok(1) or not check(app.net.can_start(), "Empty human slots never block the host"):
		return false
	await button("room_lock")
	if not check(app.net.entry_locked and not has_button("invite"), "Lock closes admission"):
		return false
	await button("room_lock")
	if not check(not app.net.entry_locked and not has_button("deploy_1"), "Reopened room has no start picker"):
		return false
	await button("chat_open")
	if not check(app.net.comms.opened and not has_button("chat_send") and has_button("begin"), "Alone, unsent chat never blocks launch"):
		return false
	await key(KEY_ESCAPE)
	if not check(not app.net.comms.opened and app.page == "lobby", "Escape closes chat first"):
		return false
	print("READY lobby")
	if not await start_at_quorum():
		return false
	if bots == 0:
		return true
	# The guest disconnects only after the host has observed the start barrier.
	var ticket: int = app.net.load_id
	var world = app.game.map_data
	receipts.start_blocked.rpc_id(receipts.reviewer)
	receipts.reviewer = 0
	if not await expect(
		func(): return app.net.humans == 1 and not app.net.preparing,
		"Guest departure cancelled preparation"
	):
		return false
	if not lobby_ok(1) or not check(
		(
			app.net.mode == app.net.HOST
			and app.net.load_id != ticket
			and app.game.map_data == world
			and app.game.s.t == 0
			and app.game.s.jobs.is_empty()
			and app.game.s.claims.is_empty()
			and 1 not in app.net.bots()
			and app.net.bots().size() == bots
			and has_button("begin")
			and app.net.can_start() and not app.net.placement.active
		),
		"Same lobby and map, human seat vacant, clock and commands still idle"
	):
		return false
	return await start_at_quorum()


func start_at_quorum() -> bool:
	var chat = app.net.comms
	if not await expect(func(): return chat.unread == 1, "Unopened lobby chat shows the incoming message"):
		return false
	if not check(not chat.opened and chat._messages.size() == 1 and chat._messages[0].text == "Ready?" and chat._messages[0].seat == 1,
		"Guest message never takes focus"):
		return false
	await button("chat_open")
	if not check(chat.opened and not chat.unread and not has_button("chat_team"), "All-player room chat"):
		return false
	chat._field.text = "Да, начинаем!"
	await frame()
	await button("chat_send")
	if not check(chat._messages.size() == 2 and chat._field.text.is_empty() and has_button("begin"), "Answer from host, Start stays visible"):
		return false
	if not await expect(func(): return receipts.reviewer > 1, "Guest has reviewed the lobby"):
		return false
	controls_fit("host lobby")
	if not lobby_ok(2) or not check(
		not has_button("deploy_0"), "Lobby cannot reserve a capital"
	):
		return false
	await button("begin")
	return check(
		(
			app.net.preparing
			and chat._messages.is_empty() and not chat.opened and chat._editors.is_empty()
			and not app.running
			and app.game.s.t == 0
			and not has_button("begin")
			and not app.net.start_game()
			and not app.net.play(app.game.BUILD, app.game.capital(0), 1)
			and app.game.s.jobs.is_empty()
			and app.game.s.claims.is_empty()
		),
		"Clock and commands wait until the guest has loaded the huge world"
	)


func join_room() -> bool:
	if not await enter_lobby():
		return false
	if bots == 0:
		return true
	var until := Time.get_ticks_msec() + WAIT_MS
	while not receipts.host_waiting and Time.get_ticks_msec() < until:
		await process_frame
	if not check(
		(
			receipts.host_waiting and app.page == "lobby" and app.net.preparing
			and not app.running and app.game.s.t == 0 and not has_button("begin")
			and not app.net.play(app.game.BUILD, app.game.capital(app.me), 1)
		),
		"Guest still loading, commands blocked before leaving"
	):
		return false
	var ticket: int = app.net.load_id
	await key(KEY_ESCAPE)
	if not check(
		(
			app.page == "servers" and not app.running and not app.net.preparing
			and app.net.mode == app.net.SOLO and app.net.load_id != ticket
		),
		"Escape during map loading invalidates the old connection"
	):
		return false
	return await enter_lobby()


func enter_lobby() -> bool:
	if not server_list():
		return false
	await button("join_page")
	if not check(app.page == "join" and app.addr.visible and app.addr.has_focus(), "Address field focused"):
		return false
	# Reopening the address field retains the previously entered IP.
	if app.addr.text.is_empty():
		for i in LOOPBACK.length():
			for pressed in [true, false]:
				var event := InputEventKey.new()
				event.unicode = LOOPBACK.unicode_at(i)
				event.keycode = event.unicode
				event.physical_keycode = event.unicode
				event.pressed = pressed
				Input.parse_input_event(event)
			await process_frame
	await frame()
	if not check(app.addr.text == LOOPBACK, "Entered loopback address using keyboard events"):
		return false
	await button("join_now")
	if not await expect(func(): return app.net.humans == 2, "Connected to host"):
		return false
	controls_fit("guest lobby")
	await capture_frame("timing_guest")
	if not lobby_ok(2):
		return false
	if not check(not has_button("deploy_1") and not app.net.placement.active, "No guest pick before launch"):
		return false
	var chat = app.net.comms
	if not check(chat._messages.is_empty() and not chat.opened, "Join without earlier conversations"):
		return false
	await key(KEY_ENTER)
	if not check(chat.opened and chat._field.has_focus(), "Room shortcut opens input without a focused menu action"):
		return false
	chat._field.text = "Ready?"
	await key(KEY_ENTER)
	if not await expect(func(): return chat._messages.size() == 2, "Guest receives the host's reply"):
		return false
	if not check(chat._messages[0].text == "Да, начинаем!" and chat._messages[0].seat == 0, "Host identity and Unicode survive the round trip"):
		return false
	chat._field.text = "Unsent room draft"
	receipts.lobby_seen.rpc_id(1)
	return true


func send_report():
	var s = app.game.s
	receipts.report.rpc_id(
		1, app.me, app.game.map_data.to_wire(), s.land_rev, s.land.compress(FileAccess.COMPRESSION_ZSTD)
	)


func same_state(index: int) -> bool:
	if not await expect(func(): return receipts.reports.size() > index, "Received guest map report"):
		return false
	var data: Array = receipts.reports[index]
	return check(
		(
			data[0] == 1
			and data[1] == app.game.map_data.to_wire()
			and data[2] == app.game.s.land_rev
			and data[3].decompress(LAND_BYTES, FileAccess.COMPRESSION_ZSTD) == app.game.s.land
		),
		"Identical terrain, capitals, sites and 3,628,800 ownership bytes at revision %d" % data[2]
	)


func draw_border(home: Vector2) -> bool:
	var stroke := PackedVector2Array()
	for p in [Vector2(43, -10), Vector2(63, -10), Vector2(63, 10), Vector2(43, 10), Vector2(43, -10)]:
		# The mirrored guest shore can end immediately east of the castle.
		# Draw toward the centre of the board, where the land continues.
		stroke.append(app.sea.screen(home + Vector2(p.x if home.x < 3780 else -p.x, p.y)))
	var before: int = app.game.s.land.count(app.me + 1)
	await drag_path(stroke)
	if not check(
		not app.quote.is_empty() and app.quote.err.is_empty() and has_button("claim_ok"),
		"Guest previews a border"
	):
		return false
	await button("claim_ok")
	if not await expect(func(): return not app.game.s.claims.is_empty(), "Host accepted the guest outline"):
		return false
	if not await expect(func(): return app.game.s.claims.is_empty(), "Claim completed on the guest"):
		return false
	return check(app.game.s.land.count(app.me + 1) > before, "Guest territory grew")


func check_pins(home: Vector2) -> bool:
	var chat = app.net.comms
	var before: Vector2 = app.sea.focus
	var orders: int = app.game.s.jobs.size() + app.game.s.claims.size()
	if not check(chat.has_team() and app.game.s.teams, "Cooperative pin test"):
		return false
	if hosting:
		receipts.on_map.rpc_id(receipts.reviewer)
		if not await expect(func(): return not chat._messages.is_empty(), "Guest flagged a spot"):
			return false
		var msg: Dictionary = chat._messages.front()
		if not check(msg.has("pin") and msg.seat == 1 and app.sea.focus == before, "Incoming signal leaves camera alone"):
			return false
		var point := Vector2(msg.pin)
		check(point.distance_to(app.game.positions[app.game.capital(1)]) < 3., "Same point on huge map")
		await button(msg.action)
		check(app.sea.screen(point).distance_to(app.size * .5) < app.size.x * .22, "Follow the signal by choice")
		await capture_frame("host_ally_pin")
		await button("chat_open")
		await capture_frame("host_team")
		await button("chat_pin")
		if not check(chat.marking, "Team chat enters point selection"):
			return false
		await key(KEY_ESCAPE)
		if not check(chat.opened and not chat.marking, "Cancel without submitting"):
			return false
		await button("chat_pin")
		await button("chat_guard")
		var path := PackedVector2Array([app.sea.screen(point), app.sea.screen(point) + Vector2(47, 0)])
		await drag_path(path)
		if not check(chat.marking and not app.quote and not app.sketching and app.march.source < 0,
			"Shift drag while aiming pans without a march or a claim"):
			return false
		if not check(chat.marking and chat.mark_kind == "guard", "Request defence on the next tap"):
			return false
		await capture_frame("host_aim")
		var tap: Vector2 = root.get_final_transform() * app.get_global_transform_with_canvas() * app.sea.screen(point)
		for down in [true, false]:
			var event := InputEventScreenTouch.new()
			event.position = tap
			event.pressed = down
			Input.parse_input_event(event)
			await frame()
		return check(not chat.opened and chat._messages[0].seat == 0 and chat._messages[0].has("pin") and
			app.selected < 0 and app.game.s.jobs.size() + app.game.s.claims.size() == orders, "Reply over a town without an order")
	if not await expect(func(): return receipts.ready_for_pin, "Host is on the map"):
		return false
	var motion := InputEventMouseMotion.new()
	motion.position = root.get_final_transform() * app.get_global_transform_with_canvas() * app.sea.screen(home)
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await frame()
	await key(KEY_H)
	if not await expect(func(): return chat._messages.size() == 2, "Both players see the reply"):
		return false
	await capture_frame("guest_reply")
	return check(chat._messages[0].get("kind") == "guard" and chat._messages[0].get("site") == app.game.capital(1)
		and chat._messages[0].seat == 0 and app.sea.focus == before,
		"Defence request for my capital, no unwanted camera move")


func inspect_match() -> bool:
	if not await expect(func(): return app.page == "" and app.running, "Started through the host button"):
		return false
	var chat = app.net.comms
	if not check(chat._messages.is_empty() and not chat.unread and not chat.opened and chat._editors.is_empty(),
		"Neither messages nor drafts cross the start barrier"):
		return false
	if hosting and not check(not chat._route(1, chat.ROOM, "Late"), "Reject delayed lobby message"):
		return false
	var game = app.game
	if not check(game.draw_interval == (150 if bots else 90) and game.peace_until == (120 if bots else 50)
			and game.planner.gentle == (bots > 0) and game.s.next == game.FIRST,
			"Both players enter with the lobby's clock and first hand"):
		return false
	var capital: int = game.capital(app.me)
	var home: Vector2 = game.map_data.sites[capital]
	var position: Vector2 = app.sea.screen(home)
	if not check(
		(
			game.seats == 2 + bots
			and game.map_data.kind == "wall"
			and game.map_data.scale == 9
			and game.map_data.sites.size() == 541
			and game.s.land.size() == LAND_BYTES
			and app.sea.map_data == game.map_data
			and game.s.who[capital] == app.me
			and (home / Vector2(7560, 4320)).is_equal_approx(app.net.deployment.points[app.me])
			and capital in app.sea.visible_sites
			and (bots != 0 or game.map_data.sites[game.capital(1 - app.me)] == Vector2(7560 - home.x, home.y))
			and app.me == (0 if hosting else 1)
			and not app.addr.visible
			and Rect2(Vector2.ZERO, app.size).grow(-16).has_point(position)
			and app.hit(position) == ""
		),
		"Seat %d: own capital %d visible at %s before moving camera" % [app.me, capital, position]
	):
		return false
	check(not has_button("pause") and not has_button("speed"), "Online clock controls unavailable")
	await button("home")
	check(app.selected == capital, "Home button opens the player's capital")
	await button("close")
	if bots > 0 and not await check_pins(home):
		return false
	if hosting:
		if not await same_state(0):
			return false
		if not await same_state(1):
			return false
		receipts.accepted.rpc_id(receipts.reviewer)
		if not await expect(func(): return app.net.humans == 1, "Guest left through the menu"):
			return false
		check(
			app.running and app.net.bot_count == bots + 1 and 1 in app.net.bots(), "Bot took the guest seat"
		)
	else:
		send_report()
		if not await draw_border(home):
			return false
		send_report()
		if not await expect(func(): return receipts.matched, "Host confirmed identical map and borders"):
			return false
	return true


func leave_match():
	await button("menu")
	check(app.page == "pause" and not app.paused, "Opening the online menu keeps time running")
	await button("leave")
	check(app.page == "leave", "Leave requires confirmation")
	await button("home")
	if not check(
		(
			app.page == "title"
			and not app.running
			and app.net.mode == 0
			and app.me == 0
			and app.net.player_limit == 0
			and app.net.humans == 1
			and not app.addr.visible
		),
		"Returned to title with no active session"
	):
		return
	await button("online")
	if not server_list():
		return
	await button("esc")
	await button("settings")
	check(app.page == "settings" and language_matches(locale, not hosting), "Language retained after leaving")
	await button("esc")
	check(app.page == "title", "Title responds after the match")


func run():
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args[0] not in ["host", "client"] or args[1] not in ["0", "3"]:
		printerr("Expected -- host|client 0|3 --silent")
		quit(1)
		return
	hosting = args[0] == "host"
	bots = int(args[1])
	locale = "ru" if hosting else "en"
	var scene := load("res://main.tscn") as PackedScene
	var main := load("res://main.gd") as Script
	if not scene or not main or not main.can_instantiate():
		printerr("FAIL could not load the playable scene")
		quit(1)
		return
	if not isolate_profile():
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	var viewport := Vector2i(960, 540) if "--small" in args else Vector2i(1440, 840)
	root.size = viewport
	receipts.name = "LobbyReceipts"
	root.add_child(receipts)
	app = scene.instantiate()
	root.add_child(app)
	await frame()
	if "--shots" in args and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().get_size() == viewport, "Actual lobby viewport")
	if not check(
		(
			app.page == "title"
			and ProjectSettings.globalize_path(app.PREFS) == profile.path_join("interface.cfg")
		),
		"Started in an isolated profile"
	):
		return finish()
	# Never contact the directory configured by the developer or a release build.
	app.directory.configure("")
	if not hosting:
		await button("settings")
		await button("language")
		await button("esc")
	if not check(language_matches(locale, not hosting), "Active locale: " + locale):
		return finish()
	await button("online")
	if not server_list():
		return finish()
	controls_fit("server browser")
	var ready = await create_room() if hosting else await join_room()
	if ready and await inspect_match():
		await leave_match()
	if not failed:
		print("PASS lobby %s, 2 players + %d bots" % [args[0], bots])
	finish()
