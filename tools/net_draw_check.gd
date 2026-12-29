extends SceneTree
## From the project root, start a server in one process:
##   godot --headless --path prototype --script ../tools/net_draw_check.gd -- host 4
## Then start three clients with the same command ending in "-- client 4".
## For the two-seat case use "-- host 2" and a single "-- client 2".
## All network traffic stays on loopback. No files or game state are persisted.

const MatchLink = preload("res://net.gd")
const Game = preload("res://game.gd")
const M = preload("res://basin.gd")
const W := 280
const H := 160
const STEP := 3
const DEADLINE_MS := 18000
const MIN_TICKS := 15


# A test-only channel reports actual received bytes. No land or expected result
# is sent from here to the clients: they must get that via MatchLink.
class Receipts:
	extends Node
	var reports := {}

	@rpc("any_peer", "call_remote", "reliable")
	func report(seat: int, tick: int, rev: int, cells: PackedByteArray):
		if multiplayer.is_server():
			reports[multiplayer.get_remote_sender_id()] = [seat, tick, rev, cells]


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
var observed_claims := 0


func _initialize():
	call_deferred("_begin")


func _begin():
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["host", "client"] or args[1] not in ["2", "3", "4"]:
		fail("expected -- host|client 2|3|4")
		return
	seats = int(args[1])
	host_side = args[0] == "host"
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
		if not net.host("127.0.0.1"):
			fail("could not bind loopback: " + net.status)
	elif not net.join("127.0.0.1"):
		fail("could not join: " + net.status)


func fail(message: String):
	if done:
		return
	done = true
	printerr("FAIL draw seat %d tick %d: %s" % [me, game.s.t, message])
	quit(1)


func toast(msg):
	fail("unexpected notice: " + str(msg))


func disconnected(msg):
	if not checked:
		fail("disconnected before comparison: " + str(msg))
		return
	done = true
	quit(0)


func close_menu():
	if game.s.t != 0 or game.s.land.size() != W * H:
		fail("missing initial land snapshot")
		return
	first_rev = game.s.land_rev
	initial = game.s.land.duplicate()


func extension(seat: int) -> Rect2:
	var capital: Vector2 = M.SITES[seat * 5]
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
	if not net.play_claim(points):
		fail("play_claim rejected the adjacent strip")


func simulate():
	# Each participant sends one normal network command. No bot actions.
	if game.s.claims.size() != seats:
		return
	game.note("event.bot", [0])
	for _tick in 120:
		game.tick([])
		net.sync()
		if game.s.t > MIN_TICKS and game.s.claims.is_empty():
			return
	fail("claims did not settle in 120 ticks")


func verify_land():
	var suffix = " переходит под управление бота" if host_side else ""
	var prefix = "" if host_side else "A bot now controls "
	if not game.s.log or game.event_text(game.s.log[0]) != prefix + game.title(0) + suffix:
		fail("host and clients must see events in their own language")
		return
	var cells: PackedByteArray = game.s.land
	if cells.size() != W * H or game.s.land_rev <= first_rev:
		fail("land or revision did not advance")
		return
	var growth := [0, 0, 0, 0]
	for idx in cells.size():
		if cells[idx] == initial[idx]:
			continue
		var f := int(cells[idx]) - 1
		if f < 0 or f >= seats or initial[idx] != 0:
			fail("unexpected ownership change at cell %d" % idx)
			return
		var center := Vector2(idx % W, floori(float(idx) / W)) * STEP + Vector2.ONE * 1.5
		if not extension(f).has_point(center):
			fail("changed cell outside seat %d's outline: %s" % [f, center])
			return
		growth[f] += 1
	for seat in seats:
		if growth[seat] <= 0:
			fail("no new land for seat %d" % seat)
			return
		# A free cell on the same dry strip just outside each closed contour.
		var p: Vector2 = M.SITES[seat * 5] + Vector2(43, 19)
		var outside := floori(p.y / STEP) * W + floori(p.x / STEP)
		if initial[outside] != 0 or cells[outside] != 0:
			fail("adjacent land was not kept free for seat %d" % seat)
			return
	print("PASS draw seat %d t=%d rev=%d growth=%s" % [me, game.s.t, game.s.land_rev, growth])
	checked = true
	if not host_side:
		receipts.report.rpc_id(1, me, game.s.t, game.s.land_rev, cells)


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
	print("PASS draw server %d: all %d land bytes identical" % [seats, W * H])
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
	if host_side and not running and net.humans == seats:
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
