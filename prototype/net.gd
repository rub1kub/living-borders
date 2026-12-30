extends Node
const L = preload("res://i18n/catalog.gd")
## A single authoritative player host over a secure relay or a direct ENet link.
const PORT := 28741
const PROTOCOL := 9
const SOLO := 0
const HOST := 1
const CLIENT := 2
const CONNECT_TIMEOUT_MS := 9000
const LOAD_TIMEOUT_MS := 60000
const COMMANDS_PER_SECOND := 15
const Deployment = preload("res://deployment.gd")
const Heraldry = preload("res://heraldry.gd")
const Game = preload("res://game.gd")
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
var beacon := false
var team_mode := 0
var local_ip := ""
var deployment = Deployment.new()
var member_names := PackedStringArray()
var member_colors := PackedInt32Array()
var member_flags := []
var placement = preload("res://placement.gd").new()
var entry_locked := false
var _identified := {}
var _last_pick := {}
var _seats := {}
var _active := false
var _world_ready := false
var preparing := false
var load_id := 0
var _ready_peers := {}
var _deadline := 0
var _recent := {}
var _pending_training := {}
var comms
var voice
var _peer: MultiplayerPeer
var _sent_land := PackedByteArray()
var _sent_revision := -1
var _sent_villages := []
var _sent_plots := {}
var _sent_names := []
var _sent_works := []
var _sent_claims := []
var _sent_private := {}
var _sequence := 0
var _queued := false


func _init():
	name = "MatchLink"


func _ready():
	comms = preload("res://comms.gd").new()
	comms.name = "Comms"
	comms.link = self
	add_child(comms)
	voice = preload("res://voice.gd").new()
	voice.link = self
	add_child(voice)
	multiplayer.peer_connected.connect(_arrived)
	multiplayer.peer_disconnected.connect(_departed)
	multiplayer.connection_failed.connect(_failed)
	multiplayer.server_disconnected.connect(_lost)


func _exit_tree():
	leave()


func _process(_delta):
	if placement.active and mode == HOST and Time.get_ticks_msec() >= placement.deadline:
		_finish_homes()
		return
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


