extends SceneTree
## Loopback fixture: -- host|client <people> [bots [scale]]. Scale 1 uses
## the classic map. Every other scale is generated and sent by the host.
const MatchLink = preload("res://net.gd")
const Delta = preload("res://../tools/net_delta_check.gd")
const Game = preload("res://game.gd")
const Rules = preload("res://match_rules.gd")
const SEED := 987
const TIMEOUT_MS := 45000


# Test-only comparison for the two-player relocation scenario. Each side
# records its local road graph before moving and after the caravan arrives.
class Geometry:
	extends Node
	var expected := []
	var received := []

	func record(game):
		var data := [game.s.plots, game.positions, game.adj, game.new_roads, game.new_ferries]
		if multiplayer.is_server():
			expected.append(data.duplicate(true))
		else:
			submit.rpc_id(1, data)

	@rpc("any_peer", "call_remote", "reliable")
	func submit(data: Array):
		if multiplayer.is_server():
			received.append(data)


var net = MatchLink.new()
var game = Game.new(SEED)
var me := 0
var nickname := ""
var options := {}
var running := false
var speed := 1
var test_host := false
var players := 0
var bots := 0
var scale := 1
var use_beacon := false
var format := 0
var move_capital := false
var capital_sent := false
var started := -1
var sent := false
var picked := false
var seen_all := false
var confirmed := false
var done := false
var targets := []
var requested := Vector2.ZERO
var geometry: Geometry
var move_sent := false
var moved := false
var stress := false
var returning := false
var original_peer := 0
var saw_vacancy := false
var reconnected := false
var leave_at := 0
var return_at := 0
var traffic_bytes := 0
var traffic_packets := 0
var pact_stage := 0
var before_gift := 0


func fail(msg: String):
	if not done:
		printerr("FAIL seat %d tick %d: %s" % [me, game.s.t, msg])
		done = true
		quit(1)


func toast(msg):
	fail("unexpected notice: " + msg)


func disconnected(msg):
	if test_host or not confirmed:
		fail("early disconnect: " + msg)
		return
	print("PASS host disconnect ", msg)
	done = true
	quit(0)


func lobby_matches() -> bool:
	return (
		net.humans == players
		and net.player_limit == players
		and net.bot_count == bots
		and net.map_scale == scale
		and net.map_kind == ("classic" if scale == 1 else "wall")
		and net.map_name == ("" if scale == 1 else "LAN Test")
		and net.beacon == use_beacon
		and net.team_mode == format
		and not net.status.is_empty()
	)


func nick(seat: int) -> String:
	return "Волна%d" % seat if seat % 2 == 0 else "Island%d" % seat


func receive_world(payload: Dictionary) -> bool:
	if running or test_host or not lobby_matches() or me < 1 or me >= players:
		fail("missing or incorrect lobby settings before map transfer")
		return false
	if returning and (not reconnected or me != players - 2):
		fail("returning guest did not receive the next free lobby seat")
		return false
	var world := Game.World.new()
	if not world.load_wire(payload):
		return false
	game = Game.new(SEED, world)
	nickname = "  " + nick(me) + "\n"
	return true


func close_menu():
	assert(lobby_matches() and game.seats == players + bots)
	assert(game.s.beacon == use_beacon)
	assert(game.s.team_mode == format and game.s.teams == (format != 0))
	for f in game.seats:
		assert(game.allied(f, 0) == (f < players if format == Game.COOP else f % 2 == 0 if format == Game.TWO_TEAMS else f == 0))
	assert(game.s.f.size() == game.seats and game.s.who.size() == Rules.towns(scale) + 1)
	assert(game.s.land.size() == 280 * 160 * scale * scale)
	assert(game.s.names.size() == game.seats and game.s.plots.is_empty())
	assert(net.Heraldry.valid(game.s.colors, game.s.flags, game.seats) and game.s.colors[0] == 14)
	if not test_host:
		assert(game.s.relations.size() == game.seats - 1)
	for f in game.seats:
		assert(game.s.names[f] == (nick(f) if f < players else ""))
		var banner := ("0f03" if f == 0 else "0701").repeat(120).hex_decode()
		assert(game.s.flags[f] == (banner if f < players else PackedByteArray()))
		assert(game.country(f) == (nick(f) if f < players else game.title(game.capital(f))))
	print("START seat %d, map %s, people %d, bots %d" % [me, net.map_kind, players, bots])


