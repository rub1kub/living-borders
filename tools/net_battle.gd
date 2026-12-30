extends SceneTree
## Two real ENet processes: -- host 2 and -- client 2. Only the host advances
## time. All settlements, attacks and reinforcements use the normal order path.
const MatchLink = preload("res://net.gd")
const Game = preload("res://game.gd")
const SEED := 987
var defended_ground := PackedByteArray()
const LOOPBACK := "127.0.0.1"
const ROAD := [Vector2(320, 174), Vector2(486, 168), Vector2(540, 304)]


# Same reliable channel as MatchLink. Read each snapshot on the guest before
# the host advances again, even if several packets arrive in a single frame.
class Probe:
	extends Node
	signal received(state: Dictionary)
	var app

	@rpc("authority", "call_remote", "reliable")
	func sample(stage: String):
		var state: Dictionary = app.readout()
		if not app.respond(stage):
			app.fail("guest order rejected: " + stage)
			return
		submit.rpc_id(1, state)

	@rpc("any_peer", "call_remote", "reliable")
	func submit(state: Dictionary):
		if multiplayer.is_server() and multiplayer.get_remote_sender_id() == app.guest:
			received.emit(state)


var net = MatchLink.new()
var probe := Probe.new()
var game = Game.new(SEED, Game.World.new(2))
var me := 0
var nickname := ""
var running := false
var speed := 1
var is_host := false
var guest := 0
var deadline := 0
var confirmed := false
var stale_rejected := false
var done := false
var stage := "lobby"


func fail(message: String) -> bool:
	if not done:
		printerr("FAIL seat %d, %s, t=%d: %s" % [me, stage, game.s.t, message])
		done = true
		quit(1)
	return false


func toast(message):
	if not is_host and stage == "train once" and not stale_rejected and message == Game.L.t("network.order_expired_or_unavailable"):
		stale_rejected = true
		return
	fail("unexpected notice: " + message)


func disconnected(message):
	if is_host or not confirmed:
		fail("early disconnect: " + message)
		return
	done = true
	quit(0)


func _initialize():
	_begin.call_deferred()


func _begin():
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args[0] not in ["host", "client"] or args[1] != "2":
		fail("expected -- host|client 2")
		return
	is_host = args[0] == "host"
	nickname = "Север" if is_host else "South"
	Game.L.select("ru" if is_host else "en")
	net.app = self
	root.add_child(net)
	probe.app = self
	probe.name = "BattleProbe"
	root.add_child(probe)
	deadline = Time.get_ticks_msec() + 45000
	if is_host:
		game.s.beacon = false
		if not net.host(2, 0, LOOPBACK):
			fail(net.status)
			return
		print("READY host")
	elif not net.join(LOOPBACK):
		fail(net.status)


func _process(_dt):
	if done or not deadline:
		return false
	if Time.get_ticks_msec() > deadline:
		fail("timeout: " + net.status)
	elif is_host and not running and not net.preparing and net.humans == 2:
		guest = net._seats.find_key(1)
		if not net.start_game():
			fail("cannot start")
	return false


func receive_world(payload: Dictionary) -> bool:
	var world = Game.World.new()
	if me != 1 or is_host or net.beacon or not world.load_wire(payload):
		return false
	game = Game.new(SEED, world)
	return world.classic


func close_menu():
	if (
		net.humans != 2
		or net.bot_count
		or game.seats != 2
		or not game.map_data.classic
		or net.beacon
		or game.s.beacon
		or game.s.names != ["Север", "South"]
	):
		fail("expected a two-player Last Capital match on the classic map")
	elif is_host:
		run_battle.call_deferred()


func readout() -> Dictionary:
	var s = game.s
	var target: int = game.capital(1)
	return {
		"time": s.t,
		"wars": s.wars,
		"defence": game.defence(target),
		"jobs": s.jobs,
		"nomads": s.nomads,
		"reports": s.f[1].reports,
		"aftermath": s.get("aftermath", []),
		"guard": s.f[1].guard,
		"reserve": s.f[1].u,
		"orders": s.f[1].production,
		"gold": s.f[1].gold,
		"skills": s.f[1].skills,
		"alive": game.alive(1),
		"cities": s.who,
		"land": s.land,
		"revision": s.land_rev,
		"area": s.area,
		"events": s.log,
		"defeats": s.defeats,
		"winner": s.winner,
		"reason": s.reason
	}


