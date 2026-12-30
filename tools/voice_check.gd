extends SceneTree
## godot --headless --audio-driver Dummy --path prototype --script ../tools/voice_check.gd
## Pure synthetic mono input. One loopback ENet server, no game UI or input device.
const Voice = preload("res://voice.gd")
const Game = preload("res://game.gd")
var peers := []
var checks := 0
var failures := 0


class Probe extends "res://voice.gd":
	var incoming := []

	func _receive(sender: int, packet: PackedByteArray):
		incoming.append([sender, packet[0]])
		super._receive(sender, packet)


func _initialize():
	if DisplayServer.get_name() != "headless":
		printerr("Use --headless --audio-driver Dummy")
		quit(1)
		return
	run.call_deferred()


func check(ok: bool, reason: String) -> bool:
	checks += 1
	if not ok:
		printerr("FAIL voice: ", reason)
		failures += 1
	return ok


func until(test: Callable) -> bool:
	var end := Time.get_ticks_msec() + 2000
	while not test.call() and Time.get_ticks_msec() < end:
		await process_frame
	return test.call()


func spawn(peer: ENetMultiplayerPeer, game):
	var seat := peers.size()
	var branch := Node.new()
	branch.name = "Peer%d" % seat
	root.add_child(branch)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, branch.get_path())
	api.server_relay = false
	api.multiplayer_peer = peer
	var voice := Probe.new()
	voice.link = {
		"app": {"running": true, "game": game, "me": seat},
		"mode": 1 if seat == 0 else 2, "HOST": 1, "CLIENT": 2, "SOLO": 0,
		"_active": true, "player_limit": 4, "_seats": {}, "_peer": peer,
	}
	branch.add_child(voice)
	peers.append(voice)
	peers[0].link._seats[peer.get_unique_id()] = seat


func finish():
	for voice in peers:
		voice.clear()
		voice.multiplayer.multiplayer_peer = null
		voice.link._peer.close()
	print("Voice QA: %d checks, %d failures" % [checks, failures])
	# Allow the Dummy mixer to release a player stopped in the final poll.
	create_timer(.12).timeout.connect(func(): quit(int(failures > 0)))


func codec() -> PackedFloat32Array:
	var pcm := PackedFloat32Array()
	for i in Voice.FRAME_SAMPLES:
		var t := TAU * i / Voice.SAMPLE_RATE
		pcm.append(.55 * sin(211. * t) + .23 * sin(714. * t) + .1 * sin(1573. * t))
	var data := Voice._encode(pcm, true, 65535)
	check(data.size() == 166 and data[0] == 1 and data.decode_u16(2) == 65535, "20 ms independent frame")
	var energy := 0.
	var noise := 0.
	var mono := true
	var decoded := Voice._decode(data)
	for i in Voice.FRAME_SAMPLES:
		mono = mono and decoded[i].x == decoded[i].y and absf(decoded[i].x) <= 1.
		energy += pcm[i] * pcm[i]
		noise += pow(pcm[i] - decoded[i].x, 2)
	check(mono and decoded.size() == Voice.FRAME_SAMPLES, "bounded dual mono")
	check(energy > 100. * noise, "synthetic frame exceeds 20 dB SNR")
	var bad := pcm.duplicate()
	bad[123] = NAN
	check(Voice._encode(bad, false, 0).is_empty(), "non-finite input")
	return pcm


func stream(sender: Probe, listener: Probe, pcm: PackedFloat32Array):
	var sent := 0
	var before := listener.incoming.size()
	var start := Time.get_ticks_msec()
	var high_water := 0
	while sent < 50 and Time.get_ticks_msec() - start < 2800:
		var due := mini(50, 1 + floori((Time.get_ticks_msec() - start) / float(Voice.FRAME_MS)))
		while sent < due and sender.send_frame(pcm, true):
			sent += 1
		await process_frame
		if listener._voices.has(0):
			high_water = maxi(high_water, listener._voices[0].queue.size())
	check(sent == 50, "one second of paced PCM")
	var end := Time.get_ticks_msec() + 250
	while listener.incoming.size() < before + sent and Time.get_ticks_msec() < end:
		await process_frame
	var got := listener.incoming.size() - before
	check(got >= 45 and got <= sent, "continuous loopback without accumulating delay")
	check(high_water <= Voice.BURST, "bounded backlog")
	print("Voice loopback: %d/%d frames, max queued %d" % [got, sent, high_water])


