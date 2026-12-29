extends Node
const L = preload("res://i18n/catalog.gd")
## A single authoritative ENet host. The lobby allocates a seat, never the client.
const PORT := 28741
const SOLO := 0
const HOST := 1
const CLIENT := 2
const CONNECT_TIMEOUT_MS := 9000
const LOAD_TIMEOUT_MS := 60000
const COMMANDS_PER_SECOND := 15
const World = preload("res://maps/world.gd")
const Rules = preload("res://match_rules.gd")
# Large worlds contain up to 3,628,800 ownership cells. Bound each decoded
# snapshot even when every cell is part of an active order.
const PAGE_SIZE := 8192
const MAX_PACKET_BYTES := 32 * 1024 * 1024

var app
var mode := SOLO
var status := ""
var humans := 1
var player_limit := 0
var bot_count := 0
var map_scale := 1
var map_kind := ""
var map_name := ""
var local_ip := ""
var _seats := {}
var _active := false
var _world_ready := false
var preparing := false
var load_id := 0
var _ready_peers := {}
var _deadline := 0
var _recent := {}
var _peer: ENetMultiplayerPeer
var _sent_land := PackedByteArray()
var _sent_revision := -1
var _sent_villages := []
var _sent_claims := []
var _sent_private := {}
var _sequence := 0
var _queued := false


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
	if _deadline <= 0 or Time.get_ticks_msec() <= _deadline:
		return
	if mode == HOST and preparing:
		_cancel_start()
		_broadcast_lobby()
		status = L.t("room.sync_timeout")
	elif mode == CLIENT:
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


func host(players: int, bots: int, bind_ip: String = "*") -> bool:
	leave()
	var world = app.game.map_data
	if (
		players < 2
		or not Rules.valid(world.scale, players, bots)
		or players + bots != app.game.seats
		or app.game.seats != world.capitals.size()
		or (world.classic and app.game.seats > 4)
	):
		status = L.t("network.invalid_setup")
		return false
	_peer = ENetMultiplayerPeer.new()
	_peer.set_bind_ip(bind_ip)
	if _peer.create_server(PORT, players - 1) != OK:
		_peer = null
		status = L.t("network.couldn_t_open_port") % PORT
		return false
	mode = HOST
	player_limit = players
	bot_count = bots
	map_scale = world.scale
	map_kind = world.kind
	map_name = world.name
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
	preparing = false
	_ready_peers.clear()
	load_id += 1
	_world_ready = false
	_deadline = 0
	humans = 1
	player_limit = 0
	bot_count = 0
	map_scale = 1
	map_kind = ""
	map_name = ""
	_sent_land = PackedByteArray()
	_sent_revision = -1
	_sent_villages.clear()
	_sent_claims.clear()
	_sent_private.clear()
	_sequence = 0
	_queued = false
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
	if not _active and not preparing:
		for seat in range(1, player_limit):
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
	_sent_private.erase(seat)
	humans = _seats.size()
	if _active:
		bot_count = app.game.seats - humans
		app.game.note("event.bot", [app.game.capital(seat)])
		# ENet may have closed several peers in one poll. Let all disconnect
		# notifications remove their seats before broadcasting to survivors.
		_queue_sync()
	else:
		if preparing:
			_cancel_start()
		_broadcast_lobby.call_deferred()


func _cancel_start():
	# A departure during generation reopens the original human seat.
	# A late completion from the old map must not start the next round.
	preparing = false
	load_id += 1
	_deadline = 0
	_ready_peers.clear()
	_peer.refuse_new_connections = false


func _broadcast_lobby():
	if mode != HOST or _active or preparing:
		return
	humans = _seats.size()
	status = L.t("network.host_lobby") % [humans, player_limit]
	if local_ip != "":
		status = local_ip + " · " + status
	for id in _seats:
		if id != 1:
			_lobby.rpc_id(id, _seats[id], humans, player_limit, bot_count, map_scale, map_kind, map_name)


@rpc("authority", "call_remote", "reliable")
func _lobby(seat: int, amount: int, players: int, bots: int, scale: int, kind: String, title: String):
	if mode != CLIENT or _active:
		return
	if (
		seat < 1
		or seat >= players
		or amount < 2
		or amount > players
		or players < 2
		or not Rules.valid(scale, players, bots)
		or kind.length() > 64
		or title.length() > 256
	):
		_reject_world()
		return
	_deadline = 0
	load_id += 1
	preparing = false
	_world_ready = false
	app.me = seat
	humans = amount
	player_limit = players
	bot_count = bots
	map_scale = scale
	map_kind = kind
	map_name = title
	status = L.t("network.client_lobby") % [seat + 1, humans, player_limit]


func start_game() -> bool:
	if mode != HOST or _active or preparing or _seats.size() != player_limit:
		return false
	var world = app.game.map_data
	var payload: Dictionary = world.to_wire()
	if not _matches_lobby(world) or not _valid_world(payload):
		status = L.t("network.invalid_setup")
		return false
	# The host already has terrain. Wait until every player has installed
	# the same world, so slower hardware does not cost opening turns.
	preparing = true
	load_id += 1
	_ready_peers = {1: true}
	_deadline = Time.get_ticks_msec() + LOAD_TIMEOUT_MS
	_peer.refuse_new_connections = true
	for id in _seats:
		if id != 1:
			_world.rpc_id(id, payload, load_id)
	return true


