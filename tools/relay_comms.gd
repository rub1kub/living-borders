extends SceneTree
## Start server/rooms.py on loopback, set TIDE_DIRECTORY=ws://127.0.0.1:<port>.
## godot --headless --audio-driver Dummy --path prototype --script ../tools/relay_comms.gd -- --silent
const Relay = preload("res://relay_peer.gd")
const Game = preload("res://game.gd")
const Voice = preload("res://voice.gd")
var peers := []
var pcm := PackedFloat32Array()
var checks := 0
var failures := 0


# Observe the production RPC paths before local chat or audio muting.
class ChatTap extends "res://comms.gd":
	var received := []

	func _receive(sender: int, team: bool, text: String):
		received.append([sender, team, text])
		super._receive(sender, team, text)


class VoiceTap extends "res://voice.gd":
	var frames := [0, 0, 0, 0]

	func _receive(sender: int, packet: PackedByteArray):
		frames[sender] += 1
		super._receive(sender, packet)


func _initialize():
	var url := OS.get_environment("TIDE_DIRECTORY")
	var prefix := "ws://127.0.0.1:"
	var port := url.trim_prefix(prefix).to_int()
	if (url != prefix + str(port) or port < 1 or port > 65535
		or DisplayServer.get_name() != "headless" or "--silent" not in OS.get_cmdline_user_args()
		or (AudioServer.has_method("get_driver_name") and AudioServer.call("get_driver_name") != "Dummy")):
		printerr("Requires loopback TIDE_DIRECTORY, --headless --audio-driver Dummy and -- --silent")
		quit(1)
		return
	ProjectSettings.set_setting("application/config/name", "relay_comms_%d" % OS.get_process_id())
	run.call_deferred()