func run():
	var pcm := codec()
	var game := Game.new()
	game.set_teams(Game.TWO_TEAMS, 4)
	var server := ENetMultiplayerPeer.new()
	server.set_bind_ip("127.0.0.1")
	if not check(server.create_server(0, 3) == OK, "loopback server"):
		return finish()
	spawn(server, game)
	for i in 3:
		var guest := ENetMultiplayerPeer.new()
		guest.set_bind_ip("127.0.0.1")
		if not check(guest.create_client("127.0.0.1", server.host.get_local_port()) == OK, "client"):
			return finish()
		spawn(guest, game)
	var host: Probe = peers[0]
	var a: Probe = peers[1]
	var b: Probe = peers[2]
	var c: Probe = peers[3]
	if not check(await until(func(): return host.multiplayer.get_peers().size() == 3), "connected"):
		return finish()
	check(not host.is_physics_processing() and not host.get_child_count(), "idle voice has no audio or processing")
	var id := a.multiplayer.get_unique_id()
	var packet := Voice._encode(pcm, true, 0)
	check(not host._route(0, packet), "no unassigned peer")
	host.link._active = false
	check(not host._route(id, packet) and not host.send_frame(pcm, false), "no lobby voice")
	host.link._active = true
	check(not host._route(id, 1) and not host._route(id, packet.slice(0, 34)), "type and length")
	var bad := packet.duplicate()
	bad[1] = 89
	check(not host._route(id, bad), "step index")
	bad[0] = 3
	bad[1] = 0
	check(not host._route(id, bad), "invalid destination")
	game.set_teams(Game.FREE_FOR_ALL, 4)
	check(not host._route(id, packet) and not a.send_frame(pcm, true), "no team fallback")
	game.set_teams(Game.TWO_TEAMS, 4)
	check(a.send_frame(pcm, true) and a.send_frame(pcm, true), "two guest packets")
	if not check(await until(func(): return c.incoming.size() == 2), "teammate receives"):
		return finish()
	check(c.incoming == [[1, 1], [1, 1]], "sender assigned by host")
	check(not b._limits.has(1) and not host.incoming and not a.incoming, "enemy receives no packet, no echo")
	check(c.active_speakers() == [1] and a.active_speakers() == [1], "local and remote indicators")
	check(c.team_channel(1), "team indicator for a private speaker")
	check(c._voices[1].player.playing and c._voices[1].queue.is_empty(), "generator primed")
	check(not host._route(id, packet), "stale frame")
	check(host.send_frame(pcm, true), "host team")
	check(await until(func(): return b.incoming.size() == 1), "opposite team")
	check(not c._limits.has(0) and not a._limits.has(0), "host private routing")
	c.set_muted(1, true)
	host.set_muted(1, true)
	b.set_gain(0.)
	check(not c.active_speakers() and not c._voices and not b._voices, "mute discards buffered speech")
	a.send_frame(pcm, false)
	check(await until(func(): return b.incoming.size() == 2 and c.incoming.size() == 3), "global relay despite local host mute")
	check(not host._voices and not b._voices and not c._voices, "muting is local")
	a.set_muted(1, true)
	check(not a.send_frame(pcm, false) and not a.active_speakers(), "self mute")
	b.set_gain(.5)
	c.set_muted(1, false)
	host.send_frame(pcm, false)
	check(await until(func(): return 0 in c.active_speakers() and 0 in a.active_speakers()), "host global")
	check(await until(func(): return b._voices.has(0) and b._voices[0].player != null), "single frame drains")
	check(not c.team_channel(0) and not b.team_channel(0), "public indicator for both teams")
	check(is_equal_approx(b._voices[0].player.volume_linear, .5), "receive gain")
	await create_timer(.45).timeout
	check(not b.active_speakers() and not b._voices and not b.is_physics_processing(), "silence releases output")
	await stream(host, b, pcm)
	var block := packet.duplicate()
	for n in Voice.BURST + 1:
		block.encode_u16(2, (65534 + n) & 65535)
		check(host._accept(2, block) == (n < Voice.BURST), "wrap and burst limit")
	for n in Voice.MAX_SPEAKERS + 1:
		c._receive(n, packet)
	check(c._voices.size() == Voice.MAX_SPEAKERS, "simultaneous speaker cap")
	c.clear()
	check(not c._voices and not c.active_speakers() and not c._limits, "leave flushes")
	var occupied: Dictionary = host.link._seats
	host.link._seats = {1: 0}
	check(not host.send_frame(pcm, false), "no listeners after last guest left")
	host.link._seats = occupied
	game.s.winner = 0
	check(not host.send_frame(pcm, false), "silent after match")
	finish()
