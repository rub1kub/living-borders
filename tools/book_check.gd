extends "first_input.gd"
## godot --headless --path prototype --script ../tools/book_check.gd -- --silent
## Omit --headless for the visual matrix. No multiplayer sessions.
## Add --browse to walk the entire deck and actually choose each card in both languages.
const OFFSCREEN := Vector2i(-24000, -24000)
const Deck = preload("res://deck.gd")
const Cards = preload("res://ui/cards.gd")
var player: Dictionary
var target_size := Vector2i(960, 540)
var prefix := ""
var panel := Rect2()


func run():
	var clean := OS.get_environment("TIDE_QA_USER").replace("\\", "/")
	var path := ProjectSettings.globalize_path("user://").replace("\\", "/")
	var private_profile := clean != "" and path.begins_with(clean + "/")
	if "--silent" not in OS.get_cmdline_user_args() or not (private_profile or isolate_profile()):
		printerr("Card collection checks require --silent and an isolated test profile")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.position = OFFSCREEN
	root.size = target_size
	await frame()
	app = load("res://main.tscn").instantiate()
	if not app.get_script() or not app.get_script().can_instantiate():
		printerr("Card checks could not load main.gd")
		app.free()
		quit(1)
		return
	root.add_child(app)
	app.reset()
	app.running = true
	app.close_menu()
	app.paused = true
	app.options.notices = false
	player = app.game.s.f[app.me]
	while app.game.s.t < app.game.FIRST:
		app.game.tick([])
	await frame()
	check(app.popup == "" and player.hand.size() == 3, "Deal leaves the map open")
	await exercise_input()
	await hand_turnover()
	await compare_offers()
	await compare_repeat()
	if "--browse" in OS.get_cmdline_user_args():
		for lang in ["ru", "en"]:
			await browse(lang)
	var screens := [Vector2i(960, 540)]
	if DisplayServer.get_name() != "headless":
		screens.append_array([Vector2i(1440, 840), Vector2i(1920, 1080)])
	for resolution in screens:
		target_size = resolution
		root.size = target_size
		root.position = OFFSCREEN
		for lang in ["ru", "en"]:
			for zoom in [65, 110]:
				for font in [90, 115]:
					app.options.ui = zoom
					app.options.text = font
					app.options.language = lang
					app.apply_options()
					prefix = "%s_%d_%d_%d_" % [lang, target_size.x, zoom, font]
					await samples()
	finish()


func browse(lang: String):
	app.options.ui = 110
	app.options.text = 115
	app.options.language = lang
	app.apply_options()
	app.popup = ""
	player.cards.fill(1)
	player.choices = player.cards.size()
	player.hand = []
	player.pin = -1
	player.last = -1
	await frame()
	await button("cards")
	await button("book_all")
	panel = Rect2()
	prefix = lang + "_idle_"
	await capture("first")
	for k in Deck.FAMILIES.size():
		var ok: bool = app.popup == "book" and app.almanac.page == k
		for j in 3:
			var key := "pin" + str(3 * k + j)
			var rect := rect_for(key)
			ok = ok and rect.has_area() and app.hit(rect.get_center()) == key
		if not check(ok, "%s reached all three cards on page %d" % [lang, k + 1]):
			return
		if k + 1 < Deck.FAMILIES.size():
			await button("book_next")
	check(not rect_for("book_next").has_area(), "Last page has no next action")
	await capture("last")
	await button("close")
	# All but one card are owned. A regular draw must still offer the missing
	# one, no matter which other two the host picks or how it shuffles them.
	for id in Deck.CARDS.size():
		player.cards[id] = 0
		player.choices -= 1
		app.game.draw(app.me)
		await frame()
		await button("cards")
		var key := "take" + str(id)
		if not check(rect_for(key).has_area(), "%s offered %d" % [lang, id]):
			return
		await button(key)
		if not check(player.cards[id] == 1 and player.hand.is_empty() and not app.popup,
				"%s picked %d" % [lang, id]):
			return


func rect_for(action: String) -> Rect2:
	for i in range(app.buttons.size() - 1, -1, -1):
		if app.buttons[i][1] == action:
			return app.buttons[i][0]
	return Rect2()