func respond(label: String) -> bool:
	stage = label
	if me != 1 or is_host or game.s.f[0].has("guard") or game.s.f[0].has("production") or game.s.f[0].has("artillery"):
		return false
	match stage:
		"build barracks":
			var point := Game.Works.suggest(game, me, game.capital(me), Game.Works.BARRACKS)
			return point.is_finite() and net.play_work(Game.Works.BARRACKS, point)
		"recruit":
			return not net.play(Game.MUSTER, 3) and net.play(Game.MUSTER, Game.Muster.SQUAD)
		"train once":
			var terms: PackedInt64Array = net.training_terms(me, 1)
			if terms != PackedInt64Array([0, 6]) or not net.play(Game.TRAIN, 1, 0, terms):
				return false
			if not net.training_pending(1) or net.play(Game.TRAIN, 1):
				return false
			# Independent host check: replay the displayed price without the client latch.
			net._command.rpc_id(1, Game.TRAIN, 1, 0, terms)
		"training confirmed":
			return stale_rejected and not net.training_pending(1) and net.training_terms(me, 1) == PackedInt64Array([1, 12])
		"enable guard":
			return net.play(Game.GUARD, 0, 1)
		"disable guard":
			return net.play(Game.GUARD, 0, 0)
		"call guards":
			var target: int = game.capital(me)
			var order := Game.Relief.offer(game, me, target)
			return order and net.play(Game.RELIEF, target, 0, order.terms)
		"raise militia":
			return net.play(Game.MILITIA, game.capital(me))
		"victory":
			if game.s.winner != 0 or game.alive(me) or game.s.reason != "event.last_capital":
				return false
			confirmed = true
			print("PASS seat ", me, " guarded and raised militia, capital lost at ", game.s.t)
	return true


func compare(label: String) -> bool:
	stage = label
	var expected := readout().duplicate(true)
	for camp in expected.nomads:
		if camp.host != 1:
			camp.paid = 0
	net.sync()
	probe.sample.rpc_id(guest, label)
	var report: Dictionary = await probe.received
	# Leave the RPC callback before advancing time or closing the connection.
	await process_frame
	for field in expected:
		if not report.has(field) or report[field] != expected[field]:
			return fail("guest differs on " + field)
	return not done


func advance(t: int):
	for _tick in range(game.s.t, t):
		game.tick([])


func run_battle():
	# Keep all three militia trials on an equal footing. A randomly chosen
	# card mid-march can change the defence or speed of either army.
	game.s.next = 600
	# Build a real route across the channel. The cities pay for the next
	# crossing and replenish the attacker's squads between waves.
	for i in ROAD.size():
		advance(i * 30)
		var quote: Dictionary = game.plot(0, ROAD[i])
		if quote.err or not net.play_found(ROAD[i]):
			fail("cannot found town %s: %s" % [ROAD[i], quote.err])
			return
	advance(100)
	if game.count(0) != 4 or game.route(0, game.capital(1)) < 0:
		fail("the crossing did not connect to the guest capital")
		return
	if not await compare("build barracks"):
		return
	advance(100 + Game.Works.TIME[Game.Works.BARRACKS])
	var recruit: Dictionary = game.s.f[1]
	var gold: int = recruit.gold
	var reserve: int = recruit.u
	if not await compare("recruit"):
		return
	if recruit.gold != gold - 1 or recruit.production[0].quantity != 1:
		fail("paid recruitment was not accepted")
		return
	if not await compare("queued"):
		return
	advance(game.s.t + Game.Muster.SECONDS[0])
	if recruit.u <= reserve or recruit.production[0].quantity != 0 or not await compare("ready"):
		fail("paid squad never joined the reserve")
		return
	if not await compare("enable guard"):
		return
	if net.play(Game.ATTACK, game.capital(1)) or not net.play(Game.TREATY, 1, game.treaties.WAR):
		fail("an explicit declaration must precede the march")
		return
	if not await compare("declaration"):
		return
	for wave in ["guard", "manual", "guards", "unopposed"]:
		if wave == "guards":
			defended_ground = game.s.land.duplicate()
			var home: int = game.capital(1)
			var sent := false
			for next in game.adj[home]:
				if not game.cross(home, next) and game.s.who[next] < 0 and game.act(1, Game.SETTLE, next):
					sent = true
					break
			if not sent:
				fail("failed to found the relief town")
				return
			advance(game.s.t + 30)
			if game.count(1) != 2 or not await compare("town ready"):
				fail("relief town did not open")
				return
		if wave == "unopposed":
			# The guest now has enough gold for both levels. A double click
			# must buy just the level that was actually shown.
			var wallet: int = game.s.f[1].gold
			if wallet < 18 or not await compare("train once"):
				fail("missing guest training order or budget")
				return
			if game.s.f[1].gold != wallet - 6 or game.s.f[1].skills[1] != 1 or not await compare("training confirmed"):
				fail("guest charged twice for training")
				return
		if not await assault(wave):
			return
	print("PASS seat ", me, " all battle snapshots match the guest")
	print("PASS server 2")
	done = true
	net.leave()
	quit(0)


