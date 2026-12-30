extends Node
## Test-only autoload in a disposable copy of the release. See check_export.ps1.
## The template ignores --script. Keep the original main scene and embedded PCK.
## -- --silent host|guest [--coop] [--placement] [--custom-rules] (two human seats, optionally against 14 bots).
## --relay uses the configured service and a private room. Set TIDE_ROOM_CODE
## for the guest only. Plain loopback explicitly disables directory lookups.
const LOOPBACK := "127.0.0.1"
const TIMEOUT_MS := 90000
var app
var host := false
var coop := false
var placement := false
var custom_rules := false
var relay := false
var began := 0
var states := PackedStringArray()
var guest_states := PackedStringArray()
var matched := false


func _ready():
	began = Time.get_ticks_msec()
	var args := OS.get_cmdline_user_args()
	if (
		DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy"
		or not OS.has_feature("template") or not OS.has_feature("release")
		or "--silent" not in args or (("host" in args) == ("guest" in args))
	):
		return failed("use a headless release, Dummy audio and -- --silent host|guest [--coop]")
	if not OS.get_user_data_dir().begins_with(OS.get_executable_path().get_base_dir() + "/"):
		return failed("profile must be inside the temporary copy")
	host = "host" in args
	coop = "--coop" in args
	placement = "--placement" in args
	custom_rules = "--custom-rules" in args
	relay = "--relay" in args
	var version: String = ProjectSettings.get_setting("application/config/version", "")
	states.append(version.get_slice(".", 0) + "." + version.get_slice(".", 1) if "--mixed-patch" in args else version)
	print("BOOT export ", OS.get_name(), " ", Engine.get_architecture_name(), " ", version,
		" ", "coop" if coop else "duel")
	await get_tree().process_frame
	app = get_tree().current_scene
	if not app or app.scene_file_path != "res://main.tscn" or not app.muted or app.net.PORT != 28741:
		return failed("main scene, silent mode or port")
	if relay:
		if not app.get("directory") or not app.directory.configured:
			return failed("relay not configured")
	elif app.get("directory") != null:
		app.directory.configure("")
	run()


func failed(label: String):
	printerr("FAIL export ", label)
	get_tree().quit(1)


func wait_for(condition: Callable) -> bool:
	while not condition.call():
		if not app.is_processing() and app.net.mode == app.net.SOLO:
			return false  # A failed handshake or a lost server cannot recover mid-test.
		if Time.get_ticks_msec() - began > TIMEOUT_MS:
			return false
		await get_tree().process_frame
	return true


func fingerprint():
	var g = app.game
	var residents := 0
	for i in g.s.who.size():
		if g.s.who[i] >= 0 and i != g.BEACON:
			residents += g.s.villages[i].n
	var line := "STATE %d %d %d %d %d %d" % [
		g.s.t, hash(g.map_data.tiles), hash(g.s.land), hash(g.s.who), hash(g.positions), residents
	]
	states.append(line)
	print(line)


# The test node exchanges observations only. All commands go through the game.
@rpc("any_peer", "call_remote", "reliable")
func report(values: PackedStringArray):
	if host and multiplayer.get_remote_sender_id() > 1:
		guest_states = values


@rpc("authority", "call_remote", "reliable")
func accepted():
	matched = true


func colony() -> Vector2:
	var g = app.game
	var home: Vector2 = g.positions[g.capital(app.me)]
	for d in [97., 125., 155., 205.]:
		for n in 16:
			var pos: Vector2 = home + d * Vector2.from_angle(n * TAU / 16.)
			if not g.plot(app.me, pos).err:
				return pos
	return Vector2.INF


func frame():
	app.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame


func click_button(key: String) -> bool:
	await frame()
	var point := Vector2.INF
	for entry in app.buttons:
		if entry[1] == key and app.hit(entry[0].get_center()) == key:
			point = entry[0].get_center()
			break
	if not point.is_finite():
		failed("missing action " + key + " on " + app.page)
		return false
	await click_point(point)
	return true


func click_point(point: Vector2):
	var where = get_tree().root.get_final_transform() * app.get_global_transform_with_canvas() * point
	var motion := InputEventMouseMotion.new()
	motion.position = where
	motion.global_position = where
	Input.parse_input_event(motion)
	await frame()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = where
		event.global_position = where
		event.pressed = down
		event.button_index = MOUSE_BUTTON_LEFT
		Input.parse_input_event(event)
		await frame()


