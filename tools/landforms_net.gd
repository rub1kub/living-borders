extends "placement_check.gd"
## Local ENet only. Run with -- --silent --placement.
## As in the release, the guest receives the lobby thumbnail before the map.
const Map = preload("res://maps/world.gd")


func transfer(host, guest, key: String, seed_value: int) -> bool:
	var tiles := Map.make_tiles(key, seed_value, 55)
	var world := Map.new()
	if not check(world.configure(key, seed_value, "", tiles, [], 3, 4), key + " setup"):
		return false
	host.game = Game.new(seed_value, world)
	guest.game = Game.new(seed_value)
	if not check(host.net.host(2, 2, LOOPBACK), key + " bind") or not check(guest.net.join(LOOPBACK), key + " join"):
		return false
	if not await until(func(): return guest.net.humans == 2 and host.net.member_names[1] == guest.nickname, key + " lobby"):
		return false
	check(guest.net.map_kind == key and guest.net.deployment.tiles == tiles, key + " lobby geography")
	if not check(host.net.start_game(), key + " launch"):
		return false
	if not await until(func(): return host.net.placement.active and guest.net.placement.active, key + " both placing"):
		return false
	var h = host.net.placement
	var g = guest.net.placement
	var peer = guest.game.map_data
	check(peer.kind == key and peer.seed == seed_value and peer.tiles == world.tiles, key + " terrain")
	check(peer.sites == world.sites and peer.edges == world.edges and peer.waterways == world.waterways,
		key + " roads and crossings")
	var first: Vector2 = h.suggest(host.game, 0)
	if not check(host.net.request_home(first), key + " reserve"):
		return false
	if not await until(func(): return g.homes[0] == first, key + " visible reservation"):
		return false
	if not check(guest.net.request_home(g.suggest(guest.game, 1)), key + " guest choice"):
		return false
	if not await until(func(): return not h.active and not g.active, key + " ready"):
		return false
	compare_starts(host, guest)
	host.game.tick(host.net.bots())
	host.net.sync()
	if not await until(func(): return guest.game.s.t == 1, key + " first live update"):
		return false
	print("PASS loopback ", key)
	return true


func run():
	var host := player("Host")
	var guest := player("Guest")
	for n in Map.LANDFORMS.size():
		var ok := await transfer(host, guest, Map.LANDFORMS[n], 12071 + n)
		guest.net.leave()
		host.net.leave()
		if not ok:
			break
	finish()