func check(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL relay: ", what)
		for app in peers:
			printerr(" seat ", app.me, " ", app.page, " ", app.net.status, " ", app.directory.status,
				" text ", app.net.comms.received, " audio ", app.net.voice.frames)
	return ok


func until(test: Callable, what: String, ms := 5000) -> bool:
	var deadline := Time.get_ticks_msec() + ms
	while not test.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return check(test.call(), what)


func create_player():
	var branch := Node.new()
	branch.name = "Player%d" % peers.size()
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var app = load("res://main.tscn").instantiate()
	branch.add_child(app)
	app.options.mic = false
	app.nickname = branch.name
	for field in ["voice", "comms"]:
		var old = app.net[field]
		var tap = VoiceTap.new() if field == "voice" else ChatTap.new()
		tap.name = old.name
		old.free()
		tap.link = app.net
		app.net[field] = tap
		app.net.add_child(tap)
	peers.append(app)
	return app


func enter_room() -> bool:
	var host = create_player()
	await process_frame
	for action in ["online", "server_create", "private", "world_size_1"]:
		host.tap(action, Vector2.ZERO)
	for n in host.room.bots:
		host.tap("bots_less", Vector2.ZERO)
	for n in range(host.room.players, 4):
		host.tap("players_more", Vector2.ZERO)
	host.tap("team_1", Vector2.ZERO)
	if not check(host.directory.online and not host.directory.public_room and host.room.players == 4
		and host.room.bots == 0 and host.room.team_mode() == Game.TWO_TEAMS, "private 2v2 setup"):
		return false
	host.tap("host", Vector2.ZERO)
	if not await until(func(): return host.page == "lobby", "room created", 20000):
		return false
	for seat in range(1, 4):
		var guest = create_player()
		guest.tap("online", Vector2.ZERO)
		if not await until(func(): return guest.directory.connected and not guest.directory.busy, "directory"):
			return false
		guest.tap("join_page", Vector2.ZERO)
		guest.addr.text = host.directory.invitation(host)
		guest.tap("join_now", Vector2.ZERO)
		if not await until(func(): return (guest.me == seat and guest.net.humans == seat + 1
			and host.net.humans == seat + 1), "private seat %d" % seat):
			return false
	host.tap("begin", Vector2.ZERO)
	if not await until(func(): return peers.all(func(p): return p.running), "four ready", 45000):
		return false
	for app in peers:
		if not check(app.net._peer is Relay and app.game.s.team_mode == Game.TWO_TEAMS
			and app.game.allied(0, 2) and app.game.allied(1, 3) and not app.game.allied(1, 2),
			"relay and teams at seat %d" % app.me):
			return false
		# Stop the game clock and the --silent gain override. SceneMultiplayer
		# continues to poll. No input API runs and only Dummy receives the PCM.
		app.set_process(false)
		app.net.voice.set_gain(.5)
	return true


func send(seat: int, team: bool, text: String):
	var app = peers[seat]
	var chat = app.net.comms
	chat._team = team
	chat._open(app)
	chat._submit(text)
	chat.close()
	for i in 2:
		check(app.net.voice.send_frame(pcm, team), "voice upload %d" % seat)


func simultaneous():
	# The relay carries both traffic classes through one socket. Keep two
	# conversations live as reliable world updates pass on channel zero.
	var host = peers[0]
	for p in peers:
		p.net.voice.frames.fill(0)
	var due := Time.get_ticks_msec()
	var max_lag := 0
	var sent := [0, 0]
	for frame in 50:
		while Time.get_ticks_msec() < due:
			await process_frame
		# Keep the 20 ms cadence, but never catch up a long stall by sending
		# an artificial burst above the local capture budget.
		var lag := Time.get_ticks_msec() - due
		max_lag = maxi(max_lag, lag)
		due += Voice.FRAME_MS + (lag if lag >= Voice.FRAME_MS else 0)
		sent[0] += int(peers[1].net.voice.send_frame(pcm, true))
		sent[1] += int(peers[2].net.voice.send_frame(pcm, false))
		if frame % 10 == 5:
			host.game.tick([])
			host.net.sync()
	await until(func(): return peers.all(func(p): return p.game.s.t == host.game.s.t), "snapshots during speech")
	await create_timer(.2).timeout
	check(sent == [50, 50], "paced synthetic inputs")
	for p in peers:
		var frames: Array = p.net.voice.frames
		check((frames[1] >= 45 and frames[1] <= 50) if p.me == 3 else frames[1] == 0, "private stream %d" % p.me)
		check((frames[2] >= 45 and frames[2] <= 50) if p.me != 2 else frames[2] == 0, "public stream %d" % p.me)
	var listener = peers[3].net.voice
	check(listener.team_channel(1) and not listener.team_channel(2)
		and 2 in listener.active_speakers(), "concurrent public and team indicators")
	print("Relay synthetic frames by seat: ", peers.map(func(p): return p.net.voice.frames),
		", maximum poll lag: ", max_lag, " ms")


func exchange():
	for n in Voice.FRAME_SAMPLES:
		pcm.append(.36 * sin(TAU * 450. * n / Voice.SAMPLE_RATE))
	send(0, true, "East")
	send(1, true, "К порту")
	if not await until(func(): return (peers.all(func(p): return p.net.comms.received.size() >= 1)
		and peers[2].net.voice.frames[0] >= 2 and peers[3].net.voice.frames[1] >= 2), "two private channels"):
		return
	for p in peers:
		var ally: int = p.me % 2
		check(p.net.comms.received == [[ally, true, "East" if ally == 0 else "К порту"]],
			"only allied chat at %d" % p.me)
		var voice = p.net.voice
		check(voice.frames == [[0, 0, 0, 0], [0, 0, 0, 0], [2, 0, 0, 0], [0, 2, 0, 0]][p.me],
			"private sound without echo at %d" % p.me)
		if p.me > 0:
			check(not voice._limits.has(1 - ally), "no enemy voice RPC at %d" % p.me)
		if p.me >= 2:
			check(voice._voices.has(ally) and voice._voices[ally].player.playing
				and ally in voice.active_speakers(), "Dummy playback and speaker at %d" % p.me)
	send(2, false, "South")
	if not await until(func(): return peers.all(func(p): return (p.net.comms.received.size() >= 2
		and (p.me == 2 or p.net.voice.frames[2] >= 2))), "guest to whole room"):
		return
	for p in peers:
		check(p.net.comms.received.back() == [2, false, "South"]
			and p.net.voice.frames[2] == (0 if p.me == 2 else 2), "public channels at %d" % p.me)
	var host = peers[0]
	host.net.comms._muted[3] = true
	host.net.voice.set_muted(3, true)
	send(3, false, "Запад")
	if not await until(func(): return peers.all(func(p): return (p.net.comms.received.size() == 3
		and (p.me == 3 or p.net.voice.frames[3] == 2))), "host mute does not block relay"):
		return
	check(not host.net.voice._voices.has(3) and host.net.comms._messages[0].seat == 2, "local host mute")
	check(peers[2].net.comms._messages[0].text == "Запад" and 3 in peers[2].net.voice.active_speakers(),
		"opponent hears public sender")
	await create_timer(1.1).timeout
	check(peers.all(func(p): return not p.net.voice.active_speakers() and not p.net.voice._voices),
		"speech expires between bursts")
	send(0, false, "All")
	if not await until(func(): return peers.all(func(p): return (p.net.comms.received.back() == [0, false, "All"]
		and (p.me == 0 or p.net.voice.frames[0] == (4 if p.me == 2 else 2)))), "host to whole room"):
		return
	await simultaneous()
	host.net.leave()
	await until(func(): return peers.all(func(p): return (p.net.mode == 0 and not p.net.voice._voices
		and not p.net.comms._messages)), "close discards audio and chat")


func run():
	if await enter_room():
		await exchange()
	for p in peers:
		p.directory.stop()
		p.net.leave()
		p.get_parent().queue_free()
	await create_timer(.15).timeout
	print("Relay chat and voice: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
