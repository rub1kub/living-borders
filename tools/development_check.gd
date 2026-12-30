extends "first_input.gd"
## godot --headless --path prototype --script ../tools/development_check.gd -- --silent
## With a renderer add --shots, optionally --large. Never connects to a host.
const Game = preload("res://game.gd")
const Ages = Game.Chronicle
const W = Game.Works
const M = Game.Muster


func choices():
	for side in 2:
		var g := Game.new(17)
		var p: Dictionary = g.s.f[0]
		var wallet := Vector3i(p.gold, p.g, p.w)
		for era in range(1, 25):
			var option := Ages.first_option(era) + side
			var cmd := Ages.command(era, side)
			check(not g.act(0, Game.TRAIN, cmd), "Early choice rejected %d" % era)
			p.era = era
			var stat: String = Ages.EFFECTS[option]
			var before: int = g.perk(0, stat)
			check(g.act(0, Game.TRAIN, cmd) and g.perk(0, stat) == before + Ages.AMOUNTS[option],
				"Permanent effect " + stat)
			check(not g.act(0, Game.TRAIN, cmd) and not g.act(0, Game.TRAIN, Ages.command(era, 1 - side)),
				"One decision per era")
		check(Ages.valid(p) and p.charters.size() == 24 and wallet == Vector3i(p.gold, p.g, p.w),
			"Three cycles without charges")
		var record: Dictionary = app.net._public_countries(g.s.f)[0]
		check(record.charters == p.charters and Ages.valid(record), "Public choices reach the opponent")
		record.charters[0] = 15
		check(not Ages.valid(record) and Ages.valid(p), "Reject a charter from the wrong era")
		var bot: Dictionary = g.s.f[1]
		bot.era = 15
		Ages.auto_charter(g, 1)
		check(Ages.pending(bot) == 0 and Ages.valid(bot), "AI can catch up when handed a seat")
	for id in 11:
		var g := Game.new(17)
		var p: Dictionary = g.s.f[0]
		var home: int = g.capital(0)
		g.s.t = 10
		g.s.works.append({"kind": Ages.SITES[id], "home": home, "f": 0, "end": 1,
			"start": 0, "pos": g.positions[home], "launch": g.positions[home]})
		p.era = id / 2 + 1
		for earlier in range(1, p.era):
			g.act(0, Game.TRAIN, Ages.command(earlier, 0))
		var before: int = output(g, id)
		check(g.act(0, Game.TRAIN, Ages.command(p.era, id % 2)) and output(g, id) == before + 1,
			"Existing building benefits " + str(id))
	check(M.blocker(0, 8, 8) == M.AT_LIMIT and M.blocker(1, 7, 8) == M.BOOKED
		and M.blocker(3, 1, 8) == M.QUEUE_FULL and M.blocker(1, 3, 8) == M.OPEN,
		"Distinguish full reserve, paid orders and queue size")


func country_with(rule: int, repeats := 1):
	var g := Game.new(17)
	var p: Dictionary = g.s.f[0]
	p.era = rule - Ages.BARTER + 1 + (repeats - 1) * Ages.NAMES.size()
	for n in range(1, p.era + 1):
		var side := 2 if Ages.charter(n, 2) == rule else 0
		check(g.act(0, Game.TRAIN, Ages.command(n, side)), "Pick a rule with the host command")
	check(Ages.valid(p) and Ages.rank(p, rule) == repeats, "Rule stacks across cycles")
	return g


