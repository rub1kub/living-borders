extends "defence_input.gd"
## Reproduce a finished defence while the next wave is still marching.
## --silent --shots [--small] [--english] saves no data in the player profile.

func route_preview():
	var g = app.game
	var me: int = app.me
	var rival: int = app.army._rival(g, me)
	if not check(rival >= 0 and g.route(me, rival) < 0, "A distant country needs an approach"):
		return
	var funds := [g.s.f[me].g, g.s.f[me].w]
	await button("army")
	await button("alert" + str(rival))
	await capture_frame("distant")
	if not check(app.selected == rival and not visible_button("bridgehead") and not visible_button("confirm"),
			"No automatic founding or attack on a distant town"):
		return
	await key(KEY_Z)
	check(app.selected == rival and not app.builder.active, "No hidden search shortcut")
	await button("construct")
	check(app.builder.active and app.builder.kind == 0 and not app.builder.point.is_finite()
		and not visible_button("plan_ok") and not visible_button("plan_locate"),
		"The ordinary town tool waits for a manual selection")
	check(not g.s.jobs and funds == [g.s.f[me].g, g.s.f[me].w], "No orders or spending")
	await key(KEY_ESCAPE)
	check(not app.builder.active and not app.popup and app.selected < 0, "Cancel manual placement")


func before_war():
	var g = app.game
	await advance(g, 51)
	var capital: int = g.capital(1)
	await button("normal")
	await click(app.sea.screen(g.positions[capital]))
	var far: Dictionary = app.combat._war_preview(app, capital)
	check(far.offer.a < 0 and not far.has("state") and far.detail == app.L.t("combat.route_hint")
			and visible_button("declare_1") and not visible_button("confirm") and app.combat.shown.is_empty(),
		"A distant capital explains the missing route before the player declares war")
	await capture_frame("war_distant")
	await button("close")
	g = await fixture(false)
	await button("normal")
	var player = g.s.f[0]
	var before := funds(player)
	await click(app.sea.screen(g.positions[2]))
	await click(app.sea.screen(g.positions[3]))
	var preview: Dictionary = app.combat._war_preview(app, 3)
	var r: Dictionary = preview.offer
	if not check(app.selected == 3 and r.a == 2 and not r.err and preview.has("state")
			and preview.state == g.forecast(3, r.power, g.s.t + r.time)
			and app.combat.shown.is_empty() and not visible_button("confirm"),
			"Pre-war cost and outcome use the chosen origin, without authorising an attack"):
		return
	await capture_frame("war_preview")
	player.u = 4
	app.look_at_site(3, 2)
	var risky: Dictionary = app.combat._war_preview(app, 3)
	check(risky.state.militia and risky.detail == app.L.t("campaign.militia_target") % 5,
		"Possible militia is visible before declaring war")
	await capture_frame("war_risk")
	var rival = g.s.f[1]
	var old_reserve: int = rival.u
	var old_guard: bool = rival.guard
	rival.u = 0
	rival.guard = not old_guard
	check(app.combat._war_preview(app, 3) == risky, "Enemy reserve and guard orders remain private")
	rival.u = old_reserve
	rival.guard = old_guard
	player.u = before.z
	app.look_at_site(3, 2)
	player.g = 0
	var blocked: Dictionary = app.combat._war_preview(app, 3)
	check(blocked.offer.err and blocked.detail == blocked.offer.err, "Missing food replaces the benefit, before war")
	player.g = before.x
	await button("declare_1")
	check(not g.at_war(0, 1) and visible_button("war_back") and app.combat.shown.is_empty(),
		"The first click still asks for confirmation")
	await capture_frame("war_confirm")
	await button("declare_1")
	check(g.at_war(0, 1) and not g.s.jobs and funds(player) == before
			and visible_button("confirm") and app.combat.shown == g.march_terms(3, r),
		"Declaring does not spend a squad and preserves the advertised expedition")
	await button("close")