# Pick a real cell near each of the two balanced starts, on the same terrain.
# Both copies calculate the pair before considering the other player's pick.
func starting_pair(g, phase) -> PackedVector2Array:
	var grid = g.frontier.grid
	var anchors := PackedVector2Array()
	for seat in g.seats:
		anchors.append(grid.center(grid.index_of(g.map_data.sites[g.capital(seat)])))
	for direction in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		for offset in [12, 9, 6, 3]:
			var pair := PackedVector2Array()
			for seat in 2:
				var home := anchors[seat]
				var target: Vector2 = home + direction * offset
				var others := anchors.duplicate()
				others.remove_at(seat)
				if grid.site(grid.index_of(target)) != grid.site(grid.index_of(home)) or phase.reason(g, target, others):
					break
				pair.append(target)
			if pair.size() == 2:
				return pair
	return PackedVector2Array()


func choose_capitals() -> bool:
	var g = app.game
	var phase = app.net.get("placement")
	if phase == null or not phase.active or g.s.t != 0 or not g.s.plots.is_empty():
		failed("missing placement before the first tick")
		return false
	var pair := starting_pair(g, phase)
	if pair.size() != 2:
		failed("no equivalent free cells near both starts")
		return false
	# Requiring the guest to see the first reservation rules out an automatic
	# timeout passing the test. The host waits for the guest's real click.
	if not host:
		if not await wait_for(func(): return not phase.active or phase.homes[0] != phase.NONE):
			failed("host reservation did not arrive")
			return false
		if not phase.active or phase.homes[0] != pair[0] or g.s.t != 0:
			failed("wrong host reservation or clock advanced")
			return false
	var target := pair[app.me]
	app.zoom_to(target)
	await frame()
	var point: Vector2 = app.sea.screen(target)
	if app.hit(point) != "" or not Rect2(Vector2.ZERO, app.size).has_point(point):
		failed("capital cell is covered")
		return false
	await click_point(point)
	if phase.candidate != target or not g.s.plots.is_empty():
		failed("free capital preview")
		return false
	if not await click_button("place_confirm"):
		return false
	if not await wait_for(func(): return not phase.active):
		failed("capital confirmation")
		return false
	if g.s.t != 0 or g.s.plots.size() != g.seats:
		failed("initial plots and clock")
		return false
	var grid = g.frontier.grid
	for seat in g.seats:
		var town: int = g.capital(seat)
		var cell: int = grid.index_of(g.positions[town])
		if not g.s.plots.has(town) or grid.site(cell) < 0 or g.s.land[cell] != seat + 1:
			failed("unowned capital for seat " + str(seat))
			return false
		if seat < 2 and g.positions[town] != pair[seat]:
			failed("confirmed cell was replaced")
			return false
	print("PASS placement ", g.seats, " capitals, two free picks at tick 0")
	return true


func advance_to(tick: int) -> bool:
	var g = app.game
	if host:
		while g.s.t < tick:
			g.tick(app.net.bots())
		app.net.sync()
	if not await wait_for(func(): return g.s.t == tick):
		failed("advance to " + str(tick))
		return false
	fingerprint()
	return true


# Two real keyboard signals, including the reply from a different OS.
# No tactical signal may move its recipient's camera or start a march.
func team_signals() -> bool:
	var chat = app.net.comms
	var g = app.game
	var jobs: int = g.s.jobs.size()
	for sender in [0, 1]:
		var site: int = g.capital(0 if sender == 0 else 2)
		var kind := "guard" if sender == 0 else "attack"
		if app.me == sender:
			if not await wait_for(func(): return Time.get_ticks_msec() >= chat._send_after):
				return false
			app.zoom_to(g.positions[site])
			await frame()
			var motion := InputEventMouseMotion.new()
			motion.position = get_tree().root.get_final_transform() * app.get_global_transform_with_canvas() * app.sea.screen(g.positions[site])
			motion.global_position = motion.position
			Input.parse_input_event(motion)
			await frame()
			for pressed in [true, false]:
				var e := InputEventKey.new()
				e.keycode = KEY_H
				e.physical_keycode = KEY_H
				e.shift_pressed = sender == 0
				e.ctrl_pressed = sender == 1
				e.pressed = pressed
				Input.parse_input_event(e)
		var camera: Vector2 = app.sea.focus
		if not await wait_for(func(): return chat._messages.size() >= sender + 2):
			return false
		var message: Dictionary = chat._messages[chat._messages.size() - sender - 2]
		if (message.get("site") != site or message.get("kind") != kind or message.seat != sender
				or not message.team or app.sea.focus != camera or g.s.jobs.size() != jobs):
			return false
	print("PASS team signals and stationary camera")
	return true