func rules():
	var live := Game.new(17)
	var wallet: Dictionary = live.s.f[0]
	wallet.era = 1
	wallet.g = 4
	wallet.w = 15
	Ages.auto_charter(live, 0)
	check(wallet.charters == PackedByteArray([Ages.BARTER]), "AI trades surplus wood in a food shortage")
	live.s.t = 13
	wallet.u = live.cap(0)
	live.tick([])
	check(wallet.g == 4 and wallet.w == 15, "No early barter between harvests")
	var gains = live.income(0)
	live.tick([])
	check(wallet.g == 6 + gains[0] and wallet.w == 12 + gains[1], "Barter before normal income on tick 15")
	var g = country_with(Ages.BARTER)
	var p: Dictionary = g.s.f[0]
	g.s.t = 15
	p.g = 5
	p.w = 14
	Ages.advance(g, 0)
	check(p.g == 5 and p.w == 14, "Keep small stocks untouched")
	p.w += 1
	Ages.advance(g, 0)
	check(p.g == 7 and p.w == 12, "A surplus of timber buys food")
	g = country_with(Ages.WATCH)
	p = g.s.f[0]
	p.u = 1
	g.s.jobs = [{"kind": Game.ATTACK, "b": g.capital(1)}]
	Ages.advance(g, 0)
	check(p.u == 1, "No watch in another country")
	g.s.jobs[0].b = g.capital(0)
	Ages.advance(g, 0)
	check(p.u == 2, "Watcher joins the defending reserve")
	p.u = g.cap(0) + 1
	Ages.advance(g, 0)
	check(p.u == g.cap(0) + 1, "An oversized reserve is never reduced")
	g = country_with(Ages.CONVOYS, 2)
	p = g.s.f[0]
	g.s.t = 30
	p.w = 1
	g.s.fleet = [{"f": 0, "trade": true, "pay": 3, "paid_on": 15}]
	Ages.advance(g, 0)
	check(p.w == 1, "A payment from the previous harvest does not repeat")
	g.s.fleet[0].paid_on = 29
	Ages.advance(g, 0)
	check(p.w == 5, "Two convoy charters on a profitable delivery")
	g = country_with(Ages.EXCHANGE)
	var before := Ages.rate(g, 0)
	check(g.set_teams(g.TWO_TEAMS, 2) and Ages.rate(g, 0) == before + 2,
		"Team research included in the forecast")
	g.s.who[g.capital(2)] = 1
	check(Ages.rate(g, 0) == before, "The last ally fell")
	g = country_with(Ages.SHIFTS)
	p = g.s.f[0]
	g.s.t = 15
	p.production[0].quantity = 1
	p.production[0].end = 18
	p.production[1].quantity = 2
	p.production[1].end = 29
	Ages.advance(g, 0)
	check(p.production[0].end == 15 and p.production[1].end == 24 and p.production[2].end == 0,
		"Advance active queues without backdating orders or charging again")
	g = country_with(Ages.SURVEY)
	p = g.s.f[0]
	g.s.t = 90
	Ages.advance(g, 0)
	check(p.move == 0, "One biome cannot earn a relocation")
	for i in g.s.who.size():
		if i != g.BEACON and g.s.who[i] < 0:
			g.s.who[i] = 0
	Ages.advance(g, 0)
	check(p.move == 1, "Connected towns in at least three biomes earn a relocation")
	g = country_with(Ages.APPRENTICES)
	p = g.s.f[0]
	p.skills = [2, 0, 0]
	p.gold = 5
	check(Ages.training(g, 0, 1).price == 5 and Ages.cost(p, 0) == 20,
		"Discount only the skills below the current maximum")
	check(g.act(0, Game.TRAIN, 1) and p.gold == 0, "Displayed discount matches the actual payment")
	g = country_with(Ages.RELIEF)
	p = g.s.f[0]
	p.g = 2
	p.w = 3
	Ages.advance(g, 0)
	check(p.g == 4 and p.w == 5, "Relief while only the capital has supply")
	g.s.who[1] = 0
	Ages.advance(g, 0)
	check(p.g == 4 and p.w == 5, "Reconnecting a second town ends emergency relief")


func output(g, id: int) -> int:
	match id:
		0, 10: return g.income(0)[0]
		1: return g.income(0)[1]
		2, 8: return g.defence(g.capital(0))
		3: return g.cap(0)
		4: return g.perk(0, "trade")
		5: return g.perk(0, "navy")
		6: return Ages.rate(g, 0)
		_: return g.gold_income(0)


func take_frame(tag: String):
	await frame()
	controls_fit(tag)
	await capture_frame(tag)


