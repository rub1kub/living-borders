extends SceneTree
## godot --headless --path prototype --script ../tools/steam_check.gd -- --silent
## No Steam singleton, sockets, saved preferences, invites or external calls.
const Bridge = preload("res://steam_bridge.gd")
const APP_ID := 123456789
const CODE := "AZ17BC29"
const COMMAND := "--tide-room=AZ17BC29"
const SIGNALS := ["persona_state_change", "join_game_requested", "new_launch_url_parameters"]
var checks := 0
var failed := 0


class BasicAPI extends RefCounted:
	var starts := []
	var stops := 0
	var ticks := 0
	var response: Variant = {"status": 0}
	var game := APP_ID
	var online := true
	var name := "  Бри\u200bг\n  "

	func steamInitEx(id, restart):
		starts.append([id, restart])
		return response

	func getAppID():
		return game

	func loggedOn():
		return online

	func getPersonaName():
		return name

	func run_callbacks():
		ticks += 1

	func steamShutdown():
		stops += 1


class FakeAPI extends BasicAPI:
	signal persona_state_change(user, flags)
	signal join_game_requested(user, command)
	signal new_launch_url_parameters

	var overlay := true
	var command := ""
	var dialogs := []
	var statuses := []
	var cleared := 0

	func getLaunchCommandLine():
		return command

	func isOverlayEnabled():
		return overlay

	func activateGameOverlayInviteDialogConnectString(value):
		dialogs.append(value)

	func setRichPresence(key, value):
		statuses.append([key, value])

	func clearRichPresence():
		cleared += 1


# Keep all production entry points disconnected even without --silent.
class LocalBridge extends "res://steam_bridge.gd":
	func setup():
		pass


class LocalDirectory extends "res://directory.gd":
	var attempts := []

	func setup():
		configure("")

	func _request(command: Dictionary):
		attempts.append(command)

	func join(_app, value: String):
		attempts.append(value)


class Screen extends "res://main.gd":
	func load_options():
		options.nickname = "Тихая бухта"
		apply_options()

	func set_option(key, value):
		options[key] = value
		apply_options()

	func configure_presence():
		pass

	func set_audio():
		pass


func _initialize():
	run.call_deferred()


func check(ok: bool, label: String):
	checks += 1
	if not ok:
		printerr("FAIL Steam: ", label)
		failed += 1


func startup():
	var bridge := Bridge.new()
	var api := FakeAPI.new()
	check(not bridge.ready and bridge.nickname() == "" and not bridge.can_invite(), "disabled")
	check(not bridge.invite(CODE) and bridge.pending == "", "no invitation without Steam")
	check(not bridge.start(null, APP_ID) and not bridge.start(RefCounted.new(), APP_ID), "missing API")
	for id in [-1, 0, 4294967296]:
		check(not bridge.start(api, id), "invalid App ID")
	bridge.update(null, 1.)
	bridge.stop()
	check(api.starts.is_empty() and api.stops == 0, "no init/shutdown without a valid ID")
	for state in [null, true, {}, {"status": 1}]:
		api.response = state
		check(not bridge.start(api, APP_ID) and not bridge.ready, "failed initialization")
	api.response = {"status": 0}
	api.game += 1
	check(not bridge.start(api, APP_ID) and api.stops == 1, "different game is shut down")
	check(api.join_game_requested.get_connections().is_empty(), "failed init leaves no listeners")
	var basic := BasicAPI.new()
	check(bridge.start(basic, APP_ID), "optional methods and signals may be absent")
	check(bridge.nickname() == "Бриг" and not bridge.can_invite(), "profile without overlay")
	basic.name = "a".repeat(42)
	check(bridge.nickname() == "a".repeat(16), "limit nickname length")
	bridge.stop()
	bridge.stop()
	check(basic.stops == 1, "idempotent shutdown")


func signals_owned(api, bridge, expected: int):
	for key in SIGNALS:
		var calls := 0
		for connection in api.get_signal_connection_list(key):
			if connection.callable.get_object() == bridge:
				calls += 1
		check(calls == expected, "connection count " + key)


func profile(a, api):
	check(a.nickname == "Тихая бухта" and not a.options.steam_name, "no implicit Steam identity")
	a.menu.handle("profile")
	a.menu.handle("steam_name")
	check(a.profile.field.text == "Бриг", "preview clean display name")
	a.menu.handle("esc")
	check(a.page == "title" and a.nickname == "Тихая бухта" and not a.options.steam_name, "cancel")
	a.menu.handle("profile")
	a.menu.handle("steam_name")
	a.menu.handle("profile_save")
	check(a.options.steam_name and a.nickname == "Бриг", "explicit opt-in")
	check(a.options.nickname == "Тихая бухта", "local fallback retained")
	a.page = ""
	a.running = true
	api.name = "Меридиан"
	api.persona_state_change.emit(5, 1)
	a.steam.update(a, .05)
	check(a.nickname == "Бриг", "name is stable in a match")
	a.running = false
	a.open_menu("title")
	a.steam.update(a, .05)
	check(a.nickname == "Меридиан", "profile refresh on return")
	api.online = false
	a.apply_options()
	check(a.steam.nickname() == "" and a.nickname == "Тихая бухта", "offline local fallback")
	check(not a.steam.can_invite() and not a.steam.invite(CODE) and api.dialogs.is_empty(), "offline overlay")
	api.online = true
	a.apply_options()
	a.menu.handle("profile")
	a.menu.handle("steam_name")
	a.menu.handle("profile_save")
	check(not a.options.steam_name and a.nickname == "Тихая бухта", "unlink restores local name")
	api.name = "Риф"
	api.persona_state_change.emit(5, 1)
	a.steam.update(a, .05)
	check(a.nickname == "Тихая бухта", "unlinked identity is private")


