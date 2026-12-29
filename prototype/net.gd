extends Node
const L = preload("res://i18n/catalog.gd")
## A single authoritative ENet host. The lobby allocates a seat, never the client.
const PORT := 28741
const SEATS := 4
const SOLO := 0
const HOST := 1
const CLIENT := 2
const CONNECT_TIMEOUT_MS := 9000
const COMMANDS_PER_SECOND := 15
const World = preload("res://maps/world.gd")
const TERRAIN_BYTES := World.W * World.H
const WORLD_BOUNDS := Rect2(0, 0, World.W * World.Layout.STEP, World.H * World.Layout.STEP)

var app
var mode := SOLO
var status := ""
var humans := 1
var local_ip := ""
var _seats := {}
var _active := false
var _world_ready := false
var _deadline := 0
var _recent := {}
var _peer: ENetMultiplayerPeer


func _init():
	name = "MatchLink"


func _ready():
	multiplayer.peer_connected.connect(_arrived)
	multiplayer.peer_disconnected.connect(_departed)
	multiplayer.connection_failed.connect(_failed)
	multiplayer.server_disconnected.connect(_lost)


func _exit_tree():
	leave()


func _process(_delta):
	if mode == CLIENT and _deadline > 0 and Time.get_ticks_msec() > _deadline:
		_failed()


func _address() -> String:
	var fallback := ""
	for ip in IP.get_local_addresses():
		if ip.contains(":") or ip.begins_with("127.") or ip.begins_with("169.254."):
			continue
		if ip.begins_with("192.168."):
			return ip
		if ip.begins_with("10.") or ip.begins_with("172."):
			fallback = ip
	return fallback


func host(bind_ip: String = "*") -> bool:
	leave()
	_peer = ENetMultiplayerPeer.new()
	_peer.set_bind_ip(bind_ip)
	if _peer.create_server(PORT, SEATS - 1) != OK:
		_peer = null
		status = L.t("network.couldn_t_open_port") % PORT
		return false
	mode = HOST
	_seats = {1: 0}
	app.me = 0
	app.running = false
	app.speed = 1
	# Commands and snapshots are always host-to-client. Never relay departures
	# or RPCs directly between clients (the ENet peers can be closing together).
	multiplayer.multiplayer_peer = null
	multiplayer.server_relay = false
	multiplayer.multiplayer_peer = _peer
	local_ip = bind_ip if bind_ip != "*" else _address()
	_broadcast_lobby()
	return true


func join(address: String) -> bool:
	leave()
	var ip := address.strip_edges()
	if ip.to_lower() == "localhost":
		ip = "127.0.0.1"
	if not ip.is_valid_ip_address():
		status = L.t("network.enter_the_host_s_ip_address")
		return false
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_client(ip, PORT) != OK:
		_peer = null
		status = L.t("network.couldn_t_connect")
		return false
	mode = CLIENT
	app.running = false
	app.speed = 1
	status = L.t("network.connecting")
	_deadline = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS
	multiplayer.multiplayer_peer = _peer
	return true


func leave():
	if mode == SOLO and _peer == null:
		return
	var retiring = _peer
	mode = SOLO
	_active = false
	_world_ready = false
	_deadline = 0
	humans = 1
	status = ""
	local_ip = ""
	_seats.clear()
	_recent.clear()
	_peer = null
	if app != null:
		app.me = 0
		app.running = false
	if is_inside_tree() and multiplayer.multiplayer_peer == retiring:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if retiring:
		retiring.close()


func _arrived(id: int):
	if mode != HOST:
		return
	if not _active:
		for seat in range(1, SEATS):
			if seat not in _seats.values():
				_seats[id] = seat
				_broadcast_lobby()
				return
	_peer.disconnect_peer(id)


func _departed(id: int):
	if mode != HOST or id not in _seats:
		return
	var seat = _seats[id]
	_seats.erase(id)
	_recent.erase(id)
	if _active:
		humans = _seats.size()
		app.game.note("event.bot", [seat * 5])
		# ENet may have closed several peers in one poll. Let all disconnect
		# notifications remove their seats before broadcasting to survivors.
		sync.call_deferred()
	else:
		_broadcast_lobby.call_deferred()