func _initialize():
	call_deferred("_begin")


func _begin():
	var args := OS.get_cmdline_user_args()
	test_host = args[0] == "host"
	options = {"color": 14 if test_host else -1, "flag": ("0f03" if test_host else "0701").repeat(120)}
	players = int(args[1])
	bots = int(args[2]) if args.size() > 2 else 0
	scale = int(args[3]) if args.size() > 3 else 1
	use_beacon = bots == 1 or scale == 6
	if players == 4:
		format = Game.TWO_TEAMS
	elif players == 2 and bots == 2:
		format = Game.COOP
	move_capital = players == 2 and bots == 1 and scale == 1
	stress = args.size() > 4
	returning = stress and args[4] == "returning"
	Game.L.select("ru" if test_host else "en")
	net.app = self
	root.add_child(net)
	if players == 2 and bots == 0 and scale == 1:
		geometry = Geometry.new()
		geometry.name = "Geometry"
		root.add_child(geometry)
	if test_host:
		nickname = nick(0)
		var world := Game.World.new()
		if scale == 1:
			world = Game.World.new(players + bots)
		else:
			var terrain := Game.World.make_tiles("wall", SEED, 55)
			assert(world.configure("wall", SEED, "LAN Test", terrain, [], scale, players + bots))
		game = Game.new(SEED, world)
		game.s.beacon = use_beacon
		assert(game.set_teams(format, players))
		if scale == 9:
			Delta.run(game)
		assert(not net.host(1, players + bots - 1, "127.0.0.1"))
		assert(not net.host(players, bots + 1, "127.0.0.1"))
		assert(not net.host(players, -1, "127.0.0.1"))
		assert(net.host(players, bots, "127.0.0.1"))
		assert(net.humans == 1 and net.bots().size() == bots)
		assert(net.can_start())
		print("READY host")
	else:
		assert(not net.join("invalid address"))
		assert(net.join("127.0.0.1"))
	started = Time.get_ticks_msec()


func check_stress_lobby():
	if test_host:
		assert(net.bots().is_empty() and net.bot_count == 0 and net.player_limit == players)
		if net.humans == players - 1 and original_peer == 0:
			original_peer = net._seats.find_key(1)
			assert(original_peer > 1)
		elif original_peer and net.humans == players - 2 and not saw_vacancy:
			assert(not net._seats.has(original_peer) and net._seats.values() == range(players - 2))
			saw_vacancy = true
			print("PASS lobby vacancy at 14/16, no bot")
		elif saw_vacancy and net.humans == players - 1 and not reconnected:
			assert(net._seats.find_key(1) != original_peer)
			reconnected = true
			print("PASS lobby reconnect at 15/16, seats compacted")
		elif net.humans == players:
			assert(reconnected and net._seats.size() == players)
			print("PASS lobby quorum 16/16, zero bots")
		return
	assert(not net.start_game())
	if net.mode == MatchLink.CLIENT:
		assert(not net.play_found(Vector2(130, 130)))
	if not returning or reconnected:
		return
	var now := Time.get_ticks_msec()
	if return_at:
		if now >= return_at:
			assert(net.join("127.0.0.1"))
			reconnected = true
	elif me == 1 and not original_peer:
		original_peer = net.multiplayer.get_unique_id()
		print("READY returning")
	elif net.humans == players - 1:
		if not leave_at:
			leave_at = now + 400
		elif now >= leave_at:
			net.leave()
			return_at = now + 1500


