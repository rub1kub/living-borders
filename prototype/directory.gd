extends RefCounted
## A connection exists only while requesting a list or playing an internet
## match. Direct IP games and solo sessions never depend on this service.
const L = preload("res://i18n/catalog.gd")
const Rules = preload("res://match_rules.gd")
const World = preload("res://maps/world.gd")
const Relay = preload("res://relay_peer.gd")
const PROTOCOL := preload("res://net.gd").PROTOCOL
const TIMEOUT := 12000

var rooms := []
var status := ""
var connected := false
var busy := false
var configured := false
var online := false
var public_room := true
var code := ""
var copied: bool:
	get:
		return Time.get_ticks_msec() < _copied_until

var _url := ""
var _tls: TLSOptions
var _socket: WebSocketPeer
var _command := {}
var _sent := false
var _until := 0
var _copied_until := 0
var _refresh_at := 0


func setup():
	var url := OS.get_environment("TIDE_DIRECTORY")
	var pem := ""
	if url.is_empty():
		url = ProjectSettings.get_setting("tide/directory/url", "")
		pem = ProjectSettings.get_setting("tide/directory/ca", "")
	else:
		var path := OS.get_environment("TIDE_DIRECTORY_CA")
		if not path.is_empty() and FileAccess.file_exists(path):
			pem = FileAccess.get_file_as_string(path)
	configure(url, pem)


func configure(url: String, pem := ""):
	stop()
	_url = url.strip_edges()
	_tls = null
	configured = _url.begins_with("wss://") or _url.begins_with("ws://127.0.0.1:")
	if _url.begins_with("wss://") and not pem.is_empty():
		var ca := X509Certificate.new()
		configured = ca.load_from_string(pem) == OK
		if configured:
			_tls = TLSOptions.client(ca, "rooms.tide.test")
	online = configured


func stop():
	if _socket:
		_socket.close(1000)
		_socket = null
	_command = {}
	busy = false
	_sent = false


func open(app):
	stop()
	code = ""
	_copied_until = 0
	rooms.clear()
	app.open_menu("servers")
	refresh()


func refresh():
	if not configured:
		status = L.t("directory.local_only")
		return
	if not busy:
		_request({"op": "list", "v": PROTOCOL})


func _request(command: Dictionary):
	stop()
	busy = true
	_command = command
	_socket = WebSocketPeer.new()
	_socket.max_queued_packets = 1024
	if command.op != "list":
		_socket.inbound_buffer_size = 2 * Relay.HOST_LIMIT
		_socket.outbound_buffer_size = 2 * Relay.HOST_LIMIT if command.op == "host" else 256 * 1024
	_sent = _socket.connect_to_url(_url, _tls) != OK
	_until = Time.get_ticks_msec() + (0 if _sent else TIMEOUT)
	if command.op == "list":
		status = L.t("directory.fetch") if rooms.is_empty() else ""
	else:
		status = L.t("directory.open" if command.op == "host" else "network.connecting")


func host(app):
	var r = app.room
	var title: String = app.net._local_nick()
	if title.is_empty():
		title = L.t("room.player")
	code = ""
	_request({"op": "host", "v": PROTOCOL, "name": title,
		"map": app.game.map_data.kind,
		"scale": r.size_scale, "team": r.team_mode(),
		"limit": r.players, "bots": r.bots, "public": public_room, "beacon": r.beacon})
	app.open_menu("connecting")


static func normalized(value: String) -> String:
	var key := value.strip_edges().to_upper().trim_prefix("TIDE://").replace("-", "").replace(" ", "")
	if key.length() != 8:
		return ""
	for c in key:
		if c not in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789":
			return ""
	return key


func join(app, value: String):
	var key := normalized(value)
	var address := value.strip_edges()
	if key.is_empty() and not (address.is_valid_ip_address() or address.to_lower() == "localhost"):
		app.toast(L.t("directory.invalid"))
		return
	if not key.is_empty() and not configured:
		app.toast(L.t("directory.local_only"))
		return
	stop()
	code = ""
	_copied_until = 0
	app.profile.commit(app)
	app.net.leave()
	app.reset()
	online = not key.is_empty()
	if online:
		_request({"op": "join", "v": PROTOCOL, "code": key})
		app.open_menu("connecting")
	elif app.net.join(address):
		app.open_menu("lobby")
	else:
		app.toast(app.net.status)


