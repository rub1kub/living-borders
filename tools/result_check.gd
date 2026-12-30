extends SceneTree
## godot --headless --path prototype --script ../tools/result_check.gd -- --silent
const L = preload("res://i18n/catalog.gd")
var app
var checks := 0
var failed := 0


class Reader:
	extends "res://main.gd"
	var lines := PackedStringArray()

	func center(x, y, s, sz = 20, c = BONE, f = null, ww = -1, outline = 0):
		lines.append(str(s))
		super.center(x, y, s, sz, c, f, ww, outline)


func _initialize():
	run.call_deferred()


func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", L.current, " ", label, " ", app.lines)


func report(mode: int, actions: Array) -> String:
	app.net.mode = mode
	app.lines.clear()
	app.queue_redraw()
	await process_frame
	await process_frame
	var buttons: Array = app.buttons.map(func(b): return b[1])
	check(
		buttons.size() == actions.size() and buttons.all(func(key): return key in actions),
		"Actions"
	)
	return "\n".join(app.lines)


func capture(winner: int, loser: int, power: int):
	var g = app.game
	# Use an explicitly unguarded capital to exercise both result panels.
	check(g.act(winner, g.TREATY, loser, g.treaties.WAR), "Declare war before the march")
	g.s.f[loser].guard = false
	var attack := {"a": g.capital(winner), "time": 14, "u": 3, "power": power}
	g.start_job(winner, g.ATTACK, g.capital(loser), 0, attack, true)
	g.s.t += attack.time - 1
	g.tick([])
	check(g.s.defeats.has(loser) and g.s.defeats[loser].f == winner, "Record the fall before drawing")


func inspect(lang: String):
	L.select(lang)
	app.reset()
	app.running = true
	app.page = "result"
	var g = app.game
	var s = g.s
	g.set_nick(1, "Wild Birch")
	g.set_nick(2, "Long Winter")
	s.t = 110
	capture(1, 0, 6)
	var lost_at: String = app.fmt(s.t)
	var rows := await report(app.net.HOST, ["leave", "observe_match"])
	check(L.t("result.capital_taken") % g.country(1) in rows, "Captor")
	check(lost_at in rows and g.title(g.capital(1)) in rows, "Time and origin")
	check(L.t("result.attack") % 6 in rows and L.t("result.defence") % 5 in rows, "Strength")
	check(L.t("result.militia") in rows and L.t("result.eliminated") in rows, "Defence advice")
	capture(2, 1, 11)
	s.winner = 2
	s.reason = "event.beacon_held"
	s.held = g.HOLD
	s.t = g.cumulative_at + 45
	rows = await report(app.net.CLIENT, ["home"])
	check(
		lost_at in rows and g.country(1) in rows and g.country(2) in rows,
		"Original loss and later winner"
	)
	app.me = 1
	rows = await report(app.net.HOST, ["home"])
	check(L.t("result.interrupt") in rows, "Overwhelming attack advice")
	app.me = 3
	s.t = g.open_at + g.HOLD
	rows = await report(app.net.SOLO, ["home", "solo"])
	check(
		L.t("result.streak") % g.HOLD in rows and L.t("result.beacon_tip") in rows, "Beacon streak"
	)
	check(L.t("menu.capital_lost") not in rows, "No invented capture")
	s.t = g.cumulative_at + 45
	app.me = 2
	rows = await report(app.net.CLIENT, ["home"])
	check(
		L.t("result.total") % g.HOLD in rows and L.t("menu.victory") in rows, "Cumulative victory"
	)
	s.winner = -1
	capture(2, 3, 8)
	rows = await report(app.net.SOLO, ["home", "solo"])
	check(
		L.t("result.last_taken") in rows and L.t("result.standing") % g.country(2) in rows,
		"Last capital"
	)
	app.me = 3
	rows = await report(app.net.SOLO, ["home", "solo"])
	check(L.t("result.fortify") in rows and L.t("menu.defeat") in rows, "Defence gap")


func run():
	app = Reader.new()
	root.add_child(app)
	app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	app.set_process(false)
	app.net.set_process(false)
	for lang in ["ru", "en"]:
		await inspect(lang)
	print("Result QA: %d checks, %d failures" % [checks, failed])
	quit(int(failed > 0))