func host(players: int, bots: int, bind_ip: String = "*", relay: MultiplayerPeer = null) -> bool:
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
	if relay:
		_peer = relay
	else:
		var direct := ENetMultiplayerPeer.new()
		direct.set_bind_ip(bind_ip)
		if direct.create_server(PORT, players - 1) != OK:
			status = L.t("network.couldn_t_open_port") % PORT
			return false
		_peer = direct
	mode = HOST
	player_limit = players
	bot_count = bots
	map_scale = world.scale
	map_kind = world.kind
	map_name = world.name
	beacon = app.game.s.get("beacon", false)
	team_mode = app.game.s.get("team_mode", 0)
	_seats = {1: 0}
	var g = app.game
	var schedule := {}
	if g.draw_interval != Rules.DEFAULT_INTERVAL or g.peace_until != Rules.DEFAULT_PEACE or g.planner.gentle:
		schedule = {"draw": g.draw_interval, "peace": g.peace_until, "easy": g.planner.gentle}
	deployment.setup(world.sites, world.capitals, world.scale, world.tiles, schedule)
	member_names = PackedStringArray([_local_nick()])
	var identity := Heraldry.preferences(app.get("options"))
	member_colors = PackedInt32Array([maxi(0, identity.color)])
	member_flags = [identity.flag]
	_identified[1] = true
	app.me = 0
	app.running = false
	app.speed = 1
	# Commands and snapshots are always host-to-client. Never relay departures
	# or RPCs directly between clients (the ENet peers can be closing together).
	multiplayer.multiplayer_peer = null
	multiplayer.server_relay = false
	multiplayer.multiplayer_peer = _peer
	if relay:
		relay.finished.connect(_relay_lost.bind(relay), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	else:
		local_ip = bind_ip if bind_ip != "*" else _address()
	_broadcast_lobby()
	return true


func join(address: String, relay: MultiplayerPeer = null) -> bool:
	leave()
	var ip := address.strip_edges()
	if ip.to_lower() == "localhost":
		ip = "127.0.0.1"
	if relay:
		_peer = relay
	else:
		if not ip.is_valid_ip_address():
			status = L.t("network.enter_the_host_s_ip_address")
			return false
		var direct := ENetMultiplayerPeer.new()
		if direct.create_client(ip, PORT) != OK:
			status = L.t("network.couldn_t_connect")
			return false
		_peer = direct
		local_ip = ip
	mode = CLIENT
	app.running = false
	app.speed = 1
	status = L.t("network.connecting")
	_deadline = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS
	multiplayer.multiplayer_peer = _peer
	return true


func leave():
	_pending_training.clear()
	placement.close(app)
	if comms:
		comms.clear()
	if voice:
		voice.clear()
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
	beacon = false
	team_mode = 0
	_sent_land = PackedByteArray()
	_sent_revision = -1
	_sent_villages.clear()
	_sent_plots.clear()
	_sent_names.clear()
	_sent_works.clear()
	_sent_claims.clear()
	_sent_private.clear()
	_sequence = 0
	_queued = false
	status = ""
	local_ip = ""
	_seats.clear()
	entry_locked = false
	_identified.clear()
	_last_pick.clear()
	member_names.clear()
	member_colors.clear()
	member_flags.clear()
	deployment = Deployment.new()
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
	if mode != HOST or id <= 1 or _seats.has(id):
		return
	if _active or preparing or entry_locked or _seats.size() >= player_limit:
		_peer.disconnect_peer(id)
		return
	_seats[id] = _seats.size()
	member_names.append("")
	member_colors.append(Heraldry.choose(member_colors, _seats[id]))
	member_flags.append(PackedByteArray())
	_broadcast_lobby(id)


func _departed(id: int):
	if mode != HOST or id not in _seats:
		return
	var seat: int = _seats[id]
	_seats.erase(id)
	_recent.erase(id)
	_sent_private.erase(seat)
	humans = _seats.size()
	if _active:
		bot_count = app.game.seats - humans
		if placement.active:
			placement.homes[seat] = placement.NONE
			_share_homes.call_deferred()
			return
		app.game.note("event.bot", [app.game.capital(seat)])
		# ENet may have closed several peers in one poll. Let all disconnect
		# notifications remove their seats before broadcasting to survivors.
		_queue_sync()
	else:
		if preparing:
			_cancel_start()
		# The team split, nickname table, chat and voice expect a contiguous
		# prefix of humans. Never move a player after simulation has started.
		for peer in _seats:
			if _seats[peer] > seat:
				_seats[peer] -= 1
		member_names.remove_at(seat)
		member_colors.remove_at(seat)
		member_flags.remove_at(seat)
		_identified.erase(id)
		_last_pick.erase(id)
		_broadcast_lobby.call_deferred()


func _cancel_start():
	# A departure during generation reopens the original human seat.
	# A late completion from the old map must not start the next round.
	preparing = false
	load_id += 1
	_deadline = 0
	_ready_peers.clear()
	_peer.refuse_new_connections = entry_locked


func can_start() -> bool:
	return mode == HOST and not _active and not preparing and player_limit >= 2


func lock_room(value: bool) -> bool:
	if not can_start() or _peer == null:
		return false
	entry_locked = value
	_peer.refuse_new_connections = value
	_broadcast_lobby()
	return true


func remove_guest(id: int) -> bool:
	if not can_start() or id <= 1 or not _seats.has(id):
		return false
	# Release this seat now, even if the transport takes a poll to close.
	# The deferred departure signal is ignored when the seat is gone.
	_peer.disconnect_peer(id)
	_departed(id)
	return true


func _lobby_budget(id: int) -> bool:
	# Allow quick corrections. Limiting the burst keeps identity updates
	# from repeatedly fanning out a full lobby to every player.
	var now := Time.get_ticks_msec()
	var burst = _last_pick.get(id, [now, 0])
	if now - burst[0] >= 1000:
		burst = [now, 0]
	if burst[1] >= 8:
		return false
	burst[1] += 1
	_last_pick[id] = burst
	return true


func color_available(color: int) -> bool:
	return Heraldry.available(member_colors, app.me, color)


func set_identity(color: int, flag: PackedByteArray) -> bool:
	if (
		mode == SOLO or preparing or _active or app.me >= member_colors.size()
		or not color_available(color) or not Heraldry.valid_flag(flag)
	):
		return false
	if mode == CLIENT:
		return rpc_id(1, &"_identify", PROTOCOL, _local_nick(), color, flag) == OK
	return _identity(1, _local_nick(), color, flag)


func _identity(id: int, value: String, color: int, flag: PackedByteArray) -> bool:
	var seat: int = _seats[id]
	if not Heraldry.available(member_colors, seat, color):
		if id != 1:
			_taken.rpc_id(id)
		# A saved preference can already belong to a person in this room.
		# Keep the provisional colour but still load the newcomer’s flag.
		if _identified.has(id):
			return false
		color = member_colors[seat]
	_identified[id] = true
	member_names[seat] = Game.clean_name(value)
	member_colors[seat] = Heraldry.choose(member_colors, seat, color)
	member_flags[seat] = flag.duplicate()
	_broadcast_lobby()
	return true


@rpc("authority", "call_remote", "reliable")
func _taken():
	if mode == CLIENT and not _active and not preparing:
		app.toast(L.t("deployment.color_taken"))


@rpc("any_peer", "call_remote", "reliable")
func _identify(version: int, value: String, color: int, flag: PackedByteArray):
	var id := multiplayer.get_remote_sender_id()
	if mode != HOST or id not in _seats or id == 1 or _active:
		return
	if version != PROTOCOL or color < -1 or color >= Heraldry.TOTAL or not Heraldry.valid_flag(flag):
		_peer.disconnect_peer(id)
		return
	# A fast host can press Start before the first name arrives. Reliable
	# transport delivers the initial identity before the map acknowledgement.
	if _identified.has(id) and (preparing or not _lobby_budget(id)):
		return
	_identity(id, value, color, flag)


func _broadcast_lobby(newcomer := 0):
	if mode != HOST or _active or preparing:
		return
	humans = _seats.size()
	status = L.t("network.host_lobby") % [humans, player_limit]
	if local_ip != "":
		status = local_ip + " · " + status
	for id in _seats:
		if id != 1:
			_lobby.rpc_id(
				id, _seats[id], player_limit, bot_count, map_scale, map_kind, map_name, beacon, team_mode,
				member_names, entry_locked, deployment.preview() if id == newcomer else {},
				PROTOCOL, member_colors, member_flags
			)


@rpc("authority", "call_remote", "reliable")
func _lobby(
	seat: int, players: int, bots: int, scale: int, kind: String, title: String, use_beacon: bool,
	format: int, names: PackedStringArray, locked: bool, preview: Dictionary,
	version: int, colors: PackedInt32Array, flags: Array
):
	if mode != CLIENT or _active:
		return
	if version != PROTOCOL:
		leave()
		app.disconnected(L.t("directory.version"))
		return
	var amount := names.size()
	var first := player_limit == 0
	if (
		seat < 1 or seat >= amount or amount < 2 or amount > players or players < 2
		or not Rules.valid(scale, players, bots)
		or kind.length() > 64 or title.length() > 256
		or format < Game.FREE_FOR_ALL or format > Game.COOP or (format == Game.COOP and bots == 0)
		or not Heraldry.valid(colors, flags, amount)
		or first == preview.is_empty()
		or (first and not deployment.read(preview, players + bots, kind == "classic" and scale == 1))
		or (not first and deployment.points.size() != players + bots + 1)
	):
		_reject_world()
		return
	for nickname in names:
		if Game.clean_name(nickname) != nickname:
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
	beacon = use_beacon
	team_mode = format
	member_names = names
	member_colors = colors
	member_flags = flags
	entry_locked = locked
	status = L.t("network.client_lobby") % [seat + 1, humans, player_limit]
	if first:
		var identity := Heraldry.preferences(app.get("options"))
		_identify.rpc_id(1, PROTOCOL, _local_nick(), identity.color, identity.flag)


func start_game() -> bool:
	if not can_start() or _seats.is_empty():
		return false
	var world = app.game.map_data
	var payload: Dictionary = world.to_wire()
	if not _matches_lobby(world) or not _valid_world(payload):
		status = L.t("network.invalid_setup")
		return false
	# A guest may have left in the very same frame. Send the final compact
	# roster on the reliable channel before sending the map.
	_broadcast_lobby()
	preparing = true
	if comms:
		comms.clear()
	load_id += 1
	_ready_peers = {1: _local_nick()}
	_deadline = Time.get_ticks_msec() + LOAD_TIMEOUT_MS
	_peer.refuse_new_connections = true
	for id in _seats:
		if id != 1:
			_world.rpc_id(id, payload, load_id)
	if humans == 1:
		_start_ready()
	return true


func load_progress() -> String:
	if mode == HOST:
		return L.t("room.synced") % [_ready_peers.size(), humans]
	return L.t("room.wait_map" if _world_ready else "room.loading")


func _local_nick() -> String:
	var value = app.get("nickname")
	return Game.clean_name(value) if value is String else ""


@rpc("any_peer", "call_remote", "reliable")
func _loaded(ticket: int, nickname: String):
	var id := multiplayer.get_remote_sender_id()
	if mode != HOST or not preparing or ticket != load_id or id not in _seats or id in _ready_peers:
		return
	_ready_peers[id] = Game.clean_name(nickname)
	if _ready_peers.size() == humans:
		_start_ready()


func _deploy():
	var cfg: Dictionary = deployment.schedule
	if cfg:
		app.game.configure_match(cfg.draw, cfg.peace, cfg.easy)
	Heraldry.apply(app.game, member_colors, member_flags)
	player_limit = humans
	bot_count = app.game.seats - humans
	# Co-op with just the host retains one bot ally. At least one opposing
	# bot is guaranteed because co-op admission requires bots >= 1.
	app.game.set_teams(team_mode, maxi(2, humans) if team_mode == Game.COOP else humans)


func _start_ready():
	_deploy()
	for peer in _seats:
		app.game.set_nick(_seats[peer], _ready_peers[peer])
	preparing = false
	_active = true
	_deadline = 0
	_ready_peers.clear()
	app.running = true
	app.speed = 1
	app.close_menu()
	if placement.enabled():
		placement.begin(app)
		for id in _seats:
			if id != 1:
				_place_begin.rpc_id(id)
	else:
		sync()


@rpc("authority", "call_remote", "reliable")
func _place_begin():
	if mode != CLIENT or not _world_ready or not preparing or _active or placement.active:
		return
	_deadline = Time.get_ticks_msec() + placement.WAIT_MS + CONNECT_TIMEOUT_MS
	app.running = true
	app.close_menu()
	placement.begin(app)


func request_home(point: Vector2) -> bool:
	if not placement.active:
		return false
	if mode == CLIENT:
		return rpc_id(1, &"_place_home", point) == OK
	if mode == HOST and Time.get_ticks_msec() >= placement.deadline:
		_finish_homes()
		return false
	if not placement.reserve(app.game, app.me, point):
		return false
	_share_homes()
	return true


@rpc("any_peer", "call_remote", "reliable")
func _place_home(point: Vector2):
	var id := multiplayer.get_remote_sender_id()
	if mode != HOST or not placement.active or id == 1 or id not in _seats or not _lobby_budget(id):
		return
	if Time.get_ticks_msec() >= placement.deadline:
		_finish_homes()
	elif placement.reserve(app.game, _seats[id], point):
		_share_homes()
	else:
		# A simultaneous click lost the race. Return the authoritative map
		# to this player only. They can immediately choose a different cell.
		_send_homes(id, true)


func _send_homes(id: int, rejected: bool):
	_place_state.rpc_id(id, placement.homes, humans, maxi(0, placement.deadline - Time.get_ticks_msec()), rejected)


func _share_homes():
	if not placement.active or mode == CLIENT:
		return
	placement.pending = false
	if mode == SOLO or placement.homes.size() - placement.homes.count(placement.NONE) == humans:
		_finish_homes()
		return
	for id in _seats:
		if id != 1:
			_send_homes(id, false)


func _finish_homes():
	if not placement.finish(app.game):
		_reject_world()
		return
	placement.close(app, true)
	sync()


@rpc("authority", "call_remote", "reliable")
func _place_state(positions: PackedVector2Array, count: int, remaining: int, rejected: bool):
	if mode != CLIENT or not placement.active:
		return
	if (not placement.valid(app.game, positions) or remaining < 0 or remaining > placement.WAIT_MS
			or count < 2 or count > humans or positions.size() - positions.count(placement.NONE) >= count):
		_reject_world()
		return
	humans = count
	placement.homes = positions
	placement.deadline = Time.get_ticks_msec() + remaining
	if rejected or positions[app.me] != placement.NONE:
		placement.pending = false
	if rejected or (positions[app.me] == placement.NONE and placement.candidate != placement.NONE
			and not placement.reason(app.game, placement.candidate, positions).is_empty()):
		placement.candidate = placement.NONE
		placement.message = "deployment.busy"


static func _valid_world(payload: Variant) -> bool:
	return payload is Dictionary and World.valid_wire(payload)


func _matches_lobby(world) -> bool:
	return (
		world.scale == map_scale
		and world.kind == map_kind
		and world.name == map_name
		and world.capitals.size() == player_limit + bot_count
		and app.game.seats == world.capitals.size()
		and deployment.matches(world)
	)


@rpc("authority", "call_remote", "reliable")
func _world(payload: Variant, ticket: int):
	if mode != CLIENT or _world_ready or _active or preparing:
		return
	if not _valid_world(payload):
		_reject_world()
		return
	preparing = true
	if comms:
		comms.clear()
	load_id += 1
	var current := load_id
	_deadline = Time.get_ticks_msec() + LOAD_TIMEOUT_MS + CONNECT_TIMEOUT_MS
	var installed: bool = await app.receive_world(payload)
	if mode != CLIENT or current != load_id:
		return
	if not installed or not _matches_lobby(app.game.map_data):
		_reject_world()
		return
	_deploy()
	_world_ready = true
	_loaded.rpc_id(1, ticket, _local_nick())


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


func _can_play() -> bool:
	if placement.active:
		return false
	if mode == SOLO:
		return true
	if not _active:
		return false
	return mode == HOST or _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _local_result(accepted: bool) -> bool:
	if accepted and mode == HOST:
		_queue_sync()
	return accepted


# A skill's button ID stays the same at the next level. Even another
# branch or a newly earned discount can change its price before release.
func training_terms(seat: int, branch: int) -> PackedInt64Array:
	if branch < 0 or branch >= Game.Chronicle.SKILLS.size():
		return PackedInt64Array() # An era choice already encodes its turn.
	var p: Dictionary = app.game.s.f[seat]
	return PackedInt64Array([p.skills[branch], Game.Chronicle.cost(p, branch)])


func training_pending(branch: int) -> bool:
	if mode != CLIENT or not _pending_training.has(branch):
		return false
	var pending: Dictionary = _pending_training[branch]
	# Unrelated snapshots must not unlock a second click. Expire a lost
	# request too, since legacy hosts can silently drop excess commands.
	if (app.game.s.f[app.me].skills[branch] == pending.level
			and Time.get_ticks_msec() < pending.until):
		return true
	_pending_training.erase(branch)
	return false


func play(kind: int, i: int, opt: int = 0, terms := PackedInt64Array()) -> bool:
	if not _can_play() or not _valid_command(kind, i, opt):
		return false
	if kind == Game.TRAIN:
		var live := training_terms(app.me, i)
		if training_pending(i) or (not terms.is_empty() and terms != live):
			return false
		terms = live
	elif kind == Game.RELIEF:
		if terms.is_empty() or terms != Game.Relief.offer(app.game, app.me, i).get("terms", PackedInt64Array()):
			return false
	elif kind == Game.ATTACK:
		var live: Dictionary = app.game.checked_march(app.me, i, opt, terms)
		if not live:
			return false
		terms = app.game.march_terms(i, live)
	elif kind == Game.TREATY:
		terms = app.game.treaties.terms(app.game, app.me, i, opt)
	if mode == CLIENT:
		var sent := rpc_id(1, &"_command", kind, i, opt, terms) == OK
		if sent and kind == Game.TRAIN and not terms.is_empty():
			_pending_training[i] = {"level": terms[0], "until": Time.get_ticks_msec() + CONNECT_TIMEOUT_MS}
		return sent
	return _local_result(app.game.act(app.me, kind, i, opt, terms))


func _valid_command(kind: int, i: int, opt: int = 0, seat := -1) -> bool:
	if kind == Game.TREATY:
		return i >= 0 and i < app.game.seats and opt >= 0 and opt <= app.game.treaties.LAST
	if kind == Game.MUSTER:
		return i >= 0 and i < Game.Muster.PLANTS.size() and opt >= 0 and opt <= Game.Muster.AUTO_OFF
	if kind == Game.TRAIN:
		var f: int = app.me if seat < 0 else seat
		return opt == 0 and f >= 0 and f < app.game.seats and Game.Chronicle.available(app.game.s.f[f], i)
	if kind == Game.NAVAL:
		return i >= 0 and i < 3 and opt == 0
	if kind == Game.PICK or kind == Game.PIN:
		return i >= 0 and i < Game.CARDS.size()
	if kind == Game.GUARD:
		return i == 0 and opt in [0, 1]
	if kind == Game.RELIEF:
		return opt == 0 and i >= 0 and i < app.game.s.who.size()
	if kind == Game.ATTACK and opt not in [0, 1, 2, Game.SIEGE]:
		return false
	# SETTLE and MOVE require a world position. Only the host chooses the site ID.
	return (
		i >= 0
		and i < app.game.s.who.size()
		and kind in [Game.BUILD, Game.ATTACK, Game.MILITIA]
	)


func play_found(point: Vector2, from: int = -1) -> bool:
	if not _can_play() or not _valid_found(app.me, point, from):
		return false
	if mode == CLIENT:
		return rpc_id(1, &"_found", point, from) == OK
	return _local_result(app.game.found(app.me, point, from))


func _valid_found(seat: int, point: Vector2, from: int) -> bool:
	# index_of rejects non-finite points and the open right and bottom edges.
	if app.game.frontier.grid.index_of(point) < 0:
		return false
	# The simulation decides whether the player's own capital may still move.
	var owners: Array = app.game.s.who
	return from == -1 or (
		from >= 0 and from < owners.size() and from != Rules.BEACON and owners[from] == seat
	)


func play_work(kind: int, point: Vector2) -> bool:
	if not _can_play() or not _valid_work(kind, point):
		return false
	if mode == CLIENT:
		return rpc_id(1, &"_work", kind, point) == OK
	return _local_result(app.game.work(app.me, kind, point))


func play_upgrade(index: int) -> bool:
	if not _can_play() or Game.Works.upgrade_quote(app.game, app.me, index).err:
		return false
	if mode == CLIENT:
		return rpc_id(1, &"_upgrade", index) == OK
	return _local_result(Game.Works.upgrade(app.game, app.me, index))


func _valid_work(kind: int, point: Vector2) -> bool:
	return kind >= 1 and kind < Game.Works.NAMES.size() and app.game.frontier.grid.index_of(point) >= 0


func play_claim(points: PackedVector2Array, terms := PackedInt64Array()) -> bool:
	if not _can_play() or not _valid_claim(points):
		return false
	if terms.is_empty():
		var frontier = app.game.frontier
		terms = frontier.terms(frontier.preview(app.game, app.me, points))
	if terms.size() != 6:
		return false
	if mode == CLIENT:
		return rpc_id(1, &"_claim", points, terms) == OK
	return _local_result(app.game.claim(app.me, points, terms))


func _valid_claim(points: PackedVector2Array) -> bool:
	if points.size() < 2 or points.size() > 192:
		return false
	var grid = app.game.frontier.grid
	var limit := Vector2(grid.W * grid.STEP + 160, grid.H * grid.STEP + 160)
	for p in points:
		if not p.is_finite() or p.x < -160 or p.x > limit.x or p.y < -160 or p.y > limit.y:
			return false
	return true


# All orders spend the same per-peer budget before validating their payload.
func _accept_command(id: int) -> bool:
	if mode != HOST or not _active or placement.active or id not in _seats or id == 1:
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


func _remote_result(id: int, accepted: bool):
	if accepted:
		_queue_sync()
	else:
		_denied.rpc_id(id)


@rpc("any_peer", "call_remote", "reliable")
func _command(kind: int, i: int, opt: int, terms: PackedInt64Array):
	var id := multiplayer.get_remote_sender_id()
	if not _accept_command(id) or not _valid_command(kind, i, opt, _seats[id]):
		return
	if kind == Game.TREATY and terms != app.game.treaties.terms(app.game, _seats[id], i, opt):
		_denied.rpc_id(id)
		return
	# Older protocol 9 clients send an empty offer for skill purchases.
	if kind == Game.TRAIN and not terms.is_empty() and terms != training_terms(_seats[id], i):
		_denied.rpc_id(id)
		return
	if kind in [Game.ATTACK, Game.RELIEF]:
		if terms.is_empty() or not app.game.act(_seats[id], kind, i, opt, terms):
			_denied.rpc_id(id, true)
			return
		_queue_sync()
	else:
		_remote_result(id, app.game.act(_seats[id], kind, i, opt))


@rpc("any_peer", "call_remote", "reliable")
func _found(point: Variant, from: Variant):
	var id := multiplayer.get_remote_sender_id()
	if not _accept_command(id) or not point is Vector2 or not from is int:
		return
	var seat: int = _seats[id]
	if not _valid_found(seat, point, from):
		return
	_remote_result(id, app.game.found(seat, point, from))


@rpc("any_peer", "call_remote", "reliable")
func _upgrade(index: Variant):
	var id := multiplayer.get_remote_sender_id()
	if not _accept_command(id) or not index is int:
		return
	_remote_result(id, Game.Works.upgrade(app.game, _seats[id], index))


@rpc("any_peer", "call_remote", "reliable")
func _work(kind: Variant, point: Variant):
	var id := multiplayer.get_remote_sender_id()
	if not _accept_command(id) or not kind is int or not point is Vector2 or not _valid_work(kind, point):
		return
	_remote_result(id, app.game.work(_seats[id], kind, point))


@rpc("any_peer", "call_remote", "reliable")
func _claim(points: Variant, terms: Variant):
	var id := multiplayer.get_remote_sender_id()
	if not _accept_command(id) or not points is PackedVector2Array or not _valid_claim(points):
		return
	if not terms is PackedInt64Array or terms.size() != 6:
		return
	_remote_result(id, app.game.claim(_seats[id], points, terms))


@rpc("authority", "call_remote", "reliable")
func _denied(march: bool = false):
	if mode == CLIENT:
		if not march:
			_pending_training.clear()
		app.toast(L.t("battle.recheck" if march else "network.order_expired_or_unavailable"))


# One poll can deliver orders from several people. Coalesce their snapshots
# while still allowing an explicit sync() after every simulation tick.
func _queue_sync():
	if not _queued:
		_queued = true
		_flush.call_deferred()


func _flush():
	if _queued:
		sync()


# Acquired cards determine the country's public appearance. The current
# draft, pinned card, resources and orders of preference stay private.
func _public_countries(source: Array) -> Array:
	var countries := []
	for country in source:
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
				"cards": country.cards.duplicate(),
				"choices": country.choices,
				"skills": country.skills.duplicate(),
				"charters": country.charters.duplicate(),
				"era": country.era,
				"tech": 0,
				"gold": 0,
				"naval": 0,
				"carry": [0, 0, 0],
				"civic": 0,
				"harvest": [0, 0]
			}
		)
	return countries