func invitation(app) -> String:
	if not code.is_empty():
		return code.left(4) + "-" + code.right(4)
	return app.net.local_ip


func invite(app):
	var value := invitation(app)
	if value.is_empty() or DisplayServer.get_name() == "headless":
		return
	DisplayServer.clipboard_set(value)
	if DisplayServer.clipboard_get() == value:
		_copied_until = Time.get_ticks_msec() + 2500
	else:
		app.toast(value)


func _fail(app, reason := "offline"):
	var listing: bool = _command.get("op", "") == "list"
	stop()
	code = ""
	connected = false
	rooms.clear()
	_refresh_at = Time.get_ticks_msec() + 20000
	if reason not in ["closed", "full", "busy", "version", "invalid"]:
		reason = "offline"
	status = L.t("directory." + reason)
	if not listing:
		app.open_menu("servers")


static func compatible(result: Dictionary) -> bool:
	# Godot parses JSON numbers as floats. Reject fractional, string and absent versions.
	return typeof(result.get("v")) in [TYPE_FLOAT, TYPE_INT] and result.v == PROTOCOL


func _read_rooms(raw: Array):
	rooms.clear()
	for entry in raw.slice(0, 64):
		if not entry is Dictionary or not entry.get("name") is String or not entry.get("map") is String:
			continue
		if not entry.get("code") is String or normalized(entry.code) == "" or not entry.get("beacon") is bool:
			continue
		var valid := true
		for key in ["scale", "team", "players", "limit", "bots"]:
			if typeof(entry.get(key)) not in [TYPE_FLOAT, TYPE_INT]:
				valid = false
				break
			entry[key] = int(entry[key])
		if not valid or not Rules.valid(entry.scale, entry.limit, entry.bots) or entry.limit < 2:
			continue
		if entry.players < 1 or entry.players > entry.limit or entry.team not in [0, 1, 2]:
			continue
		if entry.map not in World.TYPES:
			entry.map = "custom"
		entry.name = preload("res://game.gd").clean_name(entry.name)
		entry.code = normalized(entry.code)
		rooms.append(entry)


func poll(app):
	if not busy:
		if app.page == "servers" and configured and Time.get_ticks_msec() > _refresh_at:
			refresh()
		return
	if app.page not in ["servers", "connecting"]:
		stop()
		return
	_socket.poll()
	if Time.get_ticks_msec() >= _until or _socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_fail(app)
		return
	if _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	if not _sent:
		_sent = true
		_socket.set_no_delay(true)
		if _socket.send_text(JSON.stringify(_command)) != OK:
			_fail(app)
		return
	if _socket.get_available_packet_count() == 0:
		return
	var data := _socket.get_packet()
	var result = JSON.parse_string(data.get_string_from_utf8()) if data.size() <= 65536 and _socket.was_string_packet() else null
	if not result is Dictionary or not result.has("op"):
		_fail(app)
		return
	if result.op == "error":
		_fail(app, str(result.get("reason", "offline")))
		return
	if not compatible(result):
		_fail(app, "version")
		return
	connected = true
	status = ""
	if _command.op == "list":
		if result.op != "rooms" or not result.get("rooms") is Array:
			_fail(app)
			return
		_read_rooms(result.rooms)
		stop()
		_refresh_at = Time.get_ticks_msec() + 7000
		return
	if result.op != "ready" or not result.get("id") is float or not result.get("code") is String:
		_fail(app)
		return
	code = normalized(result.code)
	var id := int(result.id)
	var hosting: bool = _command.op == "host"
	if not code or id <= 0 or id > 2147483647 or hosting != (id == 1) or (not hosting and code != _command.code):
		_fail(app)
		return
	var peer := Relay.new()
	peer.attach(_socket, id)
	_socket = null
	stop()
	var ok: bool
	if hosting:
		ok = app.net.host(app.room.players, app.room.bots, "*", peer)
	else:
		ok = app.net.join("", peer)
	if ok:
		app.open_menu("lobby")
	else:
		peer.close()
		_fail(app)
