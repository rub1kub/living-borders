extends SceneTree
## Resolve real attacks. Exact transfers remain between the two owners.
const Game = preload("res://game.gd")
const Net = preload("res://net.gd")
const Combat = preload("res://ui/combat.gd")
const L = preload("res://i18n/catalog.gd")
var checked := 0
var failures := 0


func check(ok: bool, why: String):
	checked += 1
	if not ok:
		failures += 1
		printerr("FAIL ", why)


func battle(g, f: int, town: int, wins: bool) -> Dictionary:
	var defend: int = g.defence(town)
	var route: int = g.route(f, town)
	check(route >= 0, "A real staging town has access to the district")
	if route < 0:
		return {}
	var job := {
		"kind": Game.ATTACK, "a": route, "b": town,
		"f": f, "units": 3, "power": defend + int(wins),
		"start": g.s.t - 18, "clash": g.s.t - 6, "end": g.s.t
	}
	g.s.jobs.append(job)
	g.finish(job)
	return g.s.f[f].reports.front()


func fixture():
	var g = Game.new(254)
	g.s.t = 54
	g.s.next = 9999
	g.act(1, Game.TREATY, 0, g.treaties.WAR)
	# The northern player lands at town 3 via 8. Town 2 is the real
	# front shared by both countries, also reachable from capital 0.
	g.s.who[8] = 1
	g.s.who[3] = 1
	g.s.who[2] = 0
	g.s.f[0].gold = 20
	g.s.f[1].gold = 20
	return g


func _init():
	L.select("ru")
	var g = fixture()
	var s: Dictionary = g.s
	var first := battle(g, 1, 2, false)
	check(s.who[2] == 0 and not first.won and not first.has("loot"), "defender wins ties")
	check(s.aftermath.size() == 1 and not s.aftermath[0].won and s.aftermath[0].loot == 0, "repulse")
	check(s.f[0].gold == 20 and s.f[1].gold == 20, "no theft on failure")
	var win := battle(g, 1, 2, true)
	check(s.who[2] == 1 and s.f[0].gold == 18 and s.f[1].gold == 22, "transfer, no minted gold")
	check(win.loot == 2 and s.f[0].reports.front() == win and s.f[2].reports.is_empty(), "private report")
	check(s.aftermath[1].loot == 1 and not s.aftermath[1].has("power"), "only public effects")
	check(Net._valid_aftermath(s.aftermath, s.t, s.who.size(), g.seats), "valid shared replay")
	for pair in [["target", -1], ["source", s.who.size()], ["time", s.t + 1], ["attacker", -1],
			["won", 2], ["defender", g.seats], ["time", s.t - Game.AFTERMATH_TIME], ["loot", 9]]:
		var bad: Dictionary = s.aftermath[1].duplicate()
		bad[pair[0]] = pair[1]
		check(not Net._valid_aftermath([bad], s.t, s.who.size(), g.seats), "invalid " + pair[0])
	for language in ["ru", "en"]:
		L.select(language)
		var screen := Combat.new()
		for f in 2:
			var line := screen.losses({"me": f}, win)
			var key := "combat.trophy" if f == 1 else "combat.plundered"
			check(line.ends_with(L.t(key) % 2), "both owners see exact cost in " + language)
	for tick in Game.AFTERMATH_TIME - 1:
		g.tick([])
	check(s.aftermath.size() == 2, "simultaneous results preserved")
	g.tick([])
	check(s.aftermath.is_empty(), "expired effects released")
	var before: int = s.f[0].gold
	var retaken := battle(g, 0, 2, true)
	check(retaken.won and not retaken.has("loot") and s.f[0].gold == before, "no repeat farming")
	s.t = 54 + Game.RECOVERY_TIME
	check(battle(g, 1, 2, true).get("loot", 0) == 2, "recovered")
	for gold in [0, Game.START_GOLD, Game.START_GOLD + 1]:
		var other = fixture()
		other.s.f[0].gold = gold
		var due := maxi(0, gold - Game.START_GOLD)
		var receipt := battle(other, 1, 2, true)
		check(other.s.f[0].gold == gold - due and receipt.get("loot", 0) == due, "starting stock protected")
	for town in [g.BEACON, g.capital(0)]:
		var other = fixture()
		other.s.who[town] = 0
		var receipt := battle(other, 1, town, true)
		check(not receipt.has("loot") and other.s.f[0].gold == 20, "objective exempt")
		check(other.s.aftermath.is_empty() == (town == g.BEACON), "no houses at the beacon")
	print("Aftermath: %d checks, %d failures" % [checked, failures])
	quit(int(failures > 0))