func march(wave: String, resistance: int) -> bool:
	var s = game.s
	var home: int = game.capital(1)
	var defender = s.f[1]
	var start: int = s.t
	var reserve: int = defender.u
	var quote: Dictionary = game.rate(0, home, Game.ATTACK)
	if (
		defender.guard != (wave == "guard")
		or reserve < 2
		or quote.err
		or quote.power != resistance + 1
		or not net.play(Game.ATTACK, home)
	):
		return fail("unexpected guard, reserve or attack: " + str(quote))
	var job: Dictionary = game.job_at(home)
	if (
		job.f != 0
		or job.a != quote.a
		or job.b != home
		or job.kind != Game.ATTACK
		or job.power != quote.power
		or job.units != quote.u
		or job.start != start
		or job.end != start + quote.time
		or job.clash != job.end - 6
		or quote.time != 25
		or net.play(Game.MILITIA, home)
	):
		return fail("wrong attack, timing or owner")
	advance(start + 1)
	if defender.u != reserve or game.defence(home) != resistance or job.get("militia", false):
		return fail("reinforced too early")
	if not await compare(wave + " march"):
		return false
	advance(start + 2)
	if not reinforced(job, wave == "guard", reserve - (2 if wave == "guard" else 0), resistance):
		return false
	return await compare(wave + " guard decision")


func clash(job: Dictionary, wave: String, resistance: int) -> bool:
	advance(job.clash)
	var reserve: int = game.s.f[1].u
	if wave == "manual":
		if job.get("militia", false) or not await compare("raise militia"):
			return fail("manual defence unavailable")
		reserve -= 2
	if not reinforced(job, wave != "unopposed", reserve, resistance):
		return false
	var militia_at: int = job.start + 2 if wave == "guard" else job.clash
	if wave != "unopposed" and [militia_at, "event.militia", [job.b]] not in game.s.log:
		return fail("missing militia event")
	return await compare(wave + " clash")


func assault(wave: String) -> bool:
	var s = game.s
	var home: int = game.capital(1)
	var before: PackedByteArray = s.land.duplicate()
	var resistance: int = game.defence(home)
	if not await march(wave, resistance):
		return false
	var job: Dictionary = game.job_at(home)
	if wave == "guards":
		if not await compare("call guards") or not job.has("relief"):
			return fail("guest could not dispatch guards")
		var donor: int = job.relief[0].source
		if game.defence(home) != resistance or not await compare("guards marching"):
			return fail("guards counted before their arrival")
		advance(job.relief[0].arrival)
		if game.defence(home) != resistance + 1 or not await compare("guards arrived"):
			return fail("relief never arrived")
		advance(job.end)
		if game.defence(donor) < 2 or not game.alive(1) or not await compare("guards returned"):
			return fail("guards did not return")
		advance(job.start + 60)
		return true
	if not await clash(job, wave, resistance):
		return false
	advance(job.end - 1)
	if not game.alive(1) or s.winner != -1 or s.land != before or game.job_at(home) != job:
		return fail("premature outcome")
	advance(job.end)
	if s.t != job.end or game.job_at(home):
		return fail("battle did not end on schedule")
	if wave == "unopposed":
		return await victory(job, before, resistance)
	return await repelled(job, before, resistance, wave)


func repelled(job: Dictionary, before: PackedByteArray, resistance: int, wave: String) -> bool:
	var s = game.s
	var home: int = job.b
	if (
		not game.alive(1)
		or s.winner != -1
		or not s.defeats.is_empty()
		or s.land != before
		or game.defence(home) != resistance
		or [s.t, "event.repelled", [home]] not in s.log
	):
		return fail("militia failed to save the capital")
	print("Repelled ", wave, " at ", s.t, ", power ", job.power, ", defence ", resistance + 2)
	if not await compare("disable guard" if wave == "guard" else "repelled"):
		return false
	advance(job.start + 60)
	return true


func reinforced(job: Dictionary, raised: bool, reserve: int, base: int) -> bool:
	var cost := 2 if raised else 0
	if (
		job.get("militia", false) != raised
		or game.defence(job.b) != base + cost
		or game.s.f[1].u != reserve
		or (raised and not game.rate(1, job.b, Game.MILITIA).err)
	):
		return fail("incorrect militia, defence or squad cost")
	return true


func victory(job: Dictionary, before: PackedByteArray, resistance: int) -> bool:
	var s = game.s
	var loss := {"f": 0, "at": job.end, "from": job.a, "power": job.power, "defence": resistance}
	var center: int = game.frontier.grid.index_of(game.positions[job.b])
	if (
		s.winner != 0
		or s.reason != "event.last_capital"
		or game.alive(1)
		or s.who[job.b] != 0
		or s.defeats.get(1) != loss
		or [s.t, "event.fallen", [job.b]] not in s.log
		or before[center] != 2
		or s.land[center] != 1
		or s.land.has(2)
		or s.area[1] != [0, 0]
		or s.land.count(1) != s.area[0][0] + s.area[0][1]
	):
		return fail("incorrect victory, defeat report or territory transfer")
	for cell in before.size():
		# The later donor town is liberated when the capital falls.
		# Preserve the old assertion for the entire original realm and roads.
		if (before[cell] == 1 or defended_ground[cell] == 2) and s.land[cell] != 1:
			return fail("former capital district or supply route lost a cell")
	print(
		"Capital taken at ",
		s.t,
		", defeat ",
		loss,
		", land gained ",
		s.land.count(1) - before.count(1)
	)
	return await compare("victory")