func run():
	var clean := OS.get_environment("TIDE_QA_USER").replace("\\","/")
	if clean == "" or not ProjectSettings.globalize_path("user://").replace("\\","/").begins_with(clean + "/"):
		if not isolate_profile():
			quit(1)
			return
	var args := OS.get_cmdline_user_args()
	root.mode = Window.MODE_WINDOWED
	var target := Vector2i(960,540) if "--small" in args else Vector2i(1440,840)
	root.size = target
	await frame()
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	if not await start_classic():
		return finish()
	if "--english" in args:
		app.set_option("language","en")
	if "--small" in args:
		app.set_option("ui",65)
	app.set_option("text",115)
	await frame()
	if not app.paused:
		await button("pause")
	check(app.paused, "Controlled clock for production and combat")
	await route_preview()
	await before_war()
	var g = await fixture()
	var p = g.s.f[0]
	app.sea.focus = g.positions[1].lerp(g.positions[2],.5)
	app.sea.zoom = 1.25
	app.sea.change()
	app.notice = ""
	g.s.next = 240
	check(g.act(3, Game.ATTACK, 1), "First approach")
	await frame()
	await capture_frame("incoming")
	await button("army")
	await capture_frame("mobilize")
	await button("close")
	await button("rally1")
	var march: Dictionary = g.job_at(1)
	await advance(g, march.clash)
	check(g.act(1, Game.ATTACK, 2), "Another city under attack")
	await capture_frame("clash")
	await advance(g, march.end)
	check(g.s.who[1] == 0 and visible_button("alert2"),"Other town has priority over a result")
	check(not visible_button("battle_report"), "Incoming orders suppress old reports")
	await capture_frame("overlap")
	await button("rally2")
	await advance(g, g.job_at(2).end)
	await capture_frame("outcome")
	check(visible_button("battle_report") and not "·" in app.notice and not str(p.reports[0].defence) in app.notice,
			"Only the battle result on the map")
	await button("battle_report")
	check(app.popup == "army","Result opens the list of past battles")
	check(p.reports[0].initial_defence + 2 == p.reports[0].defence, "The report explains the change after mobilisation")
	await capture_frame("past")
	await button("record_0")
	await capture_frame("archive")
	await button("army_fronts")
	await capture_frame("overview")
	await button("army_details")
	await capture_frame("detail")
	await button("army_produce")
	await capture_frame("facilities")
	check(visible_button("muster_build_0"), "Barracks offered on an empty production line")
	var barracks := {"kind":Game.Works.BARRACKS,"pos":g.positions[0]+Vector2(4,0),"home":0,"f":0,"start":0,"end":1,"launch":g.positions[0]}
	var wallet := [p.gold, p.w, p.g]
	await key(KEY_B)
	check(app.builder.active and app.builder.kind == Game.Works.BARRACKS and [p.gold, p.w, p.g] == wallet, "Opening the plan does not buy a barracks")
	await key(KEY_ESCAPE)
	await key(KEY_A)
	await key(KEY_W)
	var old_focus: Vector2 = app.sea.focus
	var old_zoom: float = app.sea.zoom
	var offline := barracks.duplicate()
	offline.home = -1
	offline.pos += Vector2(29, 9)
	g.s.works.append(offline)
	await frame()
	await capture_frame("isolated")
	barracks.end = g.s.t + 7
	g.s.works.append(barracks)
	await frame()
	await capture_frame("underway")
	await key(KEY_B)
	check(app.popup == "" and app.builder.picked == g.s.works.size() - 1 and not app.builder.active,
			"Focus the supplied construction site before the disconnected one")
	check([p.gold, p.w, p.g] == wallet, "Locating production never charges for a duplicate")
	await key(KEY_ESCAPE)
	g.s.works.pop_back()
	await button("army")
	await button("army_produce")
	await button("muster_build_0")
	check(app.builder.picked == g.s.works.size() - 1 and not app.builder.active, "Show the isolated site")
	await key(KEY_ESCAPE)
	g.s.works.pop_back()
	app.sea.focus = old_focus
	app.sea.zoom = old_zoom
	app.sea.change()
	barracks.end = 1
	g.s.works.append(barracks)
	await frame()
	await key(KEY_A)
	await key(KEY_W)
	var gold: int = p.gold
	await button("muster_add_0")
	check(p.production[0].quantity == 1 and p.gold == gold - 1, "Manual order charged once")
	await button("muster_auto_0")
	check(p.production[0].repeat, "Automatic orders explicitly enabled")
	await capture_frame("training")
	await button("muster_cancel_0")
	check(not p.production[0].repeat and p.gold == gold, "Cancel stops repeat and refunds the order")
	g.s.works.pop_back()
	# Simulate clicking the previous frame's line as a supplied building is lost.
	await button("muster_line_1")
	check(app.army.line == 1 and visible_button("muster_build_1"), "The clicked artillery row stays put when a building disappears")
	await capture_frame("artillery")
	await button("muster_line_2")
	check(app.army.line == 2 and visible_button("muster_build_2"), "Shipyard placement follows the selected line")
	await capture_frame("ship")
	await button("close")
	app.look_at_site(3)
	await frame()
	await capture_frame("offence")
	await key(KEY_ESCAPE)
	await button("stock")
	await capture_frame("wallet")
	await button("close")
	for i in 112:
		g.tick([])
		app.recap.update(g, 0)
	g.s.f[0].guard = false
	g.start_job(1, g.ATTACK, g.capital(0), 0, {"a": g.capital(1), "time":14, "u":4, "power":100}, true)
	await advance(g,g.s.t + 14)
	await capture_frame("defeat")
	if check(app.page == "result" and visible_button("recap"),"History from the result"):
		await button("recap")
		check(app.menu.history.open and not app.recap.saved and app.recap.ended,"History opens without saving")
		await capture_frame("history")
		await button("metric_1")
		await click(app.menu.history.chart.get_center())
		check(app.menu.history.metric == 1 and app.menu.history.sample < app.recap.samples.size()-1,"Historic gold amount on chart")
		await capture_frame("gold")
		if app.recap.events.size() > 4:
			await button("recap_next")
			check(app.menu.history.page == 1, "Older events available")
		await button("recap_save")
		check(app.recap.saved, "Explicit local save")
		await key(KEY_ESCAPE)
		check(app.page == "result" and not app.menu.history.open, "Escape returns to results")
		await button("home")
		await button("profile")
		await button("recap_last")
		check(app.menu.history.open and app.menu.history.data.samples == app.recap.samples and app.menu.history.data.events == app.recap.events,
				"Load saved match without changing the demo or country")
		await key(KEY_ESCAPE)
		check(app.page == "profile" and app.profile.field.visible,"Back to name and flag")
		if profile != "":
			DirAccess.remove_absolute(ProjectSettings.globalize_path(app.recap.PATH))
	finish()