# Values follow the owner's ships, then their camps, in snapshot order.
# Movement and another player's arrivals don't trigger private updates.
static func _receipts(state: Dictionary, seat: int) -> PackedInt64Array:
	var values := PackedInt64Array()
	for ship in state.fleet:
		if ship.f == seat:
			values.append(ship.cargo)
			values.append(ship.pay)
			values.append(ship.paid_on)
	for camp in state.nomads:
		if camp.host == seat:
			values.append(camp.paid)
	return values


func _private_update(seat: int) -> Dictionary:
	# Keep personal changes separate from the compressed public broadcast.
	# A trust row costs one byte per partner, and only changes on interaction.
	var state: Dictionary = app.game.s
	var mine: Dictionary = state.f[seat].duplicate()
	mine.trust = PackedByteArray()
	for partner in state.f.size():
		if partner != seat:
			mine.trust.append(100 + state.relations[World.edge(seat, partner)])
	mine.receipts = _receipts(state, seat)
	mine.offers = {}
	var offers: Dictionary = state.offers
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


func _plot_changes(plots: Dictionary) -> Dictionary:
	var changes := {}
	for i in plots:
		if _sent_plots.get(i) != plots[i]:
			changes[i] = plots[i]
	for i in _sent_plots:
		if not plots.has(i):
			changes[i] = null  # Remove the override and restore the original site.
	if not changes.is_empty():
		_sent_plots = plots.duplicate(true)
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
	state.erase("relations")
	# The map shows a laden ship, not its value or the actual deposit.
	state.fleet = []
	for ship in source.fleet:
		state.fleet.append(ship.merged({"cargo": int(ship.cargo > 0), "pay": 0, "paid_on": -10}, true))
	state.nomads = []
	for camp in source.nomads:
		state.nomads.append(camp.merged({"paid": 0}, true))
	# No late joins. Public colours and the pixel flags are immutable after
	# deployment, so send them with the first snapshot only.
	if not _sent_names.is_empty():
		state.erase("colors")
		state.erase("flags")
	if source.names == _sent_names:
		state.erase("names")
	else:
		_sent_names = source.names.duplicate()
	var works: Array = source.get("works", [])
	if works == _sent_works:
		state.erase("works")
	else:
		# Ownership and supply links can change in place without changing count.
		_sent_works = works.duplicate(true)
	state.f = _public_countries(source.f)
	state.land = _land_changes(source.land, source.land_rev)
	state.villages = _village_changes(source)
	state.plots = _plot_changes(source.plots)
	state.claims = _claim_changes(source.claims)
	return state