func measure_tick():
	# Flush earlier orders/ACKs before measuring a real server broadcast.
	# These are ENet counters across all guests, including private payloads.
	var link: ENetConnection = net._peer.host
	link.flush()
	link.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
	link.pop_statistic(ENetConnection.HOST_TOTAL_SENT_PACKETS)
	game.tick([])
	if game.s.t == Game.FIRST:
		assert(game.act(0, Game.TREATY, 1, 3))
	net.sync()
	link.flush()
	var size := int(link.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA))
	var packets := int(link.pop_statistic(ENetConnection.HOST_TOTAL_SENT_PACKETS))
	if game.s.t < 12:
		return
	var residents := 0
	for i in game.s.who.size():
		if i != Game.BEACON and game.s.who[i] != -1:
			residents += int(game.s.villages[i].n)
	assert(residents >= 200 and size > 0 and packets > 0)
	if game.s.t in [12, 15, Game.FIRST]:
		print(
			(
				"ENet t=%d, residents=%d, %d B to %d peers in %d packets (%.1f B/peer)"
				% [game.s.t, residents, size, players - 1, packets, float(size) / (players - 1)]
			)
		)
	if game.s.t > 15 and game.s.t <= 20:
		traffic_bytes += size
		traffic_packets += packets
	if game.s.t == 20:
		print(
			(
				"ENet t=16..20, residents=%d, %d B, %d packets (%.1f B/peer/tick)"
				% [residents, traffic_bytes, traffic_packets, float(traffic_bytes) / (5 * (players - 1))]
			)
		)


func free_point(from: int = -1) -> Vector2:
	var origin: Vector2 = game.positions[game.capital(me) if from == -1 else from]
	var grid = game.frontier.grid
	for radius in [78, 96, 54, 126, 154, 210, 270]:
		for n in 24:
			var cell: int = grid.index_of(origin + Vector2.from_angle(TAU * n / 24.) * radius)
			if grid.site(cell) < 0:
				continue
			var point: Vector2 = grid.center(cell)
			if point in game.map_data.sites or point in game.positions:
				continue
			var offer: Dictionary = game.plot(me, point, from)
			if offer.err == "" and offer.time <= Game.FIRST:
				return point
	fail("no free point found for settlement or relocation")
	return Vector2.INF


func send_found():
	var home: int = game.capital(me)
	var other: int = game.capital((me + 1) % players)
	var grid = game.frontier.grid
	requested = free_point()
	assert(not net.play(Game.SETTLE, 1) and not net.play(Game.MOVE, 1, home))
	assert(not net.play_found(Vector2(NAN, 0)) and not net.play_found(Vector2(1, INF)))
	assert(not net.play_found(Vector2(-1, 0)))
	assert(not net.play_found(Vector2(grid.W * grid.STEP, 0)))
	assert(not net.play_found(Vector2(0, grid.H * grid.STEP)))
	assert(not net.play_found(requested, -2) and not net.play_found(requested, game.s.who.size()))
	assert(not net.play_found(requested, other))
	assert(not net.play(Game.GUARD, 0, 2) and not net.play(Game.GUARD, 1, 1))
	assert(game.s.f[me].guard)
	if me == 1:
		assert(net.play(Game.GUARD, 0, 0))
	if geometry and not test_host:
		# Exercise the server guards independently of play() and play_found().
		net._command.rpc_id(1, Game.SETTLE, game.adj[home][0], 0, PackedInt64Array())
		net._command.rpc_id(1, Game.MOVE, 1, home, PackedInt64Array())
		net._found.rpc_id(1, Vector2(NAN, 0), -1)
		net._found.rpc_id(1, requested, other)
		net._found.rpc_id(1, requested, "0")
	assert(net.play_found(requested))
	sent = true


