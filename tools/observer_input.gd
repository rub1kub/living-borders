extends "first_input.gd"
## godot --headless --fixed-fps 30 --path prototype --script ../tools/observer_input.gd -- --silent
## Simulated host, no ENet peer. Append --large for a second run at 2560×1440.
const Game = preload("res://game.gd")


class NoCapture:
	extends "res://ui/voice_panel.gd"
	var attempts := 0

	func _open_device() -> int:
		attempts += 1
		return 0


class TrackedGame:
	extends Game
	var orders := 0

	func act(f, kind, i, opt = 0, terms := PackedInt64Array()):
		if f == 0:
			orders += 1
		return super.act(f, kind, i, opt, terms)


class Reader:
	extends "res://main.gd"
	var lines := PackedStringArray()

	func _draw():
		lines.clear()
		super._draw()

	func text_at(x, y, s, sz = 20, c = BONE, f = null, align = 0, ww = -1, outline = 0):
		lines.append(str(s))
		super.text_at(x, y, s, sz, c, f, align, ww, outline)


func visible_button(id: String) -> bool:
	for b in app.buttons:
		if b[1] == id and app.hit(b[0].get_center()) == id:
			return true
	return false


func fixture() -> bool:
	var g = TrackedGame.new(143, app.chosen_world)
	if not check(g.set_teams(1, 2), "Team game configured before the first tick"):
		return false
	g.s.beacon = false
	g.s.t = 60
	g.s.next = 140
	for seat in 4:
		# Scripted elimination requires a deliberately unguarded capital.
		g.s.f[seat].guard = false
		g.set_nick(seat, ["Север", "East", "Союзник", "West"][seat])
	# Northern landing threatens us. Our ally holds routes to both enemy capitals.
	for i in [8, 3]:
		g.s.who[i] = 1
	for i in [14, 9, 12, 17, 18]:
		g.s.who[i] = 2
	for f in g.seats:
		g.s.f[f].u = g.cap(f)
	if not check(g.act(1, Game.TREATY, 0, g.treaties.WAR), "Enemy declares war"):
		return false
	if not check(g.act(1, Game.ATTACK, 0), "Incoming siege"):
		return false
	var end: int = g.job_at(0).end
	for _tick in range(g.s.t, end - 1):
		g.tick([])
	# Occupy the seats to prevent AI takeover, leave humans=1 so no snapshot
	# is sent. Never call host(), join() or create an ENet transport.
	app.net.mode = app.net.HOST
	app.net._active = true
	app.net._seats = {1: 0, 2: 1, 3: 2, 4: 3}
	app.net.player_limit = g.seats
	app.game = g
	app.frac = 0.
	await frame()
	check(g.alive(0) and app.page == "" and not app.paused, "Capital still standing")
	if not await wait_until(end):
		return false
	await frame()
	return check(
		(
			app.page == "result"
			and not g.alive(0)
			and g.alive(2)
			and g.s.winner == -1
			and app.L.t("menu.capital_lost") in app.lines
			and app.L.t("teams.other_alive") in app.lines
			and app.L.t("menu.defeat") not in app.lines
			and "К карте" in app.lines
			and visible_button("observe_match")
			and visible_button("leave")
		),
		"Lost the capital but not the match. The host can watch or leave"
	)


func enter_map() -> bool:
	await button("observe_match")
	return check(
		(
			app.spectating
			and app.page == ""
			and not app.paused
			and app.followed == 2
			and app.selected == -1
			and visible_button("follow")
			and visible_button("report")
			and app.sea.visible_world.has_point(app.game.positions[app.game.capital(2)])
		),
		"Observer opens on the surviving teammate with live controls"
	)


func inspect_city(seat: int):
	var g = app.game
	var site: int = g.capital(seat)
	await click(app.sea.screen(g.positions[site]))
	check(
		(
			app.selected == site
			and g.title(site) in app.lines
			and visible_button("close")
			and not visible_button("confirm")
			and not visible_button("construct")
			and not visible_button("guard")
			and not visible_button("march_more")
		),
		"Read-only inspector for " + g.country(seat)
	)


