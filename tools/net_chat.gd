extends SceneTree
## godot --headless --path prototype --script ../tools/net_chat.gd
## Four separate multiplayer trees, one ephemeral loopback port, no profile or lobby.
const Game = preload("res://game.gd")
var peers := []
var checks := 0
var failed := 0


class Link extends "res://net.gd":
	func _ready():
		# Keep the real seat table but avoid starting map synchronisation.
		multiplayer.peer_disconnected.connect(func(id): _seats.erase(id))


class Probe extends "res://comms.gd":
	var incoming := []

	func _receive(sender: int, team: bool, text: String):
		# Count deliveries before client-side eligibility and mute filtering.
		incoming.append([sender, team])
		super._receive(sender, team, text)


func _initialize():
	run.call_deferred()


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL chat: ", label)
	return ok


func until(condition: Callable) -> bool:
	var end := Time.get_ticks_msec() + 3000
	while not condition.call() and Time.get_ticks_msec() < end:
		await process_frame
	return condition.call()


func spawn(peer: ENetMultiplayerPeer, game):
	var seat := peers.size()
	var branch := Node.new()
	branch.name = "Player%d" % seat
	root.add_child(branch)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, branch.get_path())
	api.server_relay = false
	api.multiplayer_peer = peer
	var link := Link.new()
	link.mode = link.HOST if seat == 0 else link.CLIENT
	link._peer = peer
	link.player_limit = 4
	link._active = true
	link.app = {"game": game, "me": seat, "running": true}
	branch.add_child(link)
	var chat := Probe.new()
	chat.name = "Comms"
	chat.link = link
	link.comms = chat
	link.add_child(chat)
	peers.append(chat)
	peers[0].link._seats[peer.get_unique_id()] = seat


func finish():
	for chat in peers:
		chat.link.leave()
	print("ENet chat: %d checks, %d failed" % [checks, failed])
	quit(int(failed > 0))


func run():
	var game := Game.new()
	check(game.set_teams(Game.TWO_TEAMS, 4), "configure teams")
	var server := ENetMultiplayerPeer.new()
	server.set_bind_ip("127.0.0.1")
	if not check(server.create_server(0, 3) == OK, "ephemeral loopback server"):
		return finish()
	spawn(server, game)
	for i in 3:
		var client := ENetMultiplayerPeer.new()
		client.set_bind_ip("127.0.0.1")
		if not check(client.create_client("127.0.0.1", server.host.get_local_port()) == OK, "client"):
			return finish()
		spawn(client, game)
	var host: Probe = peers[0]
	var a: Probe = peers[1]
	var b: Probe = peers[2]
	var c: Probe = peers[3]
	if not check(await until(func(): return host.multiplayer.get_peers().size() == 3), "joined"):
		return finish()
	var id := a.multiplayer.get_unique_id()
	check(not host._route(0, false, "x"), "unassigned peer")
	host.link._active = false
	check(not host._route(id, true, "x"), "before start")
	host.link._active = true
	a._request.rpc_id(1, true, "  Один\r\n  два\u202e ")
	a._request.rpc_id(1, false, "x")
	check(await until(func(): return c.incoming.size() == 1), "team received")
	check(host._route(1, false, "x"), "host to match")
	check(await until(func(): return b.incoming.size() == 1 and a.incoming.size() == 2 and c.incoming.size() == 2), "broadcast")
	check(host.incoming == [[0, false]] and b.incoming == [[0, false]], "no enemy team deliveries")
	check(a.incoming == [[1, true], [0, false]] and a.incoming == c.incoming, "host identity, echo and rate limit")
	check(c._messages.size() == 2 and c._messages[1].text == "Один два", "sanitised text")
	host._muted[2] = true
	b._request.rpc_id(1, true, "x")
	check(await until(func(): return b.incoming.size() == 2), "other team")
	check(host.incoming.back() == [2, true] and host._messages.size() == 1, "mute affects local history only")
	check(a.incoming.size() == 2 and c.incoming.size() == 2, "second team isolated")
	host._next.clear()
	check(host._route(1, true, "x"), "host to allies")
	check(await until(func(): return b.incoming.back() == [0, true]), "host team echo")
	game.set_teams(Game.FREE_FOR_ALL, 4)
	check(not host._route(id, true, "x"), "no team fallback in free-for-all")
	for bad in [[1, "x"], [false, []], [false, "x".repeat(host.LIMIT + 1)], [false, " \u200b"]]:
		host._next.clear()
		check(not host._route(id, bad[0], bad[1]), "invalid request")
	host._next.clear()
	a._request.rpc_id(1, false, "x")
	check(await until(func(): return peers.all(func(p): return p.incoming.back() == [1, false])), "guest to match")
	check(a.incoming.size() == 3 and c.incoming.size() == 3, "host team excluded both opponents")
	game.set_teams(Game.TWO_TEAMS, 4)
	check(a.has_team() and host.has_team(), "both teams available")
	var enemies := [host.incoming.size(), b.incoming.size()]
	host._next.clear()
	a._request.rpc_id(1, true, "/pin 420 210")
	if check(await until(func(): return c._messages[0].has("pin") and a._messages[0].has("pin")), "ally and sender receive pin"):
		check(c._messages[0].pin == Vector2i(420, 210) and c._messages[0].seat == 1, "authenticated point and author")
	for kind in ["guard", "attack"]:
		host._next.clear()
		a._request.rpc_id(1, true, "/pin 420 210 " + kind)
		check(await until(func(): return a._messages[0].get("kind") == kind and c._messages[0].get("kind") == kind),
			"private tactical signal " + kind)
		check(c._messages[0].pin == Vector2i(420, 210), "same location")
	check(enemies == [host.incoming.size(), b.incoming.size()], "other team including host gets no pin delivery")
	for bad in ["/pin 840 2", "/pin -1 6", "/pin 5 480", "/pin 1e5 0", "/pin 2 3 4", "/pin 2 3 guard extra", "/pin 2 3 unknown", "/pin 999999999999999999 2"]:
		a._receive(3, true, bad)
		check(not a._messages[0].has("pin"), "reject invalid map position")
	a._receive(0, false, "/pin 1 1 attack")
	check(not a._messages[0].has("pin"), "public text cannot create a signal")
	a._muted[3] = true
	a._receive(3, true, "/pin 1 1 guard")
	check(not a._messages[0].has("pin"), "mute applies to map signals")
	c.link._peer.disconnect_peer(1)
	check(await until(func(): return not a.has_team()), "lost last ally")
	check(host.has_team() and b.has_team(), "remaining allies")
	host._next.clear()
	check(not host._route(id, true, "x"), "no self-only team echo")
	check(game.set_teams(Game.COOP, 3), "configure co-op")
	host._next.clear()
	a._request.rpc_id(1, true, "x")
	check(await until(func(): return host.incoming.back() == [1, true] and b.incoming.back() == [1, true]), "co-op across seat parity")
	finish()