func sync():
	_queued = false
	if mode != HOST or not _active or placement.active or humans < 2:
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


func _restore_plots(state: Dictionary, previous: Dictionary) -> bool:
	var count: int = state.who.size()
	var changes = state.get("plots")
	if not changes is Dictionary or changes.size() > count:
		return false
	if changes.is_empty():
		state.plots = previous
		return true
	var plots := previous.duplicate()
	var grid = app.game.frontier.grid
	for i in changes:
		if not i is int or i < 0 or i >= count or i == Rules.BEACON:
			return false
		var entry = changes[i]
		if entry == null:
			if not plots.erase(i):
				return false
			continue
		if (
			not entry is Array
			or entry.size() != 2
			or not entry[0] is Vector2
			or grid.site(grid.index_of(entry[0])) < 0
			or not entry[1] is int
			or entry[1] < 0
			or entry[1] >= count
			or entry[1] == Rules.BEACON
			or (entry[1] == i) != (i in app.game.map_data.capitals)
		):
			return false
		plots[i] = entry
	state.plots = plots
	return true


func _valid_works(works: Variant, sites: int) -> bool:
	if not works is Array:
		return false
	var grid = app.game.frontier.grid
	for item in works:
		# A lost or disconnected worksite can have no owner or supplying town.
		if (
			not item is Dictionary
			or not item.get("kind") is int
			or not item.get("pos") is Vector2
			or not _valid_work(item.kind, item.pos)
			or not item.get("launch") is Vector2
			or grid.index_of(item.launch) < 0
			or not item.get("f") is int
			or item.f < -1
			or item.f >= app.game.seats
			or not item.get("home") is int
			or item.home < -1
			or item.home >= sites
			or item.home == Rules.BEACON
			or not item.get("start") is int
			or item.start < 0
			or not item.get("end") is int
			or item.end < item.start
			or (item.has("keep_end") and (
				not item.get("upgrade_end") is int or not item.keep_end is int
				or item.keep_end < item.upgrade_end + Game.Works.KEEP_TIME
			))
			or (item.has("upgrade_end") and (
				item.kind != Game.Works.FORT or not item.upgrade_end is int
				or item.upgrade_end < item.end + Game.Works.UPGRADE_TIME
			))
		):
			return false
	return true


