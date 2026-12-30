extends SceneTree
## Start server/rooms.py on loopback before running. WSS can be selected via
## TIDE_DIRECTORY and TIDE_DIRECTORY_CA. No audio or clipboard access.
const Directory = preload("res://directory.gd")
const Game = preload("res://game.gd")
var checks := 0
var peers := []
var failure := false


func _initialize():
	if DisplayServer.get_name() != "headless" or "--silent" not in OS.get_cmdline_user_args():
		printerr("Run headless with -- --silent")
		quit(1)
		return
	run.call_deferred()


func create_app(label: String):
	var branch := Node.new()
	branch.name = "Isle" + str(peers.size())
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var app = load("res://main.tscn").instantiate()
	branch.add_child(app)
	app.nickname = label
	if not app.directory.configured:
		app.directory.configure("ws://127.0.0.1:28743")
	peers.append(app)
	return app


func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		printerr("FAIL directory ", message)
		for app in peers:
			printerr("  ", app.page, " ", app.directory.status, " ", app.net.status, " ", app.notice)
		failure = true
	return ok


func until(test: Callable, label: String, ms := 20000) -> bool:
	var deadline := Time.get_ticks_msec() + ms
	while not test.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return check(test.call(), label)


func finish():
	for app in peers:
		app.directory.stop()
		app.net.leave()
		app.get_parent().queue_free()
	await process_frame
	if not failure:
		print("PASS directory: ", checks, " checks, public and private rooms, ready, delta, orders, chat and leave")
	quit(int(failure))


func visible(browser, code: String) -> bool:
	for room in browser.rooms:
		if room.code == code:
			return true
	return false