func exercise_input():
	var cue := rect_for("cards")
	var hand: Array = player.hand.duplicate()
	await button("cards")
	check(app.popup == "draft" and cue.is_equal_approx(rect_for("cards")), "Open without moving the hand button")
	await click(cue.get_center())
	check(not app.popup and player.hand == hand and not player.choices, "Same button closes without picking")
	await button("cards")
	await key(KEY_ESCAPE)
	check(not app.popup and player.hand == hand and app.page == "", "Escape leaves the hand available")
	await button("cards")
	var expanded := rect_for("plan_page")
	await button("plan_page")
	check(app.popup == "plans" and expanded == rect_for("plan_page") and cue == rect_for("cards"),
		"Switch from hand to building list without moving either button")
	await button("cards")
	check(app.popup == "draft" and player.hand == hand and not player.choices and not app.builder.active,
		"Returning from construction neither spends resources nor picks a card")
	await key(KEY_N)
	check(app.popup == "plans", "N reaches the same shelf from a hand")
	await key(KEY_C)
	check(app.popup == "draft" and player.hand == hand, "C restores the same hand")
	var close := rect_for("close")
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_C
		event.physical_keycode = KEY_C
		event.shift_pressed = true
		event.pressed = down
		Input.parse_input_event(event)
		await frame()
	check(app.popup == "book", "Shift+C opens the collection from the hand")
	await click(cue.get_center())
	check(app.popup == "draft" and player.hand == hand, "The original button returns to all three choices")
	await button("book")
	check(app.popup == "book" and app.almanac.comparing, "Open just the dealt families")
	check(close.is_equal_approx(rect_for("close")), "Switch pages without moving the close button")
	await button("book_next")
	check(app.almanac.page == 1, "Next page")
	await button("book_prev")
	check(app.almanac.page == 0, "Previous page")
	for i in Deck.PATHS.size():
		await button("path_" + str(i))
		var groups: Array = app.almanac._sets(player)
		check(groups and groups.all(func(k): return Deck.path(k) == i), "Filter " + str(i))
	await button("path_7")
	check(app.almanac._sets(player).size() == Deck.FAMILIES.size(), "Second tap clears the filter")
	await button("cards")
	var id: int = player.hand[1]
	var art := rect_for("take" + str(id))
	await click(art.position + art.size * Vector2(.18, .43))
	check(player.cards[id] == 1 and player.choices == 1 and app.popup == "",
		"Pick once on the illustration")
	await button("cards")
	await button("pin" + str(id))
	check(player.pin == id and not rect_for("book_next").has_area(), "Pin the only owned card")
	await button("book_all")
	await button("book_next")
	await button("book_held")
	check(not app.almanac.all_sets and app.almanac.page == 0 and player.pin == id,
		"Back to the first owned set without losing the bookmark")
	await button("pin" + str(id))
	check(player.pin == -1, "Unpin")
	await key(KEY_ESCAPE)
	app.game.draw(app.me)
	await frame()
	await button("cards")
	await button("close")
	check(not app.popup and player.hand.size() == 3, "Closing the panel keeps the hand available")
	for corner in corners():
		await button("cards")
		check(app.popup == "draft" and not app.hit(corner), "Map corner has no modal target")
		await click(corner)
		check(not app.pressed and player.hand.size() == 3, "Click the map without picking")
		if app.popup:
			await key(KEY_ESCAPE)
	await button("cards")
	id = player.hand[0]
	var point := rect_for("take" + str(id)).end - Vector2(6, 6)
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = root.get_final_transform() * app.get_global_transform_with_canvas() * point
		event.pressed = down
		Input.parse_input_event(event)
		await frame()
		if down:
			check(app.pressed_id == "take" + str(id) and player.choices == 1,
				"Touch feedback before release")
	check(player.choices == 2 and player.hand.is_empty() and app.popup == "",
		"One tap at the bottom edge")
	for slot in 3:
		app.game.draw(app.me)
		id = player.hand[slot]
		var copies: int = player.cards[id]
		await frame()
		await key(KEY_C)
		await key(KEY_1 + slot)
		check(player.cards[id] == copies + 1 and not player.hand, "Pick by key " + str(slot + 1))
	app.game.draw(app.me)
	id = player.auto
	var picked: int = player.cards[id]
	var deadline: int = app.game.s.next
	while app.game.s.t < deadline:
		app.game.tick([])
	await frame()
	check(player.cards[id] == picked + 1 and player.hand.size() == 3 and app.popup == "",
		"Timeout takes exactly the marked card and leaves the new hand closed")