func exercise(lang: String, zoom: int):
	var tag := "%s_%d_" % [lang, zoom]
	app.options.ui = zoom
	app.options.text = 115 if zoom == 110 else 90
	app.options.language = lang
	app.apply_options()
	var g = app.game
	var p: Dictionary = g.s.f[app.me]
	p.gold = 8
	p.u = 3
	p.g = 9
	p.era = 0
	p.tech = 8
	p.charters = PackedByteArray()
	p.skills = [0, 0, 0]
	app.popup = ""
	g.s.works.clear()
	p.production = M.create()
	await frame()
	await button("progress")
	await take_frame(tag + "growth")
	await button("dev_more")
	await take_frame(tag + "preview")
	check(not visible_button("train_3"), "Future choices only preview")
	await button("dev_back")
	await button("train_0")
	check(p.skills[0] == 1 and p.gold == 2, "Paid skill independent of charter")
	p.era = 2
	p.tech = 12
	await take_frame(tag + "earned")
	await button("dev_more")
	await take_frame(tag + "guilds")
	check(app.net._valid_command(Game.TRAIN, 3) and app.net._valid_command(Game.TRAIN, 5)
		and not app.net._valid_command(Game.TRAIN, 6), "Network gate only allows the next three options")
	await button("train_3")
	check(p.charters == PackedByteArray([0]) and not app.net._valid_command(Game.TRAIN, 3),
		"Selected watermill through ordinary input")
	await take_frame(tag + "taken")
	await button("dev_next")
	await button("train_7")
	check(p.charters == PackedByteArray([0, 3]) and p.gold == 2, "Second era independently chosen")
	p.era = 3
	await button("dev_next")
	await button("train_11")
	check(p.charters == PackedByteArray([0, 3, Ages.CONVOYS]) and p.gold == 2,
		"The new third option uses the same public command")
	await take_frame(tag + "convoys")
	for i in 5:
		await button("dev_next")
		controls_fit("Reachable cycle " + str(i))
	await take_frame(tag + "late")
	await button("dev_back")
	await button("stock")
	await take_frame(tag + "stock")
	await key(KEY_ESCAPE)
	p.gold = 35
	p.g = 12
	p.u = 3
	var home: int = g.capital(app.me)
	g.s.works.append({"kind": W.BARRACKS, "home": home, "f": app.me, "end": 0,
		"start": 0, "pos": g.positions[home], "launch": g.positions[home]})
	await button("army")
	await button("army_produce")
	await button("muster_line_0")
	p.u = g.cap(app.me)
	await take_frame(tag + "full")
	check(visible_button("progress") and not visible_button("muster_add_0"), "Full reserve has a direct remedy")
	await button("progress")
	await button("train_0")
	check(g.cap(app.me) == p.u + 2, "Open supply and raise the actual cap")
	await key(KEY_ESCAPE)
	await button("army")
	await button("army_produce")
	await button("muster_add_0")
	await button("muster_add_0")
	await take_frame(tag + "booked")
	check(not visible_button("muster_add_0"), "Paid orders reserve both slots")
	p.u -= 3
	await frame()
	await button("muster_add_0")
	await take_frame(tag + "queue")
	check(p.production[0].quantity == 3 and not visible_button("muster_add_0"), "Queue full below capacity")
	await button("close")


func visible_button(id: String) -> bool:
	return app.buttons.any(func(entry): return entry[1] == id and app.hit(entry[0].get_center()) == id)


func held_training():
	var p: Dictionary = app.game.s.f[app.me]
	p.gold = 40
	await button("progress")
	for other in [1, 0]:
		# A previous order arrives between mouse-down and release. Another
		# branch can also change the price without changing this skill.
		p.skills = [0, 0, 0] if other == 1 else [1, 0, 1]
		await frame()
		var target := Vector2.INF
		for entry in app.buttons:
			if entry[1] == "train_1":
				target = entry[0].get_center()
				break
		if not check(target.is_finite(), "Training available before a delayed update"):
			return
		app.start_input(target)
		check(app._pressed_training == PackedInt64Array([0, 6]), "Hold the displayed level and price")
		check(app.game.act(app.me, Game.TRAIN, other), "Previous order completes while held")
		var gold: int = p.gold
		await frame()
		app.end_input(target)
		check(p.gold == gold and p.skills[1] == int(other == 1), "A stale press cannot buy the next price")
	await button("train_1")
	check(p.skills[1] == 1 and p.gold == 15, "Accept the new seven-gold price with a fresh click")
	await key(KEY_ESCAPE)


func run():
	if not "--silent" in OS.get_cmdline_user_args() or not isolate_profile():
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080) if "--large" in OS.get_cmdline_user_args() else Vector2i(960, 540)
	await frame()
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.reset()
	app.running = true
	app.close_menu()
	app.paused = true
	app.options.notices = false
	await frame()
	choices()
	rules()
	await held_training()
	for lang in ["ru", "en"]:
		for zoom in [65, 110]:
			await exercise(lang, zoom)
	finish()