func _broadcast_lobby():
	if mode != HOST or _active:
		return
	humans = _seats.size()
	status = (
		L.t("network.host_4") % [local_ip, humans] if local_ip != "" else L.t("network.host_4_2") % humans
	)
	for id in _seats:
		if id != 1:
			_lobby.rpc_id(id, _seats[id], humans)


@rpc("authority", "call_remote", "reliable")
func _lobby(seat: int, amount: int):
	if mode != CLIENT or _world_ready:
		return
	_deadline = 0
	app.me = seat
	humans = amount
	status = L.t("network.4_waiting_for_host") % [app.game.title(seat * 5), amount]


func start_game() -> bool:
	if mode != HOST or _active or humans < 2:
		return false
	var map_data = app.game.get("map_data")
	var payload = map_data.to_wire() if map_data != null else {}
	if not _valid_world(payload):
		status = L.t("network.couldn_t_connect")
		return false
	_active = true
	_peer.refuse_new_connections = true
	# The same reliable channel delivers the world before any match snapshots.
	for id in _seats:
		if id != 1:
			_world.rpc_id(id, payload)
	app.running = true
	app.speed = 1
	app.close_menu()
	sync()
	return true


static func _valid_world(payload: Variant) -> bool:
	if not payload is Dictionary:
		return false
	if payload.is_empty():
		return true
	if payload.size() != 5 or not payload.has_all(["tiles", "seed", "name", "sites", "kind"]):
		return false
	if not payload.seed is int or not payload.name is String or not payload.kind is String:
		return false
	if payload.name.length() > 256 or payload.kind.length() > 64:
		return false
	if payload.name.is_absolute_path() or payload.kind.is_absolute_path():
		return false
	if not payload.tiles is PackedByteArray or payload.tiles.size() != TERRAIN_BYTES:
		return false
	if not payload.sites is PackedVector2Array or payload.sites.size() != World.Layout.SITE_COUNT:
		return false
	for p in payload.sites:
		if not p.is_finite() or not WORLD_BOUNDS.has_point(p):
			return false
	for tile in payload.tiles:
		if tile > 5:
			return false
	return true


@rpc("authority", "call_remote", "reliable")
func _world(payload: Variant):
	if mode != CLIENT or _world_ready:
		return
	if not _valid_world(payload):
		_reject_world()
		return
	# Legacy test applications can use the original map without a loader.
	var accepted = app.receive_world(payload) if app.has_method("receive_world") else payload.is_empty()
	if not accepted:
		_reject_world()
		return
	_world_ready = true
	_deadline = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS


func _reject_world():
	leave()
	app.disconnected(L.t("network.couldn_t_connect"))


func bots() -> Array[int]:
	var out: Array[int] = []
	if mode != CLIENT:
		for seat in range(1, SEATS):
			if seat not in _seats.values():
				out.append(seat)
	return out


func play(kind: int, i: int, opt: int = 0) -> bool:
	if mode == SOLO:
		return app.game.act(app.me, kind, i, opt)
	if not _active:
		return false
	if mode == CLIENT:
		if _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			return false
		_command.rpc_id(1, kind, i, opt)
		return true
	if not app.game.act(0, kind, i, opt):
		return false
	sync()
	return true


func play_claim(points: PackedVector2Array) -> bool:
	if (mode != SOLO and not _active) or not _valid_claim(points):
		return false
	if mode == CLIENT:
		if _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			return false
		return rpc_id(1, &"_claim", points) == OK
	if not app.game.claim(app.me, points):
		return false
	if mode == HOST:
		sync()
	return true


func _valid_claim(points: PackedVector2Array) -> bool:
	if points.size() < 3 or points.size() > 192:
		return false
	var grid = app.game.frontier.grid
	var limit := Vector2(grid.W * grid.STEP + 160, grid.H * grid.STEP + 160)
	for p in points:
		if not p.is_finite() or p.x < -160 or p.x > limit.x or p.y < -160 or p.y > limit.y:
			return false
	return true


