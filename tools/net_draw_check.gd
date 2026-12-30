extends SceneTree
## From the project root, start a server in one process:
##   godot --headless --path prototype --script ../tools/net_draw_check.gd -- host 4
## Then start three clients with the same command ending in "-- client 4".
## For the two-seat case use "-- host 2" and a single "-- client 2".
## Append "world" to all participants' arguments to check a host-supplied map.
## All network traffic stays on loopback. No files or game state are persisted.

const MatchLink = preload("res://net.gd")
const Game = preload("res://game.gd")
const W := 280
const H := 160
const STEP := 3
const LAST_SITE := 60
const DEADLINE_MS := 30000
const MIN_TICKS := 15
# Owned cells along the outer edge of the original four capitals.
const WORK_POINTS := [
	Vector2(163.5, 112.5), Vector2(649.5, 94.5), Vector2(664.5, 304.5), Vector2(154.5, 313.5)
]
const WORK_KINDS := [3, 4, 1, 2]


# A test-only channel reports actual received bytes. No land or expected result
# is sent from here to the clients: they must get that via MatchLink.
class Receipts:
	extends Node
	var reports := {}

	@rpc("any_peer", "call_remote", "reliable")
	func report(seat: int, tick: int, rev: int, cells: PackedByteArray, world: Dictionary, works: Array):
		if multiplayer.is_server():
			reports[multiplayer.get_remote_sender_id()] = [seat, tick, rev, cells, world, works]


var net = MatchLink.new()
var game = Game.new(987)
var receipts = Receipts.new()
var me := 0
var running := false
var speed := 1
var host_side := false
var seats := 0
var start_time := -1
var submitted := false
var checked := false
var done := false
var initial := PackedByteArray()
var first_rev := -1
var first_plot_rev := -1
var quoted_cells := PackedInt32Array()
var rejected_stale := false
var observed_claims := 0
var custom := false
var loaded := false
var marker := "draw"
var configured_land := PackedByteArray()


func _initialize():
	call_deferred("_begin")


func _begin():
	var args := OS.get_cmdline_user_args()
	custom = args.size() == 3 and args[2] == "world"
	if (
		(args.size() != 2 and not custom)
		or args[0] not in ["host", "client"]
		or args[1] not in ["2", "3", "4"]
	):
		fail("expected -- host|client 2|3|4 [world]")
		return
	seats = int(args[1])
	host_side = args[0] == "host"
	marker = "world" if custom else "draw"
	if custom and host_side:
		var world = Game.World.new()
		if not world.configure("wall", 123, "Test", Game.World.make_tiles("wall", 123, 55), [], 3, 4):
			fail("failed to create test world")
			return
		game = Game.new(123, world)
		# Give the first remote player a village at the highest valid index.
		# Building there exercises the command RPC in addition to the contour.
		if game.s.who.size() != LAST_SITE + 1:
			fail("host did not initialise all villages")
			return
		game.s.who[LAST_SITE] = 1
	Game.L.select("ru" if host_side else "en")
	if not net.has_method("play_claim") or not game.s.has_all(["land", "land_rev", "claims"]):
		fail("play_claim or land state not integrated")
		return
	net.app = self
	root.add_child(net)
	receipts.name = "DrawReceipts"
	root.add_child(receipts)
	start_time = Time.get_ticks_msec()
	if host_side:
		if not net.host(seats, 4 - seats, "127.0.0.1"):
			fail("could not bind loopback: " + net.status)
			return
		print("READY host")
	elif not net.join("127.0.0.1"):
		fail("could not join: " + net.status)


func fail(message: String):
	if done:
		return
	done = true
	printerr("FAIL %s seat %d tick %d: %s" % [marker, me, game.s.t, message])
	quit(1)


func receive_world(payload: Dictionary) -> bool:
	if loaded or host_side or running or custom == payload.is_empty():
		fail("wrong or duplicate map, or snapshot arrived before world")
		return false
	if net.player_limit != seats or net.bot_count != 4 - seats or net.humans != seats:
		fail("lobby counts did not arrive before the map")
		return false
	var world = Game.World.new()
	if not world.load_wire(payload):
		fail("could not load received world")
		return false
	game = Game.new(123, world)
	configured_land = game.s.land.duplicate()
	loaded = true
	return true


func toast(msg):
	if not custom and seats == 2 and me == 1 and not rejected_stale and msg == Game.L.t("network.order_expired_or_unavailable"):
		rejected_stale = true
		return
	fail("unexpected notice: " + str(msg))


func disconnected(msg):
	if not checked:
		fail("disconnected before comparison: " + str(msg))
		return
	done = true
	quit(0)