static func _valid_wars(wars: Variant, tick: int, seats: int, peace := Rules.DEFAULT_PEACE) -> bool:
	if not wars is Dictionary or wars.size() > seats * (seats - 1) / 2:
		return false
	for pair in wars:
		var pact = wars[pair]
		if not pact is Array or pact.size() != 3:
			return false
		for index in 2:
			if not pact[index] is int or pact[index] < 0 or pact[index] >= seats:
				return false
		if not pact[2] is int or pact[2] < peace or pact[2] > tick:
			return false
		if not pair is int or pact[0] == pact[1] or pair != Game.World.edge(pact[0], pact[1]):
			return false
	return true


static func _valid_aftermath(recent: Variant, tick: int, sites: int, seats: int) -> bool:
	if not recent is Array or recent.size() > sites * Game.AFTERMATH_TIME:
		return false
	for item in recent:
		if not item is Dictionary or not item.get("won") is bool:
			return false
		if not item.get("time") is int or item.time > tick or tick - item.time >= Game.AFTERMATH_TIME or item.time < 0:
			return false
		for key in ["attacker", "defender", "source", "target"]:
			var size := sites if key in ["source", "target"] else seats
			if not item.get(key) is int or item[key] < 0 or item[key] >= size:
				return false
		if not item.get("loot") is int or item.loot not in [0, 1] or (item.loot and not item.won):
			return false
	return true