func observe():
	var g = app.game
	controls_fit("Host result")
	if not await enter_map():
		return
	controls_fit("Observer")
	await inspect_city(2)
	controls_fit("Observer with selected city")
	await button("report")
	if not check(
		app.page == "result" and app.selected == -1 and visible_button("observe_match"),
		"Report opens directly from the selected city"
	):
		return
	if not await wait_until(g.s.t + 1) or not await enter_map():
		return
	for seat in [3, 1]:
		var previous = app.sea.focus
		await button("follow")
		check(
			(
				app.followed == seat
				and app.selected == -1
				and app.sea.focus != previous
				and app.sea.visible_world.has_point(g.positions[g.capital(seat)])
			),
			"Next country skips eliminated seats and moves the camera to " + g.country(seat)
		)
		await inspect_city(seat)
	var before: Dictionary = g.s.f[0].duplicate(true)
	var start: int = g.s.t
	for code in [KEY_B, KEY_A, KEY_C, KEY_1, KEY_SPACE, KEY_ENTER]:
		await key(code)
		check(
			(
				not app.builder.active
				and app.popup == ""
				and not app.paused
				and g.orders == 0
				and not g.s.jobs
				and not g.s.works
				and not g.s.claims
			),
			"No spectator orders from " + OS.get_keycode_string(code)
		)
	if app.net.comms.opened:
		await key(KEY_ESCAPE)
	await button("close")
	var center: Vector2 = app.size * .5
	var prior = app.sea.focus
	await drag_path(PackedVector2Array([center, center + Vector2(80, -40)]))
	check(
		(
			app.sea.focus != prior
			and not app.sketching
			and not app.quote
			and not g.s.claims
			and g.s.f[0] == before
		),
		"Dragging pans without claiming or spending"
	)
	if not await wait_until(start + 1):
		return
	await button("report")
	check(
		app.page == "result" and not app.paused and visible_button("observe_match"),
		"Report remains available while the clock runs"
	)
	if await enter_map():
		await finish_match()


func finish_match():
	var g = app.game
	for enemy in [1, 3]:
		var target: int = g.capital(enemy)
		if not check(g.act(2, Game.TREATY, enemy, g.treaties.WAR), "Teammate declares war"):
			return
		if not check(g.act(2, Game.ATTACK, target), "Teammate attacks " + g.country(enemy)):
			return
		var end: int = g.job_at(target).end
		for _tick in range(g.s.t, end - 1):
			g.tick([])
		if not await wait_until(end):
			return
		await frame()
		if enemy == 1:
			check(app.page == "" and app.spectating and g.s.winner == -1, "One rival still lives")
	check(
		(
			g.s.winner == 2
			and g.won(0)
			and not g.alive(0)
			and app.page == "result"
			and not app.spectating
			and visible_button("home")
			and not visible_button("observe_match")
			and app.L.t("menu.victory") in app.lines
			and app.L.t("teams.win") in app.lines
			and app.L.t("menu.defeat") not in app.lines
		),
		"Final report replaces observation with team victory for the eliminated host"
	)
	await button("home")
	check(app.page == "title" and not app.running, "Return to title from team victory")


func run():
	if "--silent" not in OS.get_cmdline_user_args() or not isolate_profile():
		printerr("Observer input requires -- --silent and an isolated profile")
		quit(1)
		return
	var large := "--large" in OS.get_cmdline_user_args()
	var resolution := Vector2i(2560, 1440) if large else Vector2i(960, 540)
	root.size = resolution
	app = Reader.new()
	app.mic = NoCapture.new()
	app.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(app)
	app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await frame()
	if not check(
		(
			root.size == resolution
			and app.muted
			and app.net._peer == null
			and ProjectSettings.globalize_path(app.PREFS) == profile.path_join("interface.cfg")
		),
		"Isolated silent profile without a peer, viewport %s" % root.size
	):
		return finish()
	if await start_classic() and await fixture():
		await observe()
	check(
		app.net._peer == null and app.muted and app.mic.attempts == 0,
		"No network peer or microphone access attempted"
	)
	finish()