func load_progress() -> String:
	if mode == HOST:
		return L.t("room.synced") % [_ready_peers.size(), player_limit]
	return L.t("room.wait_map" if _world_ready else "room.loading")


@rpc("any_peer", "call_remote", "reliable")
func _loaded(ticket: int):
	var id := multiplayer.get_remote_sender_id()
	if mode != HOST or not preparing or ticket != load_id or id not in _seats:
		return
	_ready_peers[id] = true
	if _ready_peers.size() != player_limit:
		return
	preparing = false
	_active = true
	_deadline = 0
	_ready_peers.clear()
	app.running = true
	app.speed = 1
	app.close_menu()
	sync()


static func _valid_world(payload: Variant) -> bool:
	return payload is Dictionary and World.valid_wire(payload)


func _matches_lobby(world) -> bool:
	return (
		world.scale == map_scale
		and world.kind == map_kind
		and world.name == map_name
		and world.capitals.size() == player_limit + bot_count
		and app.game.seats == world.capitals.size()
	)


@rpc("authority", "call_remote", "reliable")
func _world(payload: Variant, ticket: int):
	if mode != CLIENT or _world_ready or _active or preparing:
		return
	if not _valid_world(payload):
		_reject_world()
		return
	preparing = true
	load_id += 1
	var current := load_id
	_deadline = Time.get_ticks_msec() + LOAD_TIMEOUT_MS + CONNECT_TIMEOUT_MS
	var installed: bool = await app.receive_world(payload)
	if mode != CLIENT or current != load_id:
		return
	if not installed or not _matches_lobby(app.game.map_data):
		_reject_world()
		return
	_world_ready = true
	_loaded.rpc_id(1, ticket)


func _reject_world():
	leave()
	app.disconnected(L.t("network.couldn_t_connect"))


func bots() -> Array[int]:
	var out: Array[int] = []
	if mode != CLIENT:
		var occupied := _seats.values()
		for seat in range(1, app.game.seats):
			if seat not in occupied and (mode == SOLO or _active or seat >= player_limit):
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
	_queue_sync()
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
		_queue_sync()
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
		_queue_sync()
	else:
		_denied.rpc_id(id)


@rpc("any_peer", "call_remote", "reliable")
func _claim(points: Variant):
	var id := multiplayer.get_remote_sender_id()
	if not _accept_command(id) or not points is PackedVector2Array or not _valid_claim(points):
		return
	if app.game.claim(_seats[id], points):
		_queue_sync()
	else:
		_denied.rpc_id(id)


@rpc("authority", "call_remote", "reliable")
func _denied():
	if mode == CLIENT:
		app.toast(L.t("network.order_expired_or_unavailable"))


# One poll can deliver orders from several people. Coalesce their snapshots
# while still allowing an explicit sync() after every simulation tick.
func _queue_sync():
	if not _queued:
		_queued = true
		_flush.call_deferred()


func _flush():
	if _queued:
		sync()


# Clients need the defence bonus, moving supports and gold roofs. No other
# cards, resource balances or draft information enter the shared packet.
func _public_countries(source: Array) -> Array:
	var countries := []
	for country in source:
		var cards := []
		cards.resize(country.cards.size())
		cards.fill(0)
		cards[5] = country.cards[5]
		for k in [7, 8]:
			cards[k] = int(country.cards[k] > 0)
		countries.append(
			{
				"pin": -1,
				"last": -1,
				"auto": -1,
				"g": 0,
				"w": 0,
				"u": 0,
				"move": 0,
				"draft": 0,
				"hand": [],
				"cards": cards,
				"harvest": [0, 0]
			}
		)
	return countries


func _private_update(seat: int) -> Dictionary:
	# Keep personal changes separate from the compressed public broadcast.
	# Most ticks do not modify the hand, cards or diplomatic inbox.
	var mine: Dictionary = app.game.s.f[seat].duplicate()
	mine.offers = {}
	var offers: Dictionary = app.game.s.offers
	for key in offers:
		if offers[key][0] == seat or offers[key][1] == seat:
			mine.offers[key] = offers[key]
	var previous: Dictionary = _sent_private.get(seat, {})
	var changes := {}
	for key in mine:
		if previous.get(key) != mine[key]:
			changes[key] = mine[key]
	if not changes.is_empty():
		_sent_private[seat] = mine.duplicate(true)
	return changes


# All peers start together and receive snapshots in order on the same
# reliable channel. A single previous revision suffices for every peer.
func _land_changes(land: PackedByteArray, revision: int) -> Dictionary:
	var pages := {}
	if revision == _sent_revision:
		return pages
	if _sent_land.is_empty():
		pages[0] = land
	else:
		for offset in range(0, land.size(), PAGE_SIZE):
			var chunk := land.slice(offset, offset + PAGE_SIZE)
			if chunk != _sent_land.slice(offset, offset + PAGE_SIZE):
				pages[offset] = chunk
	_sent_land = land.duplicate()
	_sent_revision = revision
	return pages