func _restore_update(state: Dictionary) -> bool:
	var old: Dictionary = app.game.s
	var expected: int = app.game.frontier.grid.COUNT
	if (
		state.has("relations") or state.has("offers")
		or not state.get("t") is int or state.t < 0
		or not state.get("who") is Array
		or state.who.size() != old.who.size()
		or not _valid_wars(state.get("wars", {}), state.t, app.game.seats, app.game.peace_until)
		or not _valid_aftermath(state.get("aftermath", []), state.t, old.who.size(), app.game.seats)
		or not state.get("f") is Array
		or state.f.size() != app.game.seats
		or not state.get("villages") is Dictionary
		or not state.get("land") is Dictionary
		or not state.get("claims") is Array
		or not state.get("sides") is Array
		or state.sides.size() != app.game.seats
		or state.get("team_mode", -1) != team_mode
		or state.get("teams") != (team_mode != Game.FREE_FOR_ALL)
	):
		return false
	for seat in app.game.seats:
		var p = state.f[seat]
		if (not p is Dictionary or not p.get("cards") is Array or p.cards.size() != Game.CARDS.size()
			or not p.get("skills") is Array or p.skills.size() != 3 or not Game.Chronicle.valid(p)
			or not p.get("era") is int or p.era < 0 or not p.get("choices") is int or p.choices < 0):
			return false
		var expected_side: int = seat if team_mode == Game.FREE_FOR_ALL else seat % 2 if team_mode == Game.TWO_TEAMS else int(seat >= player_limit)
		if state.sides[seat] != expected_side:
			return false
	if _active:
		if state.has("colors") or state.has("flags"):
			return false
		state.colors = old.colors
		state.flags = old.flags
	elif not Heraldry.valid(state.get("colors"), state.get("flags"), app.game.seats):
		return false
	if state.has("names"):
		if not state.names is Array or state.names.size() != app.game.seats:
			return false
		for nickname in state.names:
			if not nickname is String or Game.clean_name(nickname) != nickname:
				return false
	elif _active:
		state.names = old.names
	else:
		return false
	if not _restore_plots(state, old.plots):
		return false
	if not state.has("works"):
		state.works = old.get("works", [])
	elif not _valid_works(state.works, old.who.size()):
		return false
	if not app.game.nomads.valid(state.get("nomads"), app.game):
		return false
	if not app.game.fleet.valid(state.get("fleet"), app.game, state.works):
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