func test_room(host, guest, private_session: bool):
	var d = host.directory
	var browse = guest.directory
	host.options.color = 6
	host.options.flag = "0305".repeat(120)
	guest.options.color = 14
	guest.options.flag = "020f".repeat(120)
	host.tap("online", Vector2.ZERO)
	host.tap("server_create", Vector2.ZERO)
	host.tap("private" if private_session else "public", Vector2.ZERO)
	if not check(host.page == "network" and d.online and d.public_room != private_session, "visibility setting"):
		return
	host.tap("world_size_1", Vector2.ZERO)
	if private_session:
		# Deliberately leave one human seat vacant in the relay match.
		if host.room.bots == 2:
			host.tap("bots_less", Vector2.ZERO)
		host.tap("players_more", Vector2.ZERO)
	if host.room.bots == 0:
		host.tap("bots_more", Vector2.ZERO)
	host.tap("team_2", Vector2.ZERO)
	host.tap("host", Vector2.ZERO)
	if not await until(func(): return host.page == "lobby", "room created"):
		return
	var code: String = d.code
	var invitation: String = d.invitation(host)
	check(code.length() == 8 and invitation.length() == 9, "ID grouped by four")
	check(Directory.normalized(invitation.to_lower()) == code, "copy and paste ID")
	guest.tap("online", Vector2.ZERO)
	if not await until(func(): return browse.connected and not browse.busy, "server list"):
		return
	check(visible(browse, code) != private_session, "only public rooms appear")
	if private_session:
		guest.tap("join_page", Vector2.ZERO)
		guest.addr.text = invitation
		guest.tap("join_now", Vector2.ZERO)
	else:
		guest.tap("server_join_" + code, Vector2.ZERO)
	if not await until(func(): return host.net.humans == 2 and guest.net.humans == 2, "join and account"):
		return
	check(guest.me == 1 and host.me == 0 and browse.code == code, "distinct seats, same room")
	if not await until(
		func(): return guest.net.member_colors == PackedInt32Array([6, 14]) and guest.net.member_flags[0] == host.options.flag.hex_decode(),
		"lobby colours and flags"
	):
		return
	if not private_session:
		guest.tap("esc", Vector2.ZERO)
		if not await until(func(): return host.net.humans == 1, "vacated seat"):
			return
		host.tap("esc", Vector2.ZERO)
		guest.tap("esc", Vector2.ZERO)
		host.tap("esc", Vector2.ZERO)
		return
	check(host.net.player_limit == 3 and guest.net.bot_count == 1, "one vacancy before start")
	var homes: Array = host.game.map_data.capitals.duplicate()
	host.tap("begin", Vector2.ZERO)
	if not await until(func(): return host.running and guest.running, "match startup", 45000):
		return
	if "--placement" in OS.get_cmdline_user_args():
		var phase = host.net.placement
		if not check(phase.active and guest.net.placement.active, "both clients reached placement"):
			return
		var first: Vector2 = phase.suggest(host.game, 2)
		var second: Vector2 = phase.suggest(host.game, 3)
		if not check(host.net.request_home(first), "host choice"):
			return
		if not await until(func(): return guest.net.placement.homes[0] == first, "relay reservation"):
			return
		check(host.game.s.t == 0 and guest.game.s.t == 0, "clocks frozen")
		if not check(guest.net.request_home(second), "guest choice"):
			return
		if not await until(func(): return not phase.active and not guest.net.placement.active, "both players ready"):
			return
		check(host.game.positions[homes[0]] == first and guest.game.positions[homes[1]] == second,
			"personal choices survive the first snapshot")
		check(host.game.positions == guest.game.positions, "identical relocated capitals")
	host.set_process(false)
	var h = host.game
	var g = guest.game
	check(h.s.team_mode == Game.COOP and g.allied(0, 1), "co-op")
	check(host.net.bots() == [2, 3] and guest.net.bot_count == 2, "vacancy becomes a bot")
	check(h.s.sides == [0, 0, 1, 1] and h.s.sides == g.s.sides, "bots join opposing side")
	check(g.capital(0) == homes[0] and g.capital(1) == homes[1] and g.s.land == h.s.land, "identical starts")
	check(g.s.relations.size() == g.seats - 1 and not g.s.relations.has(g.edge(0, 2)), "third-party trust hidden")
	check(g.s.flags == h.s.flags and g.s.flags[1] == guest.options.flag.hex_decode(), "pixel flags")
	check(g.s.colors == h.s.colors and g.s.colors[0] == 6 and g.s.colors[1] == 14, "country colours")
	check(h.s.names == g.s.names and h.s.names[0] == "Мая" and g.s.names[1] == "River", "nicknames")
	check(h.s.f[1].guard and g.s.f[1].guard, "default automatic defence")
	check(guest.net.play(Game.GUARD, 0, 0), "guest order")
	guest.net.comms._open(guest)
	guest.net.comms._submit("North")
	guest.net.comms.close()
	if not await until(func(): return not h.s.f[1].guard and not g.s.f[1].guard and host.net.comms._messages.size() == 1, "orders and team chat"):
		return
	check(host.net.comms._messages[0].team and host.net.comms._messages[0].text == "North", "team routing")
	h.s.f[1].w += 20
	var site: int = h.capital(1)
	var point: Vector2 = Game.Works.suggest(h, 1, site, Game.Works.FORT)
	if not check(point.is_finite(), "fort placement"):
		return
	check(guest.net.play_work(Game.Works.FORT, point), "guest building order")
	if not await until(func(): return g.s.works.size() == 1, "fort synchronized"):
		return
	for i in range(h.s.t, h.s.next):
		h.tick(host.net.bots())
	host.net.sync()
	if not await until(func(): return g.s.t == h.s.t, "first deal"):
		return
	check(g.s.f[1].hand.size() == 3 and g.s.f[0].hand.is_empty(), "draft privacy")
	check(guest.net.play_upgrade(0), "remote improvement")
	if not await until(func(): return g.s.works[0].has("upgrade_end"), "upgrade synchronized"):
		return
	check(not host.net.play_upgrade(0) and not guest.net.play_upgrade(0), "cannot upgrade twice or upgrade opponent")
	for i in Game.Works.UPGRADE_TIME:
		h.tick(host.net.bots())
	host.net.sync()
	if not await until(func(): return g.s.t == h.s.t, "level II"):
		return
	check(Game.Works.fort_bonus(g, site) == 3 and g.s.land == h.s.land, "effects and territory match")
	check(not host.net.play(Game.TREATY, 1, h.treaties.WAR), "cannot declare against a teammate")
	if g.can_declare(1, 2):
		check(guest.net.play(Game.TREATY, 2, g.treaties.WAR), "guest declares war")
		if not await until(func(): return h.at_war(1, 2) and g.at_war(2, 1), "war synchronized"):
			return
	check(g.s.wars == h.s.wars and g.s.land == h.s.land, "war does not transfer territory")
	host.net.leave()
	await until(func(): return guest.net.mode == 0 and not guest.running, "host disconnect")


func run():
	check(Directory.PROTOCOL == 9 and Directory.compatible({"v": 9.}), "protocol 9 reply")
	for reply in [{}, {"v": 6.}, {"v": 7.}, {"v": 8.}, {"v": 9.5}, {"v": "9"}, {"v": true}]:
		check(not Directory.compatible(reply), "incompatible room acknowledgement")
	var host = create_app("Мая")
	var guest = create_app("River")
	await process_frame
	check(Directory.normalized("ab-123") == "" and Directory.normalized("127.0.0.1") == "", "codes and addresses differ")
	await test_room(host, guest, false)
	if not failure:
		await test_room(host, guest, true)
	await finish()