func close_menu():
	var scale_factor := 3 if custom else 1
	var grid = game.frontier.grid
	if grid.W != W * scale_factor or grid.H != H * scale_factor or grid.STEP != STEP:
		fail("unexpected ownership grid dimensions")
		return
	if game.s.t != 0 or game.s.land.size() != W * H * scale_factor * scale_factor:
		fail("missing initial land snapshot")
		return
	if not host_side and (not loaded or game.s.land != configured_land):
		fail("received map and initial ownership disagree")
		return
	var world = game.map_data
	var count := LAST_SITE + 1 if custom else 21
	if world.scale != scale_factor or world.sites.size() != count:
		fail("incorrect world scale or site count")
		return
	if game.s.who.size() != count or game.s.build.size() != count:
		fail("snapshot does not cover all settlements")
		return
	# This fixture deliberately has no nickname property.
	if game.s.names.count("") != game.seats or game.country(me) != game.title(game.capital(me)):
		fail("unnamed players must use localised capital names")
		return
	if custom and (world.classic or world.kind != "wall" or world.seed != 123 or world.name != "Test"):
		fail("host world metadata missing or incorrect")
		return
	first_rev = game.s.land_rev
	first_plot_rev = game.plot_revision
	initial = game.s.land.duplicate()


func extension(seat: int) -> Rect2:
	var capital: Vector2 = game.positions[game.capital(seat)]
	if custom:
		# The 49.5-unit radius ends between the centres at +48 and +51.
		# Include the last owned cell and only one cell of the next tile.
		return Rect2(capital + Vector2(46.5, -1.5), Vector2(6, 3))
	return Rect2(capital + Vector2(18, -12), Vector2(38, 24))


func send_claim():
	var rect := extension(me)
	var points := PackedVector2Array(
		[
			rect.position,
			rect.position + Vector2(rect.size.x, 0),
			rect.end,
			rect.position + Vector2(0, rect.size.y),
			rect.position
		]
	)
	submitted = true
	# In the duel the guest draws a two-point line inside the same strip.
	# The other fixtures retain closed contours, including a one-cell claim.
	var line := not custom and seats == 2 and me == 1
	if line:
		points = PackedVector2Array([rect.get_center() - Vector2(8, 0), rect.get_center() + Vector2(8, 0)])
	if net.play_claim(points.slice(0, 1)):
		fail("single point accepted as a border")
		return
	var preview: Dictionary = game.frontier.preview(game, me, points)
	if preview.err or preview.stroke != line:
		fail("expected a valid line or closed border preview")
		return
	quoted_cells = preview.cells
	if not custom:
		var point: Vector2 = WORK_POINTS[me]
		if net.play_work(0, point) or net.play_work(Game.Works.NAMES.size(), point) or net.play_work(1, Vector2(NAN, 0)):
			fail("invalid work order accepted")
			return
		if me == 1:
			net._work.rpc_id(1, Game.Works.NAMES.size(), point)
			net._work.rpc_id(1, 4, Vector2.INF)
			net._work.rpc_id(1, "4", point)
		if not net.play_work(WORK_KINDS[me], point):
			fail("could not place worksite")
			return
	if custom and me == 1 and not net.play(Game.BUILD, LAST_SITE, 1):
		fail("could not send building order to last village")
		return
	if line:
		# A change in the quoted army requirement must not charge the guest.
		var old_price: PackedInt64Array = game.frontier.terms(preview)
		old_price[2] += 1
		net._claim.rpc_id(1, points, old_price)
	if not net.play_claim(points):
		fail("play_claim rejected the adjacent strip")


func simulate():
	# The last-village order precedes seat 1's contour on the reliable channel.
	if game.s.claims.size() != seats:
		return
	if custom and not game.job_at(LAST_SITE):
		fail("host dropped the last-village command")
		return
	game.note("event.bot", [game.capital(0)])
	for _tick in 120:
		game.tick([])
		net.sync()
		if game.s.t > MIN_TICKS and game.s.claims.is_empty():
			return
	fail("claims did not settle in 120 ticks")


