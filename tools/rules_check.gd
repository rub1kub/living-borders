extends SceneTree
## All screens and the wire protocol use one capacity table.
const Rules = preload("res://match_rules.gd")
const Game = preload("res://game.gd")
var checks := 0
var failed := 0


func check(condition: bool, label: String):
	checks += 1
	if not condition:
		failed += 1
		printerr("FAIL ", label)


func configuration():
	var g := Game.new(79)
	check(g.draw_interval == 90 and g.peace_until == 50 and not g.planner.gentle, "default match")
	check(g.configure_match(60, 120, true), "custom match")
	for value in [-1, 0, 49, 59, 75, 119, 149, 151, 181, 999]:
		check(not g.configure_match(value, 180, false), "invalid interval %d" % value)
		check(not g.configure_match(150, value, false), "invalid peace %d" % value)
	g.tick([])
	check(not g.configure_match(150, 180, false), "cannot extend peace after the first tick")
	check(g.draw_interval == 60 and g.peace_until == 120 and g.planner.gentle, "no partial changes")


func draws(interval: int, peace: int):
	var g := Game.new(79)
	var label := "draws %d/%d " % [interval, peace]
	check(g.configure_match(interval, peace, false), label + "configuration")
	var p = g.s.f[0]
	for hand in 4:
		var due := 45 + interval * hand
		for tick in range(g.s.t + 1, due):
			g.tick([])
		check(g.s.t == due - 1 and g.s.next == due and g.s.deal == hand and p.choices == maxi(0, hand - 1),
			label + "pending until %d" % due)
		var auto: int = p.auto
		var before: int = p.cards[auto] if auto >= 0 else 0
		g.tick([])
		check(g.s.next == due + interval and g.s.deal == hand + 1 and p.draft == g.s.deal
			and p.hand.size() == 3 and p.auto in p.hand, label + "new hand at %d" % due)
		check(p.choices == hand and (hand == 0 or (auto >= 0 and p.cards[auto] == before + 1)),
			label + "only the announced card is taken at %d" % due)
		check(not g.act(0, Game.PICK, p.auto, hand), label + "late pick cannot consume the new hand")


func opening(interval: int, peace: int, beacon: bool):
	# Use a real pair of settlements across the bay. The route and price
	# must allow a march immediately after the declaration becomes legal.
	var g := Game.new(79)
	g.s.beacon = beacon
	var label := "opening %d/%d beacon=%s " % [interval, peace, beacon]
	check(g.configure_match(interval, peace, false), label + "setup")
	check(g.act(0, Game.SETTLE, 3) and g.act(1, Game.SETTLE, 8), label + "settlements")
	for tick in peace - 1:
		g.tick([])
	var p = g.s.f[1]
	var funds := Vector3i(p.g, p.w, p.u)
	var quote = g.rate(1, 3, Game.ATTACK)
	check(quote.err == g.peace_notice() and "%02d:%02d" % [peace / 60, peace % 60] in quote.err,
		label + "correct deadline")
	check(not g.act(1, Game.TREATY, 0, g.treaties.WAR) and not g.act(1, Game.ATTACK, 3)
		and g.s.wars.is_empty() and g.s.jobs.is_empty() and funds == Vector3i(p.g, p.w, p.u),
		label + "no early commitment or charge")
	g.tick([])
	check(not g.act(1, Game.ATTACK, 3), label + "declaration still required")
	check(g.act(1, Game.TREATY, 0, g.treaties.WAR) and g.act(1, Game.ATTACK, 3)
		and g.job_at(3).get("start") == peace, label + "legal on the exact tick")


func bot_opening(interval: int, peace: int, beacon: bool):
	var g := Game.new(79)
	g.s.beacon = beacon
	var bots := range(g.seats)
	check(g.configure_match(interval, peace, false), "bot timing")
	var first_war := -1
	var first_attack := -1
	while g.s.t < peace + 90 and g.s.winner < 0:
		g.tick(bots)
		if first_war < 0 and g.s.wars:
			first_war = g.s.t
		for job in g.s.jobs:
			if job.kind == Game.ATTACK and first_attack < 0:
				first_attack = job.start
	check(first_war >= peace and first_attack >= first_war, "bots respect opening peace %d" % peace)


func _init():
	var expected := {1: [20, 4], 3: [60, 12], 6: [240, 16], 9: [540, 16]}
	for k in [-12, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 999]:
		var row = expected.get(k, [0, 0])
		check(Rules.towns(k) == row[0] and Rules.capacity(k) == row[1], "sizes %d" % k)
		check(Rules.grid(k) == (Vector2i(280, 160) * k if k in expected else Vector2i.ZERO), "grid %d" % k)
		for people in range(-1, 19):
			for bots in range(-1, 19):
				var ok = people > 0 and bots >= 0 and people + bots >= 2 and people + bots <= row[1]
				check(Rules.valid(k, people, bots) == ok, "seats %d/%d/%d" % [k, people, bots])
	check(Rules.grid(9).x * Rules.grid(9).y == 3628800, "giant ownership budget")
	check(Rules.classic_starts(2) == [0, 10], "opposite shores in a duel")
	check(Rules.classic_starts(5).is_empty(), "classic size limit")
	configuration()
	for peace in [50, 120, 180]:
		for interval in [60, 90, 150]:
			draws(interval, peace)
			for beacon in [false, true]:
				opening(interval, peace, beacon)
	bot_opening(60, 120, false)
	bot_opening(150, 180, true)
	print("Match rules: %d checks, %d failures" % [checks, failed])
	quit(int(failed > 0))