func _village_changes(source: Dictionary) -> Dictionary:
	var changes := {}
	if _sent_villages.is_empty():
		# Both peers create the same neutral villages from the initial map.
		_sent_villages = source.villages.duplicate(true)
		for i in source.who.size():
			if source.who[i] >= 0:
				changes[i] = source.villages[i]
	else:
		for i in source.villages.size():
			var village: Dictionary = source.villages[i]
			if village != _sent_villages[i]:
				changes[i] = village
				_sent_villages[i] = village.duplicate(true)
	return changes


func _claim_changes(claims: Array) -> Array:
	# A claim's cell order never changes, only its progress does. Identify
	# continuing orders by dictionary identity, including two in the same tick.
	var changes := []
	for claim in claims:
		var item: Dictionary = claim.duplicate()
		for i in _sent_claims.size():
			if is_same(claim, _sent_claims[i]):
				item.erase("cells")
				item.reuse = i
				break
		changes.append(item)
	_sent_claims = claims.duplicate()
	return changes


func _public_update(source: Dictionary) -> Dictionary:
	var state := source.duplicate()
	state.erase("offers")
	state.f = _public_countries(source.f)
	state.land = _land_changes(source.land, source.land_rev)
	state.villages = _village_changes(source)
	state.claims = _claim_changes(source.claims)
	return state


func sync():
	_queued = false
	if mode != HOST or not _active or humans < 2:
		return
	var source: Dictionary = app.game.s
	if source.land.size() != app.game.frontier.grid.COUNT:
		return
	# Encode/compress the heavy common part only once, even with 15 guests.
	var raw := var_to_bytes(_public_update(source))
	var packet := raw.compress(FileAccess.COMPRESSION_ZSTD)
	_sequence += 1
	for id in _seats:
		if id == 1:
			continue
		var seat: int = _seats[id]
		_snapshot.rpc_id(id, _sequence, humans, raw.size(), packet, _private_update(seat))


func _restore_update(state: Dictionary) -> bool:
	var old: Dictionary = app.game.s
	var expected: int = app.game.frontier.grid.COUNT
	if (
		not state.get("who") is Array
		or state.who.size() != old.who.size()
		or not state.get("f") is Array
		or state.f.size() != app.game.seats
		or not state.get("villages") is Dictionary
		or not state.get("land") is Dictionary
		or not state.get("claims") is Array
	):
		return false
	if not _active:
		if not state.land.get(0) is PackedByteArray or state.land[0].size() != expected:
			return false
		state.land = state.land[0]
	elif state.land.is_empty():
		state.land = old.land
	else:
		var grid := StreamPeerBuffer.new()
		grid.data_array = old.land
		for offset in state.land:
			var page = state.land[offset]
			if (
				not offset is int
				or offset < 0
				or offset >= expected
				or offset % PAGE_SIZE != 0
				or not page is PackedByteArray
				or page.size() != mini(PAGE_SIZE, expected - offset)
			):
				return false
			grid.seek(offset)
			if grid.put_data(page) != OK:
				return false
		state.land = grid.data_array
	var villages: Array = old.villages.duplicate()
	for i in state.villages:
		if not i is int or i < 0 or i >= villages.size() or not state.villages[i] is Dictionary:
			return false
		villages[i] = state.villages[i]
	state.villages = villages
	for item in state.claims:
		if not item is Dictionary:
			return false
		if item.has("reuse"):
			var previous = item.reuse
			if not previous is int or previous < 0 or previous >= old.claims.size():
				return false
			item.cells = old.claims[previous].cells
			item.erase("reuse")
		elif not item.get("cells") is PackedInt32Array:
			return false
	return true


@rpc("authority", "call_remote", "reliable")
func _snapshot(sequence: int, amount: int, size: int, packet: PackedByteArray, changes: Dictionary):
	if mode != CLIENT:
		return
	if (
		not _world_ready
		or sequence != _sequence + 1
		or size < 1
		or size > MAX_PACKET_BYTES
		or amount < 2
		or amount > player_limit
		or packet.is_empty()
		or (not _active and not changes.has_all(["offers", "cards", "hand"]))
	):
		_reject_world()
		return
	var raw := packet.decompress(size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != size:
		_reject_world()
		return
	var state = bytes_to_var(raw)
	if not state is Dictionary or not _restore_update(state):
		_reject_world()
		return
	state.offers = changes.get("offers", app.game.s.offers)
	changes.erase("offers")
	var mine: Dictionary = app.game.s.f[app.me].duplicate()
	mine.merge(changes, true)
	state.f[app.me] = mine
	_sequence = sequence
	_deadline = 0
	humans = amount
	bot_count = app.game.seats - humans
	app.game.s = state
	if not _active:
		preparing = false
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