# Both RPCs spend the same per-peer budget before validating their payload.
func _accept_command(id: int) -> bool:
	if mode != HOST or not _active or id not in _seats or id == 1:
		return false
	var now := Time.get_ticks_msec()
	var burst = _recent.get(id, [now, 0])
	if now - burst[0] >= 1000:
		burst = [now, 0]
	if burst[1] >= COMMANDS_PER_SECOND:
		return false
	burst[1] += 1
	_recent[id] = burst
	return true


@rpc("any_peer", "call_remote", "reliable")
func _command(kind: int, i: int, opt: int):
	var id := multiplayer.get_remote_sender_id()
	if not _accept_command(id) or i < 0 or i >= app.game.s.who.size() or kind < 0 or kind > 9:
		return
	if app.game.act(_seats[id], kind, i, opt):
		sync()
	else:
		_denied.rpc_id(id)


@rpc("any_peer", "call_remote", "reliable")
func _claim(points: Variant):
	var id := multiplayer.get_remote_sender_id()
	if not _accept_command(id) or not points is PackedVector2Array or not _valid_claim(points):
		return
	if app.game.claim(_seats[id], points):
		sync()
	else:
		_denied.rpc_id(id)


@rpc("authority", "call_remote", "reliable")
func _denied():
	if mode == CLIENT:
		app.toast(L.t("network.order_expired_or_unavailable"))


func _visible(seat: int, source: Dictionary = app.game.s) -> Dictionary:
	var state := source.duplicate(true)
	for idx in SEATS:
		if idx == seat:
			continue
		var country = state.f[idx]
		for k in ["pin", "last", "auto"]:
			country[k] = -1
		for k in ["g", "w", "u", "move", "draft"]:
			country[k] = 0
		country.hand = []
		# Local defence preview, moving supports and gold roofs use these.
		for k in country.cards.size():
			if k not in [5, 7, 8]:
				country.cards[k] = 0
			elif k in [7, 8]:
				country.cards[k] = int(country.cards[k] > 0)
	for key in state.offers.keys():
		var offer = state.offers[key]
		if offer[0] != seat and offer[1] != seat:
			state.offers.erase(key)
	return state


func sync():
	if mode != HOST or not _active:
		return
	# Compress the public grid once, before making each seat's private copy.
	var shared: Dictionary = app.game.s.duplicate()
	var land: PackedByteArray = shared.land
	if land.size() != app.game.frontier.grid.COUNT:
		return
	shared.land_lz = land.compress(FileAccess.COMPRESSION_FASTLZ)
	shared.erase("land")
	for id in _seats:
		if id != 1:
			var seat = _seats[id]
			_snapshot.rpc_id(id, seat, humans, _visible(seat, shared))


@rpc("authority", "call_remote", "reliable")
func _snapshot(seat: int, amount: int, state: Dictionary):
	if mode != CLIENT:
		return
	if (
		not _world_ready
		or not state.get("who") is Array
		or state.who.size() != app.game.map_data.sites.size()
	):
		_reject_world()
		return
	# The map negotiated at startup fixes the decompression budget per match.
	var expected: int = app.game.frontier.grid.COUNT
	var packed = state.get("land_lz")
	if not packed is PackedByteArray or packed.is_empty():
		return
	var land: PackedByteArray = packed.decompress(expected, FileAccess.COMPRESSION_FASTLZ)
	if land.size() != expected:
		return
	state.land = land
	state.erase("land_lz")
	_deadline = 0
	app.me = seat
	humans = amount
	app.game.s = state
	if not _active:
		_active = true
		app.speed = 1
		app.running = true
		app.close_menu()


func _failed():
	if mode == CLIENT:
		leave()
		app.disconnected(L.t("network.can_t_join_check_the_ip"))


func _lost():
	if mode == CLIENT:
		leave()
		app.disconnected(L.t("network.lost_connection_to_the_host"))