# Exercise a paid guest order in the shipped UI. Both peers see the finished
# building, but the guest must never receive the host's order book.
func production() -> bool:
	var g = app.game
	if not await advance_to(75):
		return false
	var plant: int = g.Works.BATTERY
	if not host:
		var point: Vector2 = g.Works.suggest(g, 1, g.capital(1), plant)
		if not point.is_finite() or not app.net.play_work(plant, point):
			failed("cannot commission bastion")
			return false
	elif not await wait_for(func(): return g.s.works.any(func(b): return b.f == 1 and b.kind == plant)):
		failed("guest building did not reach the host")
		return false
	if not await advance_to(105):
		return false
	if custom_rules:
		if g.s.deal != 2 or g.s.next != 165 or g.s.f[1].hand.size() != 3 or g.can_declare(1, 0):
			failed("expected the second hand before the opening peace expires")
			return false
		print("PASS custom rules at 105s")
	var line: int = g.Muster.ARTILLERY
	var gold: int = g.s.f[1].gold
	var wood: int = g.s.f[1].w
	var stored: int = g.s.f[1].artillery
	if not host:
		if g.s.f[0].has("production") or g.s.f[0].has("artillery"):
			failed("host production leaked")
			return false
		for key in ["army", "army_produce", "muster_line_1", "muster_add_1"]:
			if not await click_button(key):
				return false
	elif not await wait_for(func(): return g.s.f[1].production[line].quantity == 1):
		failed("guest production not queued")
		return false
	if host:
		var p: Dictionary = g.s.f[1]
		if p.gold != gold - g.Muster.GOLD[line] or p.w != wood - g.Muster.WOOD[line] or p.production[line].end != 123:
			failed("wrong production time or price")
			return false
	if not await advance_to(123):
		return false
	var player: Dictionary = g.s.f[1]
	if player.artillery != stored + 1 or player.production[line].quantity or player.production[line].get("finished") != 123:
		failed("order did not arrive on time")
		return false
	states.append("Guest order %d %d %d" % [player.artillery, player.gold, player.w])
	return true


