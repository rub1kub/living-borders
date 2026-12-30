extends RefCounted
## GodotSteam is an optional dependency. Profile data stays local unless
## the player chooses the Steam name and then joins a room.
const Game = preload("res://game.gd")
const PREFIX := "--tide-room="
var api: Object
var ready := false
var pending := ""
var _app_id := 0
var _status := ""
var _callbacks := 0.
var _persona_dirty := false


func setup():
	if OS.get_name() not in ["Windows", "Linux", "macOS"] or "--silent" in OS.get_cmdline_user_args():
		return
	var value := OS.get_environment("TIDE_STEAM_APP_ID")
	if value.is_empty():
		value = str(ProjectSettings.get_setting("tide/steam/application_id", 0))
	if not value.is_valid_int() or not Engine.has_singleton("Steam"):
		return
	start(Engine.get_singleton("Steam"), int(value))
	if ready:
		for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
			_invitation(0, arg)


func start(plugin: Object, app_id: int) -> bool:
	if ready or not plugin or app_id <= 0 or app_id > 4294967295:
		return false
	for key in ["steamInitEx", "run_callbacks", "steamShutdown", "getAppID", "getPersonaName", "loggedOn"]:
		if not plugin.has_method(key):
			return false
	var state = plugin.call("steamInitEx", app_id, false)
	if not state is Dictionary or state.get("status", -1) != 0:
		return false
	if int(plugin.call("getAppID")) != app_id:
		plugin.call("steamShutdown")
		return false
	_app_id = app_id
	api = plugin
	ready = true
	if api.has_signal("persona_state_change"):
		api.connect("persona_state_change", _persona_changed)
	if api.has_signal("join_game_requested"):
		api.connect("join_game_requested", _invitation)
	if api.has_signal("new_launch_url_parameters"):
		api.connect("new_launch_url_parameters", _launch)
	_launch()
	return true


func nickname() -> String:
	if not ready or not api.call("loggedOn"):
		return ""
	return Game.clean_name(str(api.call("getPersonaName")))


func _persona_changed(_user, _flags):
	_persona_dirty = true


func _launch():
	if ready and api.has_method("getLaunchCommandLine"):
		_invitation(0, str(api.call("getLaunchCommandLine")))


static func code_from(value: String) -> String:
	# No general command-line parsing and no IP addresses or external URLs.
	if not value.begins_with(PREFIX) or value.length() != PREFIX.length() + 8:
		return ""
	var room := value.trim_prefix(PREFIX)
	for c in room:
		if c not in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789":
			return ""
	return room


func _invitation(_sender, command: String):
	var code := code_from(command)
	if ready and code:
		pending = code


func can_invite() -> bool:
	return (ready and api.call("loggedOn") and api.has_method("isOverlayEnabled") and api.call("isOverlayEnabled")
		and api.has_method("activateGameOverlayInviteDialogConnectString"))


func invite(code: String) -> bool:
	if not can_invite() or not code_from(PREFIX + code):
		return false
	# Only opened by the lobby button. The user picks recipients in Steam.
	api.call("activateGameOverlayInviteDialogConnectString", PREFIX + code)
	return true


func update(a, dt: float):
	if not ready:
		return
	_callbacks += dt
	if _callbacks < .033:
		return
	_callbacks = 0.
	api.call("run_callbacks")
	if _persona_dirty and a.page == "title" and a.options.steam_name:
		_persona_dirty = false
		var name := nickname()
		if name:
			a.nickname = name
	var status := "lobby" if a.page == "lobby" else "match" if a.running else "menu"
	if status != _status and api.has_method("setRichPresence"):
		_status = status
		# Keep room codes and display names out of public activity.
		var text: String = a.L.t({"match": "profile.in_game", "lobby": "menu.lobby", "menu": "menu.main_menu"}[status])
		api.call("setRichPresence", "status", text)


func stop():
	if not ready:
		return
	ready = false
	for signal_name in ["persona_state_change", "join_game_requested", "new_launch_url_parameters"]:
		if api.has_signal(signal_name):
			for c in api.get_signal_connection_list(signal_name):
				if c.callable.get_object() == self:
					api.disconnect(signal_name, c.callable)
	if api.has_method("clearRichPresence"):
		api.call("clearRichPresence")
	api.call("steamShutdown")
	api = null
	_app_id = 0
	_status = ""
	_callbacks = 0.
	_persona_dirty = false
	pending = ""