func _restore_private(state: Dictionary, changes: Dictionary) -> bool:
	var old: Dictionary = app.game.s
	var seat: int = app.me
	if changes.has("trust"):
		var trust = changes.trust
		if not trust is PackedByteArray or trust.size() != state.f.size() - 1:
			return false
		state.relations = {}
		for partner in state.f.size():
			if partner == seat:
				continue
			var score: int = trust[partner if partner < seat else partner - 1]
			if score > 200:
				return false
			state.relations[World.edge(seat, partner)] = score - 100
	else:
		state.relations = old.relations

	var values = changes.receipts if changes.has("receipts") else _receipts(old, seat)
	if not values is PackedInt64Array:
		return false
	var i := 0
	for ship in state.fleet:
		if ship.pay != 0 or ship.paid_on != -10 or ship.cargo > 1:
			return false
		if ship.f != seat:
			continue
		if (i + 3 > values.size() or values[i] < 0 or values[i + 1] < 0
			or int(values[i] > 0) != ship.cargo or values[i + 2] < -10 or values[i + 2] > state.t):
			return false
		ship.cargo = values[i]
		ship.pay = values[i + 1]
		ship.paid_on = values[i + 2]
		i += 3
	for camp in state.nomads:
		if camp.paid != 0:
			return false
		if camp.host != seat:
			continue
		if i >= values.size() or values[i] < 0 or values[i] > 2:
			return false
		camp.paid = values[i]
		i += 1
	if i != values.size():
		return false

	state.offers = changes.offers if changes.has("offers") else old.offers
	for key in ["offers", "trust", "receipts"]:
		changes.erase(key)
	var mine: Dictionary = old.f[seat].duplicate()
	mine.merge(changes, true)
	if not Game.Chronicle.valid(mine):
		return false
	if not Game.Muster.valid(mine.get("production")) or not mine.get("artillery") is int or mine.artillery < 0:
		return false
	state.f[seat] = mine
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
		or (not _active and not changes.has_all(["offers", "cards", "hand", "trust", "receipts"]))
	):
		_reject_world()
		return
	var raw := packet.decompress(size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != size:
		_reject_world()
		return
	var state = bytes_to_var(raw)
	if not state is Dictionary or not _restore_update(state) or not _restore_private(state, changes):
		_reject_world()
		return
	if placement.active:
		var starts := PackedVector2Array()
		for seat in app.game.seats:
			var town: int = app.game.capital(seat)
			if not state.plots.has(town):
				_reject_world()
				return
			starts.append(state.plots[town][0])
		if not placement.valid(app.game, starts, true):
			_reject_world()
			return
	_sequence = sequence
	_deadline = 0
	humans = amount
	bot_count = app.game.seats - humans
	var plots_changed: bool = state.plots != app.game.s.plots
	app.game.s = state
	if plots_changed:
		app.game.apply_plots()
	if not _active:
		preparing = false
		_active = true
		app.speed = 1
		app.running = true
		app.close_menu()
		placement.close(app, true)


func _relay_lost(transport: MultiplayerPeer):
	if mode == HOST and _peer == transport:
		leave()
		app.disconnected(L.t("directory.lost"))


func _failed():
	if mode == CLIENT:
		leave()
		app.disconnected(L.t("network.can_t_join_check_the_ip"))


func _lost():
	if mode == CLIENT:
		leave()
		app.disconnected(L.t("network.lost_connection_to_the_host"))
