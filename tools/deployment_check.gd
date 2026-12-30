extends SceneTree
## godot --headless --path prototype --script ../tools/deployment_check.gd -- --silent
## Three independent scenes on local loopback. No directory, profile or microphone.
const Game = preload("res://game.gd")
const Heraldry = preload("res://heraldry.gd")
const Deploy = preload("res://deployment.gd")
const Link = preload("res://net.gd")
const LOOPBACK := "127.0.0.1"
var players := []
var failed := 0
var checks := 0


class Player extends Node:
	var game = Game.new(300)
	var me := 0
	var running := false
	var nickname := ""
	var options := {}
	var speed := 1
	var net = Link.new()
	var lost := false
	var message := ""

	func close_menu():
		pass

	func receive_world(payload: Dictionary) -> bool:
		var world := Game.World.new()
		if not world.load_wire(payload):
			return false
		game = Game.new(300, world)
		return true

	func toast(text: String):
		message = text

	func disconnected(text: String):
		lost = true
		message = text


func _initialize():
	run.call_deferred()


func player(nickname: String) -> Player:
	var p := Player.new()
	p.name = "Player" + str(players.size())
	p.nickname = nickname
	root.add_child(p)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, p.get_path())
	p.net.app = p
	p.add_child(p.net)
	players.append(p)
	return p


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr("FAIL deployment: ", label)
		failed += 1
	return ok


func until(condition: Callable, label: String) -> bool:
	var deadline := Time.get_ticks_msec() + 6000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return check(condition.call(), label)


func finish():
	for p in players:
		p.net.leave()
	print("Deployment: %d checks, %d failed" % [checks, failed])
	quit(int(failed > 0))


func pure():
	var world := Game.World.new()
	var source := Deploy.new()
	source.setup(world.sites, world.capitals, world.scale, world.tiles)
	var packet := source.preview().duplicate(true)
	var view := Deploy.new()
	check(view.read(packet, 4, true) and view.matches(world), "real classic preview")
	check(not view.read(packet, 3, true), "wrong seat count")
	check(not view.read(packet, 4, false), "incomplete custom terrain")
	var settings := {"draw": 150, "peace": 120, "easy": true}
	check(view.read(packet.merged({"schedule": settings}), 4, true) and view.schedule == settings,
		"Custom schedule reaches the guest")
	for bad in [null, 0, [], {}, {"easy": true}, settings.merged({"draw": 75}, true),
			settings.merged({"peace": 0}, true), settings.merged({"easy": 1}, true),
			settings.merged({"draw": 150.}, true), settings.merged({"more": 0})]:
		check(not view.read(packet.merged({"schedule": bad}), 4, true) and view.schedule == settings, "Invalid schedule ignored")
	check(view.read(packet, 4, true) and view.schedule.is_empty(), "Standard lobby clears earlier rules")
	packet.points[0] = Vector2.INF
	check(not view.read(packet, 4, true), "invalid preview point")


func flag_pattern(index: int) -> PackedByteArray:
	var result := PackedByteArray()
	for j in Heraldry.SIZE:
		result.append(posmod(index + j / Heraldry.WIDTH, Heraldry.COUNT))
	return result