func check_first_deal():
	if players == 4:
		Delta.check_recipient(game, me)
	assert(game.s.plots.size() == players + int(move_capital))
	targets.resize(players)
	targets.fill(-1)
	for site in game.s.plots:
		if move_capital and site == game.capital(1):
			var shifted: Vector2 = game.map_data.sites[site] + Vector2(12, -6)
			assert(game.s.plots[site] == [shifted, site] and game.positions[site] == shifted)
			assert(game.s.land[game.frontier.grid.index_of(shifted)] == 2)
			continue
		var owner: int = game.s.who[site]
		assert(owner >= 0 and owner < players and targets[owner] == -1)
		targets[owner] = site
	for f in players:
		var site: int = targets[f]
		var home: int = game.capital(f)
		assert(site >= 0 and game.s.who[site] == f and game.s.villages[site].born > 0)
		var position: Vector2 = game.positions[site]
		assert(position not in game.map_data.sites and (me != f or position == requested))
		assert(game.s.plots[site] == [position, home])
		assert(home in game.adj[site] and site in game.adj[home] and site in game.connected(f))
		assert(game.s.land[game.frontier.grid.index_of(position)] == f + 1)
		assert(game.country(f) == nick(f))
	if not test_host:
		for f in game.seats:
			if f != me:
				var rival = game.s.f[f]
				assert(rival.hand.is_empty() and rival.w == 0 and rival.g == 0)
				assert(rival.gold == 0 and rival.u == 0 and rival.draft == 0 and rival.auto == -1)
				assert(not rival.has("guard"))
		assert(game.s.offers.size() == int(me == 1 and game.seats >= 3))
	var mine = game.s.f[me]
	assert(mine.hand.size() == 3)
	assert(mine.guard == (me != 1))
	if me == 1:
		assert(net.play(Game.GUARD, 0, 1))
	if geometry:
		geometry.record(game)
	picked = true
	var card: int = 7 if geometry and me == 1 else mine.hand[1]
	assert(net.play(Game.PICK, card, mine.draft))


func check_move() -> bool:
	if moved:
		return true
	var old: int = targets[1]
	if game.s.t == Game.FIRST:
		if not test_host:
			if not move_sent:
				assert(game.s.f[1].move == 1)
				requested = free_point(old)
				assert(net.play_found(requested, old))
				move_sent = true
			return false
		if game.s.jobs.is_empty():
			return false
		var job: Dictionary = game.s.jobs[0]
		assert(job.kind == Game.MOVE and job.a == old and job.f == 1)
		for t in range(game.s.t, job.end):
			game.tick([])
		net.sync()
	assert(game.s.who[old] == -1 and not game.s.plots.has(old))
	assert(game.positions[old] == game.map_data.sites[old])
	assert(game.s.plots.size() == 2 and game.s.f[1].move == 0)
	# The chosen card, including the guest's relocation card, is now public.
	# Details of the draft and the other player's balance remain private.
	assert(game.s.f[1].cards[7] == 1 and game.s.f[0].cards.count(1) == 1)
	if not test_host:
		assert(game.s.f[0].hand.is_empty() and game.s.f[0].w == 0 and game.s.f[0].draft == 0)
	for site in game.s.plots:
		if site != targets[0]:
			assert(game.s.who[site] == 1 and game.positions[site] not in game.map_data.sites)
			assert(test_host or game.positions[site] == requested)
			assert(game.s.plots[site][1] in game.adj[site])
	geometry.record(game)
	moved = true
	return true


# Two real peers negotiate, tear down their pact, then send the highest
# command ID. No timer sleeps, simulated bot decisions or direct RPC calls.
func check_treaties() -> bool:
	if pact_stage >= 3:
		return true
	var t = game.treaties
	var id = game.edge(0, 1)
	var offer = game.s.offers.get(id, [])
	if test_host:
		if not offer or offer[0] != 1:
			return false
		if pact_stage == 0:
			assert(offer[3] == t.ALLIANCE and net.play(Game.TREATY, 1, t.ACCEPT))
			assert(game.peace(0, 1) and not game.allied(0, 1))
			pact_stage = 1
			return false
		assert(offer[3] == t.GOLD_GIFT and not id in game.s.alliances and game.peace(0, 1))
		var balance: int = game.s.f[0].gold
		assert(net.play(Game.TREATY, 1, t.ACCEPT) and game.s.f[0].gold == balance + 3)
		pact_stage = 3
		return true
	if pact_stage == 0:
		assert(offer[3] == t.GIFT and net.play(Game.TREATY, 0, t.DECLINE))
		assert(net.play(Game.TREATY, 0, t.ALLIANCE))
		pact_stage = 1
	elif pact_stage == 1 and id in game.s.alliances:
		assert(game.peace(0, 1) and t.support(game, 1) == 1)
		assert(net.play(Game.TREATY, 0, t.DISSOLVE))
		before_gift = game.s.f[1].gold
		assert(before_gift >= 3 and net.play(Game.TREATY, 0, t.GOLD_GIFT))
		pact_stage = 2
	elif pact_stage == 2 and game.s.f[1].gold == before_gift - 3:
		assert(id in game.s.truce and not id in game.s.alliances and not offer)
		assert(game.s.f[0].gold == 0 and t.support(game, 1) == 0)
		pact_stage = 3
		print("PASS alliance, notice, gold and private balances")
		return true
	return false


