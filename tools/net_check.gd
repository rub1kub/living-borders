extends SceneTree
## Start a loopback-only fixture with "-- host 2" and a peer with "-- client 2".
## A four-person run uses "-- host 4" plus three copies with "-- client 4".
const MatchLink = preload("res://net.gd")
const Game = preload("res://game.gd")
var net = MatchLink.new()
var game = Game.new(987)
var me = 0
var running = false
var speed = 1
var started = false
var peers
var picked = false
var sent = false
var seen_all = false
var disconnected_msg = ""
var test_host = false
var activated = 0
var start_time = 0
var accepted = 0
var ended = false


func toast(msg):
	printerr("Unexpected toast: ", msg)
	quit(1)


func disconnected(msg):
	disconnected_msg = msg


func close_menu():
	activated = Time.get_ticks_msec()
	print("START seat ", me)


func _initialize():
	call_deferred("_begin")


func _begin():
	net.app = self
	root.add_child(net)
	start_time = Time.get_ticks_msec()
	peers = int(OS.get_cmdline_user_args()[1])
	test_host = OS.get_cmdline_user_args()[0] == "host"
	if test_host:
		assert(net.host("127.0.0.1"))
		assert(not net.start_game())
	else:
		assert(not net.join("invalid address"))
		assert(net.join("127.0.0.1"))
	started = true


func _process(_dt):
	if not started or ended:
		return false
	if Time.get_ticks_msec() - start_time > 12000:
		printerr("TIMEOUT ", net.mode, " ", net.status, " ", game.s.t, " ", disconnected_msg)
		quit(2)
		return true
	if test_host and not running and net.humans == peers:
		assert(net.start_game())
		assert(net.bots().size() == 4 - peers)
	if not running:
		if disconnected_msg:
			assert(not test_host and seen_all)
			print("PASS host disconnect ", disconnected_msg)
			quit(0)
			return true
		return false
	if not sent:
		assert(net.play(Game.SETTLE, me * 5 + 1))
		sent = true
	if test_host and game.s.jobs.size() == peers and game.s.t == 0:
		for seat in peers:
			assert(game.s.jobs.any(func(j): return j.f == seat and j.a == seat * 5 and j.b == seat * 5 + 1))
		var period = game.s.next
		for t in period:
			game.tick([])
		net.sync()
	if game.s.deal == 1 and not picked:
		for seat in peers:
			assert(game.s.who[seat * 5 + 1] == seat)
			if not test_host and seat != me:
				assert(not game.s.f[seat].hand)
				assert(game.s.f[seat].w == 0)
		var mine = game.s.f[me]
		assert(mine.hand.size() == 3)
		picked = true
		assert(net.play(Game.PICK, mine.hand[1], mine.draft))
	if picked and not game.s.f[me].hand and not seen_all:
		seen_all = true
		print("PASS seat ", me, " settled and picked ", game.s.f[me].cards)
		if not test_host and me > 1:
			net.leave()
			quit(0)
			return true
	if test_host and seen_all and net.humans == 2 and game.s.f[1].hand.is_empty():
		assert(net.bots().size() == 2)
		if not accepted:
			accepted = Time.get_ticks_msec()
		if Time.get_ticks_msec() - accepted > 250:
			net.leave()
			print("PASS server ", peers)
			ended = true
			quit(0)
			return true
	return false