func heraldry():
	var sample := flag_pattern(11)
	for i in sample.size():
		sample[i] = i % Heraldry.TOTAL
	var extended := PackedInt32Array([143, 79, 15, 0])
	check(Heraldry.valid(extended, [sample, sample, sample, sample], 4), "Distinct hues with equal low six bits")
	check(Heraldry.inks(extended)[0] == Heraldry.tone(143), "Highest colour maps to its seat")
	check(Heraldry.inks(extended).size() == 16, "Shader uniform always contains 16 colours")
	check(Heraldry.decode(sample.hex_encode().to_upper()) == sample, "hex profile round trip")
	check(Heraldry.decode("").is_empty() and Heraldry.valid_flag(PackedByteArray()), "default emblem")
	for invalid in ["ff".repeat(240), "zz".repeat(240), "-0".repeat(240), "0a".repeat(239), "00".repeat(241)]:
		check(Heraldry.decode(invalid).is_empty(), "reject malformed flags")
	var bad := sample.duplicate()
	bad[3] = Heraldry.TOTAL
	check(not Heraldry.valid_flag(bad) and not Heraldry.valid_flag(""), "palette and type")
	check(not Heraldry.valid(PackedInt32Array([2, 2]), [sample, sample], 2), "no duplicate colours")
	check(not Heraldry.valid(PackedInt32Array([1, Heraldry.TOTAL]), [sample, sample], 2), "no invalid colours")
	check(not Heraldry.valid(PackedInt32Array([1, 2]), [sample], 2), "missing identity")
	for n in range(2, 17):
		var colors := PackedInt32Array()
		var flags := []
		for i in n:
			colors.append(Heraldry.choose(colors, i, 15))
			flags.append(sample)
		check(Heraldry.valid(colors, flags, n), "conflicting preferences resolved")
		var result := Heraldry.order(colors)
		var inks := Heraldry.inks(colors)
		for i in Heraldry.COUNT:
			check(result.count(i) == 1 and inks[i] == Heraldry.PALETTE[result[i]], "distinct colours")
	var g = Game.new(912)
	Heraldry.solo(g, {"flag": sample.hex_encode(), "color": 2})
	check(g.s.colors == PackedInt32Array([2, 1, 0, 3]), "bot yields to solo player")
	check(g.s.flags[0] == sample and g.s.flags[1].is_empty(), "only the player has a custom flag")
	Heraldry.solo(g, {"flag": 777, "color": 200})
	check(g.s.colors == PackedInt32Array([0, 1, 2, 3]) and g.s.flags[0].is_empty(), "corrupt preferences")