func press_card(point: Vector2, down: bool, touch: bool):
	var event = InputEventScreenTouch.new() if touch else InputEventMouseButton.new()
	event.position = app.get_global_transform_with_canvas() * point
	if not touch:
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event, true)


func hand_turnover():
	# Replay the owner's private snapshot between input and rendering. No peer
	# or socket needed. A real timeout offers a repeat in another slot.
	var original = app.game
	var host = app.Game.new(1, app.chosen_world)
	while not host.s.deal or host.s.t + 1 < host.s.next:
		host.tick([])
	var before: Dictionary = host.s.duplicate(true)
	var marked: int = before.f[app.me].auto
	host.tick([])
	var after: Dictionary = host.s.duplicate(true)
	var slot: int = after.f[app.me].hand.find(marked)
	if not check(slot >= 0 and before.f[app.me].hand[slot] != marked, "Timeout moves its repeat to a different slot"):
		return
	app.game = host
	host.s = before
	var private_row: Dictionary = after.f[app.me].duplicate(true)
	after.f = app.net._public_countries(after.f)
	check(app.net._restore_private(after, private_row), "Restore a new private hand without a network session")
	var fresh: Array = after.f[app.me].hand.duplicate()
	app.popup = "draft"
	app.last_touch = 0.
	await frame()
	var point := rect_for("take" + str(marked)).get_center()
	host.s = after
	for down in [true, false]:
		var key_event := InputEventKey.new()
		key_event.keycode = KEY_1 + slot
		key_event.physical_keycode = key_event.keycode
		key_event.pressed = down
		root.push_input(key_event, true)
	check(app.popup == "draft" and after.f[app.me].hand == fresh and after.f[app.me].choices == 1
		and app.notice == Deck.L.t("deal.changed"), "Number key never picks a repeat before the new hand is drawn")
	for touch in [false, true]:
		app.notice = ""
		press_card(point, true, touch)
		check(app.pressed_id == "take" + str(marked), "Input hits the previously displayed artwork")
		press_card(point, false, touch)
		check(app.notice == Deck.L.t("deal.changed") and after.f[app.me].hand == fresh,
			"Stale artwork cannot spend a fresh hand, touch=" + str(touch))
	# Even an identical hand has a new deadline. Keep the pointer down over
	# that same picture through a redraw and release after the update.
	app.last_touch = 0.
	host.s = before
	await frame()
	press_card(point, true, false)
	host.s = after.duplicate(true)
	host.s.f[app.me].hand = before.f[app.me].hand.duplicate()
	await frame()
	press_card(point, false, false)
	check(app.popup == "draft" and host.s.f[app.me].choices == 1 and not app.pressed,
		"Holding across a repeated deal still requires a fresh click")
	host.s = after
	await frame()
	await button("take" + str(marked))
	check(after.f[app.me].choices == 2 and after.f[app.me].cards[marked] == 2 and not app.popup,
		"A new click on the redrawn hand works exactly once")
	app.game = original
	await frame()


func compare_repeat():
	var book = app.almanac
	var p := player
	for lang in ["ru", "en"]:
		app.options.language = lang
		app.apply_options()
		p.cards.fill(0)
		p.cards[6] = 1
		p.cards[7] = 2
		p.cards[8] = 2
		p.choices = 5
		p.last = 8
		p.pin = 6
		p.draft += 1
		p.hand = [7, 317, 6]
		p.auto = 6
		p.u = 0
		await frame()
		await button("cards")
		var effect: String = book._effect(app, 6, 2)
		await button("book")
		check(book.comparing and book._progress(p, 2) == "2/3 → ×2" and book._finisher(app, p, 2) == 6,
			lang + " Only the bell completes Assembly a second time")
		check(book._copies(p, 6) == 2 and book._copies(p, 7) == 3 and book._copies(p, 8) == 2
			and book._effect(app, 6, book._copies(p, 6)) == effect, lang + " Hand shows both alternative forecasts")
		await button("book_held")
		check(book._copies(p, 6) == 1 and book._finisher(app, p, 2) < 0 and app.game.recruits(app.me) == 1,
			lang + " Mine keeps the actual rank and effect")
		await button("cards")
		await button("take6")
		check(app.game.family(app.me, 2) == 2 and app.game.recruits(app.me) == 2
			and p.u == app.game.cap(app.me) and app.game.desc(6, p.cards[6]) == effect,
			lang + " The chosen repeat delivers the second set, two recruits and a full reserve")