func run():
	var link = app.net
	var bots := 14 if coop else 0
	get_tree().root.size = Vector2i(1440, 840)
	if not await click_button("online"):
		return
	if relay and not await wait_for(func(): return app.directory.connected and not app.directory.busy):
		return failed("catalog did not open")
	if host:
		if not await click_button("server_create"):
			return
		app.profile.field.text = "Мая"
		if app.page != "network" or app.room.get("bind_ip") == null:
			return failed("lobby setup")
		if relay:
			if not await click_button("private"):
				return
			if not app.directory.online or app.directory.public_room:
				return failed("expected a private relay room")
		else:
			app.room.bind_ip = LOOPBACK
		if not await click_button("world_size_9"):
			return
		for i in absi(bots - app.room.bots):
			if not await click_button("bots_more" if app.room.bots < bots else "bots_less"):
				return
		if not await click_button("team_2" if coop else "team_0"):
			return
		if custom_rules:
			var keys := ["match_rules", "match_draw_60", "match_peace_120"]
			if coop:
				keys.append("match_easy")
			for key in keys:
				if not await click_button(key):
					return
		app.room.beacon = false
		if (not relay and app.room.bind_ip != LOOPBACK) or app.room.players != 2 or app.room.bots != bots:
			return failed("loopback or player count")
		if not await click_button("host"):
			return
		if not await wait_for(func(): return app.page not in ["loading", "connecting"]):
			return failed("world generation")
		if app.page != "lobby" or (not relay and link.local_ip != LOOPBACK):
			return failed("host lobby " + link.status)
		# Headless mode skips clipboard access. Check the on-screen code instead.
		if not await click_button("invite"):
			return
		if relay:
			var code: String = app.directory.invitation(app)
			if code.length() != 9 or code[4] != "-" or app.directory.normalized(code) != app.directory.code:
				return failed("invite format")
	else:
		var address := LOOPBACK
		if relay:
			var room_id: String = app.directory.normalized(OS.get_environment("TIDE_ROOM_CODE"))
			if room_id.is_empty():
				return failed("provide the private test room in TIDE_ROOM_CODE")
			address = (room_id.left(4) + "-" + room_id.right(4)).to_lower()
		if not await click_button("join_page"):
			return
		app.profile.field.text = "River"
		app.addr.text = address
		if not await click_button("join_now"):
			return
		if not await wait_for(func(): return app.page == "lobby"):
			return failed("join")
	# The guest can see the lobby shell before the first roster arrives.
	# Freeze the game clock, but let the network finish the handshake.
	app.set_process(false)
	if custom_rules and not host and not await wait_for(func(): return link.player_limit > 0):
		return failed("custom lobby handshake")
	if custom_rules and link.deployment.schedule != {"draw": 60, "peace": 120, "easy": coop}:
		return failed("custom schedule in lobby")
	# Advance the real host manually so neither window can miss a checkpoint.
	if host:
		print("READY export", " " + app.directory.code if relay else "")
		if not await wait_for(func(): return link.humans == 2):
			return failed("guest arrival")
		if not await click_button("begin"):
			return
	if not await wait_for(func(): return app.running):
		return failed("running")
	if placement and not await choose_capitals():
		return
	var g = app.game
	if (
		g.s.t != 0 or g.seats != 2 + bots or g.positions.size() != 541 or g.s.beacon
		or g.s.team_mode != (g.COOP if coop else g.FREE_FOR_ALL) or g.allied(0, 1) != coop
		or link.humans != 2 or link.bot_count != bots or app.me != (0 if host else 1)
	):
		return failed("world and teams")
	if custom_rules and (g.peace_until != 120 or g.draw_interval != 60 or g.planner.gentle != coop):
		return failed("custom schedule after placement")
	if g.country(0) != "Мая" or g.country(1) != "River":
		return failed("nicknames")
	if host:
		# The lobby randomizes the game independently of the map. Reproduce
		# Game._init(seed, world)'s opening rolls before the first real tick.
		g.rng.seed = 12071
		for seat in g.seats:
			g.timers[seat] = g.rng.randi_range(6, 12)
	var first: int = g.s.next # The host supplies the draw schedule, including in mixed-patch matches.
	fingerprint()
	# Toggle the real starting setting. GUARD defaults changed after 0.5.
	var guard: bool = not g.s.f[1].guard
	if not host:
		var point := colony()
		if not point.is_finite() or not link.play(g.GUARD, 0, int(guard)) or not link.play_found(point):
			return failed("orders")
		link.comms._open(app)
		link.comms._submit("North")
		link.comms.close()
	else:
		var plots_after_order: int = g.seats + 1 if placement else 1
		if not await wait_for(func():
			return g.s.f[1].guard == guard and g.s.plots.size() == plots_after_order and link.comms._messages.size() == 1
		):
			return failed("authoritative orders and chat")
		for k in first:
			g.tick(link.bots())
		link.sync()
	if not await wait_for(func(): return g.s.t == first):
		return failed("first draw")
	fingerprint()
	if link.comms._messages.size() != 1:
		return failed("chat delivery")
	var msg = link.comms._messages[0]
	if msg.text != "North" or msg.team != coop or msg.seat != 1:
		return failed("chat routing")
	if g.count(1) != 2 or g.s.f[1].guard != guard:
		return failed("charter or guard")
	var me: Dictionary = g.s.f[1]
	if me.hand.size() != 3 or (host and g.s.f[0].hand.size() != 3):
		return failed("first hand")
	var card: int = me.hand[0]
	if not host:
		if not g.s.f[0].hand.is_empty() or not link.play(g.PICK, card, me.draft):
			return failed("private draft")
	else:
		if not await wait_for(func(): return g.s.f[1].last == card):
			return failed("guest choice")
		for k in 15:
			g.tick(link.bots())
		link.sync()
	if not await wait_for(func(): return g.s.t == first + 15):
		return failed("delivery after draw")
	fingerprint()
	if g.s.f[1].last != card or g.s.f[1].cards[card] != 1 or not g.s.f[1].hand.is_empty():
		return failed("chosen card")
	if not host:
		if not link.play(g.PIN, card):
			return failed("pin")
		if not await wait_for(func(): return g.s.f[1].pin == card):
			return failed("pin receipt")
	elif not await wait_for(func(): return g.s.f[1].pin == card):
		return failed("host did not receive pin")
	if coop and app.hotkeys.bindings.has("chat_guard") and "--mixed-patch" not in OS.get_cmdline_user_args():
		if not await team_signals():
			return failed("team signal exchange")
	if not await production():
		return
	# Older hosts do not publish declarations, and their guests cannot
	# produce that action. Only a same-patch duel tests the new contract.
	if not coop and g.s.has("wars") and "--mixed-patch" not in OS.get_cmdline_user_args():
		var land: PackedByteArray = g.s.land.duplicate()
		if not host:
			app.look_at_site(g.capital(0))
			if not await click_button("declare_0"):
				return
			if g.s.wars or app.war_prompt != 0:
				return failed("war must be confirmed")
			if not await click_button("declare_0"):
				return
		if not await wait_for(func(): return g.at_war(1, 0)):
			return failed("missing declaration")
		if g.s.land != land or g.s.wars[g.edge(0, 1)] != [1, 0, g.s.t]:
			return failed("declaration changed territory or sender")
		states.append("WAR %s" % str(g.s.wars[g.edge(0, 1)]))
		print("PASS declared war without a land transfer")
	if not host:
		report.rpc_id(1, states)
		if not await wait_for(func(): return matched):
			return failed("host did not confirm checkpoints")
	else:
		if not await wait_for(func(): return not guest_states.is_empty()):
			return failed("guest did not report checkpoints")
		if guest_states != states:
			return failed("version or checkpoint mismatch, guest " + str(guest_states))
		accepted.rpc()
		if not await wait_for(func(): return link.humans == 1):
			return failed("guest departure")
	print("PASS export ", "host" if host else "guest", " ", OS.get_name())
	link.leave()
	get_tree().quit()