func run():
	pure()
	heraldry()
	var host := player("Север")
	var first := player("West")
	var second := player("Юг")
	host.options = {"color": 2, "flag": flag_pattern(0).hex_encode()}
	first.options = {"color": 2, "flag": flag_pattern(1).hex_encode()}
	second.options = {"color": 14, "flag": flag_pattern(2).hex_encode()}
	check(host.game.set_teams(Game.COOP, 3), "co-op setup")
	check(host.game.configure_match(150, 180, true), "Set a slower game before the host opens admission")
	if not check(host.net.host(3, 1, LOOPBACK), "bind loopback"):
		return finish()
	check(not host.net.remove_guest(1), "host cannot remove self")
	if not check(first.net.join(LOOPBACK), "first join"):
		return finish()
	if not await until(func(): return first.net.humans == 2, "first admission"):
		return finish()
	check(not first.net.lock_room(true) and not first.net.remove_guest(1), "guest cannot moderate")
	check(second.net.join(LOOPBACK), "second join")
	if not await until(
		func(): return second.net.humans == 3 and first.net.member_names == PackedStringArray(["Север", "West", "Юг"]),
		"joined players see the same roster"
	):
		return finish()
	var expected := PackedInt32Array([2, 1, 14])
	if not await until(
		func(): return second.net.member_colors == expected and first.net.member_colors == expected,
		"host resolves competing saved preferences"
	):
		return finish()
	for p in players:
		check(p.net.member_flags == [flag_pattern(0), flag_pattern(1), flag_pattern(2)], "flags in lobby")
		check(p.net.deployment.schedule == {"draw": 150, "peace": 180, "easy": true}, "Same custom timing before launch")
	check(not second.net.color_available(2) and second.net.color_available(14), "only free or own colours")
	check(not second.net.set_identity(2, flag_pattern(4)), "no stealing a human colour")
	check(not host.net.set_identity(-2, flag_pattern(1)), "invalid colour")
	check(not first.net.set_identity(4, PackedByteArray([1])), "short flag")
	check(host.net.set_identity(3, flag_pattern(4)), "host changes colour and flag")
	check(second.net.set_identity(10, flag_pattern(6)), "guest changes colour and flag")
	if not await until(
		func(): return first.net.member_colors == PackedInt32Array([3, 1, 10]) and first.net.member_flags[2] == flag_pattern(6),
		"lobby receives profile edits"
	):
		return finish()
	var old: int = host.net._seats.find_key(1)
	check(host.net.lock_room(true), "lock admission")
	if not await until(func(): return second.net.entry_locked, "guests see the lock"):
		return finish()
	check(host.net.remove_guest(old) and not host.net.remove_guest(old), "kick is applied exactly once")
	if not await until(
		func(): return first.lost and second.me == 1 and second.net.humans == 2,
		"remaining player is reseated"
	):
		return finish()
	check(second.net.member_names == PackedStringArray(["Север", "Юг"]), "departed name removed")
	check(second.net.color_available(1) and second.net.member_colors == PackedInt32Array([3, 10]), "seat freed")
	check(host.net.start_game(), "two of three seats can start")
	check(not host.net.placement.active and not host.net.lock_room(false), "freeze configuration")
	if not await until(func(): return second.running and host.running, "early start completed"):
		return finish()
	for p in [host, second]:
		check(p.net.player_limit == 2 and p.net.bot_count == 2, "empty slot becomes bot")
		check(p.game.draw_interval == 150 and p.game.peace_until == 180 and p.game.planner.gentle,
			"Custom rules survive a kick and an early launch")
		check(p.game.map_data.capitals == [0, 5, 10, 15], "same starting layout")
		check(p.game.s.names == ["Север", "Юг", "", ""], "nicknames follow occupied seats")
		check(p.game.s.colors == PackedInt32Array([3, 10, 2, 0]), "colours follow seats, not teams")
		check(p.game.s.flags == [flag_pattern(4), flag_pattern(6), PackedByteArray(), PackedByteArray()], "flags after kick")
		check(not p.net.set_identity(2, flag_pattern(2)), "freeze colours on launch")
		check(p.game.s.sides == [0, 0, 1, 1], "empty human seat joins the bot team")
	check(host.net.bots() == [2, 3], "host drives both bots")
	check(second.game.s.land == host.game.s.land, "same map ownership")
	second.net.leave()
	if not await until(func(): return host.net.humans == 1, "disconnect after start"):
		return finish()
	check(host.net.bots() == [1, 2, 3], "running seats no longer move")
	check(host.game.s.flags[1] == flag_pattern(6) and host.game.s.colors[1] == 10, "bot inherits identity")
	host.net.leave()
	host.game = Game.new(301)
	check(host.game.set_teams(Game.COOP, 3) and host.net.host(3, 1, LOOPBACK), "another lobby")
	check(not host.net.entry_locked and not host.net.placement.active, "fresh lobby state")
	check(host.net.start_game(), "host can launch alone")
	check(host.running and host.game.capital(0) == 0 and host.game.s.who[0] == 0, "real starting ownership")
	check(host.net.bots() == [1, 2, 3] and host.game.s.sides == [0, 0, 1, 1], "one ally in a solo co-op")
	host.net.leave()

	# Start on the same frame the guest arrives, before their profile RPC.
	host.game = Game.new(302)
	if not check(host.net.host(2, 2, LOOPBACK), "fast-start lobby"):
		return finish()
	host.net.multiplayer.peer_connected.connect(
		func(_id): check(host.net.start_game(), "launch before nickname"), CONNECT_ONE_SHOT
	)
	if not check(second.net.join(LOOPBACK), "rejoin with saved profile"):
		return finish()
	if not await until(func(): return host.running and second.running, "instant launch"):
		return finish()
	for p in [host, second]:
		check(p.game.s.colors == PackedInt32Array([2, 14, 0, 3]), "fast start keeps colours")
		check(not p.net.deployment.schedule and not p.game.planner.gentle and p.game.draw_interval == 90 and p.game.peace_until == 50,
			"No rule carryover when immediately starting a default room")
		check(p.game.s.flags[1] == flag_pattern(2) and p.game.s.names[1] == "Юг", "fast start keeps flag and name")
	finish()