func verify_land():
	if not custom and seats == 2 and me == 1 and not rejected_stale:
		fail("stale land quote was not explicitly rejected")
		return
	if game.plot_revision != first_plot_rev or not game.s.plots.is_empty():
		fail("a border update rebuilt town roads")
		return
	if custom and (game.s.who[LAST_SITE] != 1 or game.s.build[LAST_SITE] != 1):
		fail("last-village building or owner did not synchronise")
		return
	if not custom:
		var seen := []
		for work in game.s.works:
			var f: int = work.f
			if (
				f < 0 or f >= seats or f in seen or work.kind != WORK_KINDS[f]
				or work.pos != WORK_POINTS[f] or work.home != game.capital(f) or work.end > game.s.t
				or (work.kind == 4 and work.launch == work.pos)
			):
				fail("worksite, owner, launch or completion mismatch")
				return
			seen.append(f)
		if seen.size() != seats:
			fail("missing worksite")
			return
	var suffix = " переходит под управление бота" if host_side else ""
	var prefix = "" if host_side else "A bot now controls "
	if not game.s.log or game.event_text(game.s.log[0]) != prefix + game.title(game.capital(0)) + suffix:
		fail("host and clients must see events in their own language")
		return
	var cells: PackedByteArray = game.s.land
	if cells.size() != initial.size() or game.s.land_rev <= first_rev:
		fail("land or revision did not advance")
		return
	# The completed buildings now occupy a second, independently
	# predictable area in addition to the ordered patrol.
	var districts := {}
	var grid = game.frontier.grid
	for work in game.s.works:
		var radius := (9. if work.kind == Game.Works.FORT else 6.) * STEP
		var seed: int = grid.index_of(work.pos)
		for idx in grid.touching(grid.disc(work.pos, radius), initial, work.f, seed):
			if initial[idx] == 0:
				districts[idx] = work.f
				if cells[idx] != work.f + 1:
					fail("missing territory of completed building at %d" % idx)
					return
	var predicted := quoted_cells.size()
	for idx in districts:
		if districts[idx] == me and idx not in quoted_cells:
			predicted += 1
	var growth := [0, 0, 0, 0]
	var width := W * (3 if custom else 1)
	for idx in cells.size():
		if cells[idx] == initial[idx]:
			continue
		var f := int(cells[idx]) - 1
		if f < 0 or f >= seats or initial[idx] != 0:
			fail("unexpected ownership change at cell %d" % idx)
			return
		var center := (Vector2(idx % width, floori(float(idx) / width)) + Vector2.ONE * 0.5) * STEP
		if not extension(f).has_point(center) and districts.get(idx, -1) != f:
			fail("changed cell outside seat %d's outline: %s" % [f, center])
			return
		growth[f] += 1
	if growth[me] != predicted:
		fail("claim differs from its preview")
		return
	for idx in quoted_cells:
		if cells[idx] != me + 1:
			fail("missing previewed cell %d" % idx)
			return
	for seat in seats:
		if growth[seat] <= 0:
			fail("no new land for seat %d" % seat)
			return
		var capital: Vector2 = game.positions[game.capital(seat)]
		if custom:
			var tile := Vector2i(floori(capital.x / 9) + 6, floori(capital.y / 9))
			if not game.map_data.tiles[tile.y * W + tile.x] or growth[seat] != 1:
				fail("expected exactly one dry subcell for seat %d" % seat)
				return
			for y in 3:
				for x in 3:
					var idx := (tile.y * 3 + y) * width + tile.x * 3 + x
					var expected: int = seat + 1 if x == 0 and y == 1 else 0
					if initial[idx] != 0 or cells[idx] != expected:
						fail("incorrect subcell (%d,%d) for seat %d" % [x, y, seat])
						return
			continue
		var p := capital + Vector2(43, 19)
		var outside := floori(p.y / STEP) * width + floori(p.x / STEP)
		if initial[outside] != 0 or cells[outside] != districts.get(outside, -1) + 1:
			fail("adjacent land was not kept free for seat %d" % seat)
			return
	print("PASS %s seat %d t=%d rev=%d growth=%s" % [marker, me, game.s.t, game.s.land_rev, growth])
	checked = true
	if not host_side:
		receipts.report.rpc_id(1, me, game.s.t, game.s.land_rev, cells, game.map_data.to_wire(), game.s.works)


func compare_reports():
	if receipts.reports.size() < seats - 1:
		return
	var seen := [0]
	for report in receipts.reports.values():
		var seat: int = report[0]
		if seat in seen or seat >= seats or seat < 1:
			fail("unexpected seat in receipt")
			return
		seen.append(seat)
		if report[1] != game.s.t or report[2] != game.s.land_rev or report[3] != game.s.land:
			fail("seat %d diverged from host time, revision or land bytes" % seat)
			return
		if report[4] != game.map_data.to_wire():
			fail("seat %d diverged from host terrain, sites or metadata" % seat)
			return
		if report[5] != game.s.works:
			fail("seat %d diverged from host worksites" % seat)
			return
	print("PASS %s server %d: identical map and %d land bytes" % [marker, seats, game.s.land.size()])
	done = true
	net.leave()
	quit(0)


func _process(_dt):
	if start_time < 0 or done:
		return false
	if Time.get_ticks_msec() - start_time > DEADLINE_MS:
		fail(
			(
				"timeout, seats %d, claims %d, receipts %d"
				% [net.humans, observed_claims, receipts.reports.size()]
			)
		)
		return false
	if host_side and not running and not net.preparing and net.humans == seats:
		if not net.start_game():
			fail("host did not start game")
	if not running or done:
		return false
	if not submitted:
		send_claim()
	if done:
		return false
	observed_claims = maxi(observed_claims, game.s.claims.size())
	if host_side and game.s.t == 0:
		simulate()
	if not checked and game.s.t > MIN_TICKS and game.s.claims.is_empty():
		verify_land()
	if host_side and checked:
		compare_reports()
	return false