func _process(_dt):
	if started < 0 or done:
		return false
	if Time.get_ticks_msec() - started > (110000 if stress else TIMEOUT_MS):
		fail("timeout, connected %d/%d, %s" % [net.humans, players, net.status])
		return true
	if net.preparing:
		assert(not running and game.s.t == 0 and not net.start_game())
		return false
	if stress and not running:
		check_stress_lobby()
	if test_host and not running:
		if net.humans < players:
			assert(net.can_start())
			return false
		assert(lobby_matches() and net.start_game())
		assert(net.bots().size() == bots and not net.start_game())
	if not running:
		return false
	if move_capital and me == 1 and not game.s.plots.has(game.capital(me)):
		if not capital_sent:
			var home: int = game.capital(me)
			assert(net.play_found(game.positions[home] + Vector2(12, -6), home))
			capital_sent = true
		return false
	if not sent:
		send_found()
	if test_host and game.s.jobs.size() == players and game.s.t == 0:
		assert(not game.s.f[1].guard)
		for job in game.s.jobs:
			assert(job.kind == Game.SETTLE and job.a == game.capital(job.f))
			assert(job.b in game.s.plots and game.positions[job.b] not in game.map_data.sites)
		if not stress:
			for t in game.s.next:
				game.tick([])
			# Guarantee a real relocation card in the guest's opening draft.
			if geometry and 7 not in game.s.f[1].hand:
				game.s.f[1].hand[2] = 7
			if game.seats >= 3:
				assert(game.act(0, Game.TREATY, 1, 3))
			if players == 4:
				Delta.install_receipts(game, game.s)
			net.sync()
	if stress and game.s.t < maxi(20, Game.FIRST):
		if test_host and (game.s.t > 0 or game.s.jobs.size() == players):
			measure_tick()
		return false
	if game.s.deal == 1 and not picked:
		check_first_deal()
	if picked and not game.s.f[me].hand and not seen_all:
		if players == 4:
			Delta.check_recipient(game, me)
		assert(game.s.f[me].guard)
		seen_all = true
		print("PASS seat ", me, " settled and picked ", game.s.f[me].cards)
		if me > 1:
			net.leave()
			done = true
			quit(0)
			return true
	# The last guest acknowledges the bot takeover with a real card command.
	# This makes the host wait for confirmation without a timing-based grace period.
	if seen_all and net.humans == 2:
		assert(net.bot_count == game.seats - 2)
		if move_capital and not check_treaties():
			return false
		if geometry and not check_move():
			return false
		if me == 1 and not confirmed:
			assert(net.play(Game.PIN, game.s.f[me].last))
			confirmed = true
		if test_host and game.s.f[1].pin >= 0:
			assert(game.s.f[1].guard)
			if geometry:
				assert(geometry.expected.size() == 2 and geometry.expected == geometry.received)
				print("PASS exact positions, roads and ferries before and after relocation")
			assert(net.bots().size() == game.seats - 2)
			for f in players:
				assert(game.s.f[f].hand.is_empty())
			net.leave()
			print("PASS server ", players)
			done = true
			quit(0)
			return true
	return false