func activity(a, api):
	a.directory.code = CODE
	a.steam.update(a, .01)
	check(api.ticks == 0 and api.statuses.is_empty(), "throttle callbacks")
	a.steam.update(a, .04)
	a.steam.update(a, .04)
	check(api.ticks == 2 and api.statuses.size() == 1, "pump without duplicate status")
	a.page = "lobby"
	a.steam.update(a, .04)
	a.page = ""
	a.running = true
	a.steam.update(a, .04)
	check(api.statuses == [
		["status", a.L.t("menu.main_menu")],
		["status", a.L.t("menu.lobby")],
		["status", a.L.t("profile.in_game")]
	], "only public translated activity, no names or IDs")
	a.running = false
	a.page = "title"


func frame(a):
	a.queue_redraw()
	await process_frame
	await process_frame


func invitations(a, api):
	var bridge = a.steam
	check(bridge.pending == CODE and a.page == "title", "launch command waits for user")
	check(Bridge.code_from(COMMAND) == CODE, "exact room code")
	for bad in ["", "AB12", "ABCDEFGHI", "abcd1234", "ABC-1234", "ABСD1234", "ABCD 123", "ABCD123\n"]:
		check(not bridge.invite(bad), "reject invalid outgoing room ID")
		api.join_game_requested.emit(5, "--tide-room=" + bad)
		check(bridge.pending == CODE, "malformed invite cannot replace a valid one")
	for bad in [CODE, "127.0.0.1", "https://example.invalid", COMMAND + " --other", " " + COMMAND]:
		api.join_game_requested.emit(5, bad)
		check(not Bridge.code_from(bad) and bridge.pending == CODE, "reject unrelated launch text")
	api.overlay = false
	check(not bridge.can_invite() and not bridge.invite(CODE), "requires enabled overlay")
	api.overlay = true
	check(api.dialogs.is_empty() and bridge.can_invite(), "no unsolicited dialog")
	check(bridge.invite(CODE) and api.dialogs == [COMMAND], "one explicit invitation dialog")
	await frame(a)
	check(not a.buttons.any(func(b): return b[1] == "steam_join"), "hidden without directory")
	a.directory.configured = true
	a.page = ""
	a.running = true
	api.join_game_requested.emit(8, "--tide-room=22223333")
	bridge.update(a, .05)
	check(a.running and a.page == "" and bridge.pending == "22223333", "no match interruption")
	api.command = "--tide-room=ABCD4027"
	api.new_launch_url_parameters.emit()
	check(bridge.pending == "ABCD4027" and a.directory.attempts.is_empty(), "defer latest invitation")
	a.running = false
	a.open_menu("title")
	await frame(a)
	check(a.buttons.any(func(b): return b[1] == "steam_join"), "join offer visible at title")
	a.menu.handle("steam_join")
	check(a.page == "join" and not bridge.pending and a.addr.text == "ABCD4027", "prefill and consume")
	check(a.directory.attempts.is_empty() and a.net.mode == a.net.SOLO, "no automatic transition to network")
	a.menu.handle("join_now")
	check(a.directory.attempts == ["ABCD4027"], "only user confirmation requests join")


func run():
	startup()
	var a := Screen.new()
	a.steam = LocalBridge.new()
	a.directory = LocalDirectory.new()
	a.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(a)
	a.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bridge = a.steam
	var api := FakeAPI.new()
	var other := []
	api.join_game_requested.connect(func(_who, value): other.append(value))
	api.command = COMMAND
	check(bridge.start(api, APP_ID) and not bridge.start(api, APP_ID), "initialize once")
	check(api.starts == [[APP_ID, false]], "only the requested App ID without restart")
	signals_owned(api, bridge, 1)
	activity(a, api)
	profile(a, api)
	await invitations(a, api)
	bridge.update(a, .02)
	api.persona_state_change.emit(5, 1)
	bridge.stop()
	signals_owned(api, bridge, 0)
	other.clear()
	api.join_game_requested.emit(5, COMMAND)
	check(other == [COMMAND] and not bridge.pending, "preserve other listeners while disconnected")
	check(api.stops == 1 and api.cleared == 1 and not bridge.ready and bridge.api == null, "release API")
	api.command = ""
	check(bridge.start(api, APP_ID) and not bridge.pending, "fresh session")
	signals_owned(api, bridge, 1)
	var ticks := api.ticks
	a.open_menu("title")
	a.options.steam_name = true
	bridge.update(a, .02)
	check(api.ticks == ticks, "no callback time carried across sessions")
	bridge.update(a, .05)
	check(a.nickname == "Тихая бухта", "no stale profile event")
	api.join_game_requested.emit(5, COMMAND)
	a.queue_free()
	await process_frame
	check(not bridge.ready and not bridge.pending and api.stops == 2 and api.cleared == 2, "application exit")
	signals_owned(api, bridge, 0)
	print("Steam mock: %d checks, %d failed" % [checks, failed])
	quit(int(failed > 0))