func compare_offers():
	# Start a separate mouse session after the synthetic touch above.
	# Its half-second guard intentionally discards duplicate mouse input.
	app.last_touch = 0.
	var book = app.almanac
	var p := player
	p.cards.fill(0)
	p.last = 24
	p.pin = -1
	p.choices = 1
	p.cards[24] = 1
	p.hand = [26, 24, 3]
	p.auto = 26
	await frame()
	await button("cards")
	var note: String = book._pairing(1)
	check("24%" in note and Deck.L.t(Deck.CARDS[24]) in note, "Offer names the existing card and unlocked growth")
	await button("book")
	check(book.comparing and book._sets(p) == [8, 1], "Two offers from the same set share one page")
	await button("book_next")
	check(book.page == 1 and not rect_for("book_next").has_area(), "Only the dealt sets")
	await button("path_7")
	await button("book_next")
	await button("cards")
	await button("book")
	check(book.path == 7 and book.page == 1, "Compare without losing the open page")
	await button("book_hand")
	check(book.comparing and book.page == 0 and book._sets(p) == [8, 1], "Restore current offers")
	await button("cards")
	await button("take3")
	check(app.game.perk(app.me, "growth") == 24 and not p.hand, "Mouse choice activates promised growth")
	p.hand = [5, 38, 24]
	p.auto = 38
	p.gold = 60
	p.carry[2] = 0
	p.civic = 0
	await frame()
	await button("cards")
	var effect: String = book._effect(app, 38, 1)
	check(Deck.L.t("deck.surplus") % 4 in effect and Deck.L.t("deck.gift.gold") % 0 in effect,
		"Full treasury shows diversion before the click")
	check(book._pairing(1).is_empty() and Deck.L.t(Deck.PATHS[1]) in book._effect(app, 24, 1),
		"Active path is named, never offered as a new combination twice")
	await button("take38")
	check(p.gold == 60 and p.civic == 4 and p.cards[38] == 1, "Actual overflow agrees with the offer")


func corners() -> Array:
	return [Vector2(3, 3), Vector2(app.size.x - 3, 3), Vector2(3, app.size.y - 3),
		app.size - Vector2(3, 3)]


func samples():
	app.notice = ""
	player.cards.fill(0)
	player.choices = 0
	player.last = -1
	player.pin = -1
	player.hand = [43, 132, 193]
	player.auto = 132
	app.pointer = Vector2.ZERO
	app.popup = "draft"
	panel = Rect2()
	await capture("first")
	player.cards[132] = 1
	player.last = 132
	player.choices = 1
	app.almanac.begin(player)
	app.popup = "book"
	await capture("one")
	if target_size.x == 960:
		var deadline: int = app.game.s.next
		app.game.s.next = app.game.s.t + 5
		player.cards[133] = 1
		player.choices = 2
		player.hand = [43, 134, 193]
		player.auto = 134
		app.popup = "draft"
		await capture("mixed")
		app.game.s.next = deadline
		app.popup = "book"
	player.hand = [193, 210, 100]
	player.auto = 210
	for id in player.hand:
		var level := 1 if id == 100 else 9999
		for j in 3:
			player.cards[int(id / 3) * 3 + j] = level
		player.cards[id] -= 1
	player.choices = Deck.total(player.cards)
	player.pin = 210
	player.last = 210
	await capture("pinned")
	app.almanac.handle("path_0")
	await capture("filter")
	app.popup = "draft"
	await capture("bonus")
	if target_size.x == 960:
		player.cards.fill(1)
		player.choices = player.cards.size()
		player.pin = -1
		player.last = -1
		# Keep the same open hand while comparing the two panels. Between
		# deals the compact HUD deliberately lowers its button (see browse).
		app.almanac.begin(player)
		app.almanac.handle("book_all")
		app.almanac.page = Deck.FAMILIES.size() - 1
		app.popup = "book"
		await capture("last")
		var id := Deck.CARDS.size() - 1
		player.cards[id] = 0
		player.choices -= 1
		app.game.draw(app.me)
		app.popup = "draft"
		await capture("final_pick")
	check_text()


