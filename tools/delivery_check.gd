extends SceneTree
## godot --headless --path prototype --script ../tools/delivery_check.gd -- --silent
var failed := 0
var checked := 0


func check(ok: bool, description: String):
	checked += 1
	if not ok:
		failed += 1
		printerr("FAIL ", description)


func _initialize():
	run.call_deferred()


func run():
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.options = app.DEFAULTS.duplicate()
	app.reset()
	app.running = true
	app.close_menu()
	var ui = preload("res://ui/deliveries.gd").new()
	var g = app.game
	var town = g.s.villages[g.capital(0)]
	ui.update(app, 0.)
	check(ui._active.is_empty(), "Initial stock is not a delivery")
	g.s.f[0].g += 200
	g.tick([])
	ui.update(app, .1)
	check(ui._active.is_empty(), "Treasury changes do not trigger popups")
	# Guarantee a combined delivery, using the actual household tick.
	town.gifts = [3, 3]
	for i in 14:
		g.tick([])
	ui.update(app, .1)
	check(town.received == [2, 2] and town.saved == 4, "Confirmed deposit totals")
	check(ui._active.size() == 1, "One popup, own deliveries only")
	if not ui._active.is_empty():
		var mark = ui._active.values()[0]
		check(mark.gain == Vector3i(2, 2, 0), "Food and timber are grouped")
		app.paused = true
		ui.update(app, 4.)
		check(is_zero_approx(mark.age), "Pause freezes the animation")
		app.paused = false
		ui.update(app, .4)
		check(mark.gain == Vector3i(2, 2, 0), "Redrawing cannot double a delivery")
	ui.update(app, 2.)
	check(ui._active.is_empty(), "Labels expire")
	var count: int = town.n
	town.gifts = [3, 3]
	for i in 15:
		g.tick([])
	ui.update(app, .1)
	check(
		(
			town.n > count
			and ui._active.size() == 1
			and ui._active.values()[0].gain == Vector3i(2, 2, town.n - count)
		),
		"New residents and city receipts are counted before local spending"
	)
	for option in ["hidden_hud", "overview", "floaters", "popup"]:
		var target = (
			app.sea if option == "overview" else app.options if option == "floaters" else app
		)
		var previous = target[option]
		target[option] = "draft" if option == "popup" else not previous
		town.gifts = [3, 3]
		for i in 15:
			g.tick([])
		ui.update(app, .1)
		target[option] = previous
		ui.update(app, .1)
		check(ui._active.is_empty(), "No backlog after " + option)
	app.page = "watch"
	app.demo.paused = false
	ui.clear()
	ui.update(app, .1)
	for i in g.map_data.capitals:
		g.s.villages[i].gifts = [3, 3]
	for i in 15:
		g.tick([])
	ui.update(app, .1)
	check(ui._active.size() == g.seats, "Spectators see all countries")
	app.demo.paused = true
	ui.update(app, 3.)
	check(ui._active.size() == g.seats, "Watch pause freezes the labels")
	app.demo.paused = false
	g.s.who[g.capital(1)] = 0
	g.s.t += 1
	ui.update(app, .1)
	check(ui._active.size() == g.seats - 1, "Capture cannot inherit a former owner's delivery")
	g.s.t += 1
	town.born += 1
	town.received[0] += 20
	ui.update(app, .1)
	check(ui._active.size() == g.seats - 2, "A refounded town starts with a fresh baseline")
	g.s.t += 1
	town.received[0] += 2
	ui.update(app, .1)
	check(ui._active.size() == g.seats - 1, "Only new receipts reappear")
	app.reset()
	ui.update(app, .1)
	check(ui._active.is_empty(), "New games cannot inherit popups")
	print("Delivery QA: %d checks, %d failures" % [checked, failed])
	quit(int(failed > 0))