func check_text():
	var smallest := 100
	for n in [1, 9999]:
		for id in Deck.CARDS.size():
			var s: String = app.game.desc(id, n)
			smallest = mini(smallest, measure(s, Cards.BOOK_TEXT, 19))
			smallest = mini(smallest, measure(s, Cards.OFFER_TEXT, 20))
			smallest = mini(smallest, measure(s, Cards.BASE_TEXT, 20))
			var context: String = app.almanac._effect(app, id, n)
			if s != context:
				smallest = mini(smallest, measure(context, Cards.BOOK_TEXT, 19))
				smallest = mini(smallest, measure(context, Cards.OFFER_TEXT, 20))
	for k in Deck.FAMILIES.size():
		for level in [0, 1, 9999]:
			var s: String = app.almanac._bonus(app, k, level, level > 0)
			smallest = mini(smallest, measure(s, Cards.OFFER_BONUS, 18))
	check(smallest >= 12, "%s all effects at ×1 and ×9999, minimum %d px" % [prefix, smallest])


func measure(s: String, area: Vector2, size: int) -> int:
	var layout: Dictionary = app.almanac._paragraph(app, s, area, size)
	var physical: float = app.get_viewport_transform().y.y
	var scale: float = app.almanac.ui.scale
	var px := maxi(10, app.font_pixels(layout.size * scale, physical))
	var fits: bool = layout.step * layout.lines.size() <= area.y and " ".join(layout.lines) == s
	for line in layout.lines:
		var w: float = app.body.get_string_size(line, 0, -1, px).x
		fits = fits and w <= floori(area.x * scale * physical)
		fits = fits and not line.begins_with("с.") and not line.begins_with("s.")
	if not fits:
		check(false, "Text overflow " + prefix + s)
	return px


func capture(label: String):
	await frame()
	var name := prefix + label
	var found := Rect2()
	var close := rect_for("close")
	var cue: Rect2 = app.almanac.anchor
	var start := -1
	for i in app.buttons.size():
		var row: Array = app.buttons[i]
		if row[1] == "block" and close.has_area() and row[0].encloses(close):
			found = row[0]
			start = i
			break
	if not panel.has_area():
		panel = found
	var ok := found.has_area() and found.is_equal_approx(panel)
	ok = ok and found.end.x <= app.size.x * .47 and found.position.y >= app.ledger.bounds.end.y
	ok = ok and is_equal_approx(found.position.x, cue.position.x) and is_equal_approx(found.end.y + 6., cue.position.y)
	ok = ok and cue.has_area() and app.hit(cue.get_center()) == "cards" and not found.intersects(cue)
	var last := 0.
	var targets := 0
	for i in range(start + 1, app.buttons.size()):
		var row: Array = app.buttons[i]
		var key: String = row[1]
		if key in ["block", "close", "book", "cards"] or key.begins_with("path_") or (
			key.begins_with("book_") or key.begins_with("pin") or key.begins_with("take")
		):
			ok = ok and panel.encloses(row[0]) and app.hit(row[0].get_center()) == key
		if key.begins_with("take"):
			ok = ok and row[0].position.y >= last and key == "take" + str(player.hand[targets])
			last = row[0].end.y
			targets += 1
	if app.popup == "draft":
		ok = ok and targets == 3
	else:
		for i in Deck.PATHS.size():
			var key := "path_" + str(i)
			ok = ok and app.hit(rect_for(key).get_center()) == key
	for corner in corners():
		ok = ok and app.hit(corner) == ""
	check(ok, name + " above button, reachable controls and free map corners")
	if "--shots" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var folder := OS.get_environment("TEMP").path_join("Godot_Isles")
		DirAccess.make_dir_recursive_absolute(folder)
		var image := root.get_texture().get_image()
		check(image.get_size() == target_size and root.position == OFFSCREEN, "Physical viewport " + name)
		check(image.save_png(folder.path_join(name + ".png")) == OK, "Saved " + name)
