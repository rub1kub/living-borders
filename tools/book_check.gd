extends "first_input.gd"
## godot --headless --path prototype --script ../tools/book_check.gd -- --silent
## Omit --headless for the visual matrix. No multiplayer sessions.
const OFFSCREEN := Vector2i(-24000, -24000)
const Deck = preload("res://deck.gd")
const L = preload("res://i18n/catalog.gd")
const Cards = preload("res://ui/cards.gd")
var player: Dictionary
var target_size := Vector2i(960, 540)
var prefix := ""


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
	await exercise_input()
	if DisplayServer.get_name() != "headless":
		for resolution in [Vector2i(960, 540), Vector2i(1440, 840), Vector2i(1920, 1080)]:
			target_size = resolution
			root.size = target_size
			root.position = OFFSCREEN
			for lang in ["ru", "en"]:
				for zoom in [65, 110]:
					app.options.ui = zoom
					app.options.text = 90 if zoom == 65 else 115
					app.options.language = lang
					app.apply_options()
					prefix = "%s_%d_%d_" % [lang, target_size.x, zoom]
					await samples()
	finish()


func rect_for(action: String) -> Rect2:
	for i in range(app.buttons.size() - 1, -1, -1):
		if app.buttons[i][1] == action:
			return app.buttons[i][0]
	return Rect2()


func exercise_input():
	await button("cards")
	check(app.popup == "draft", "Open a real hand")
	await button("book")
	check(app.popup == "book" and app.almanac.all_sets, "No holdings opens the full deck")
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
	await click(art.position + Vector2(5, 5))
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


func samples():
	player.cards.fill(0)
	player.choices = 0
	player.last = -1
	player.pin = -1
	player.hand = [43, 132, 159]
	player.auto = 132
	app.pointer = Vector2.ZERO
	app.popup = "draft"
	await capture("first")
	player.cards[132] = 1
	player.last = 132
	player.choices = 1
	app.almanac.begin(player)
	app.popup = "book"
	await capture("one")
	var small := rect_for("block").size.y
	player.cards[43] = 1
	player.choices = 2
	await capture("two")
	var medium := rect_for("block").size.y
	for id in player.hand:
		var level := 1 if id == 159 else 9999
		for j in 3:
			player.cards[int(id / 3) * 3 + j] = level
		player.cards[id] -= 1
	player.choices = Deck.total(player.cards)
	player.pin = 43
	await capture("three")
	check(small < medium and medium < rect_for("block").size.y, "Height follows visible rows")
	check_text(true)
	app.almanac.handle("book_all")
	app.almanac.handle("book_next")
	await capture("page")
	app.popup = "draft"
	await capture("bonus")
	check_text(false)


func check_text(book: bool):
	var smallest := 100
	for n in [1, 9999]:
		for id in Deck.CARDS.size():
			var s: String = app.game.desc(id, n)
			var px := measure(s, Cards.BOOK_TEXT if book else Cards.OFFER_TEXT, 19 if book else 21)
			smallest = mini(smallest, px)
		for k in Deck.FAMILIES.size():
			var s: String = app.game.bonus(k, n)
			if book:
				s = L.t(Deck.BONUSES[k]) + " ×%d · " % n + s
			var px := measure(s, Cards.BOOK_BONUS if book else Cards.OFFER_BONUS, 18 if book else 19)
			smallest = mini(smallest, px)
	check(smallest >= 12, "%s%s, all effects at ×1 and ×9999, minimum %d px" % [
		prefix, "book" if book else "draft", smallest])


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
	await RenderingServer.frame_post_draw
	var name := prefix + label
	var area := Rect2(Vector2.ZERO, app.size)
	var panel := rect_for("block")
	var ok := area.encloses(panel) and panel.position.y >= 123.
	if app.popup == "draft":
		var targets := 0
		for row in app.buttons:
			if row[1].begins_with("take"):
				targets += 1
				ok = ok and panel.encloses(row[0]) and app.hit(row[0].get_center()) == row[1]
		ok = ok and targets == 3
	else:
		for i in Deck.PATHS.size():
			var key := "path_" + str(i)
			ok = ok and app.hit(rect_for(key).get_center()) == key
	check(ok, name + " controls fit")
	if "--shots" in OS.get_cmdline_user_args():
		var folder := OS.get_environment("TEMP").path_join("Godot_Isles")
		DirAccess.make_dir_recursive_absolute(folder)
		var image := root.get_texture().get_image()
		check(image.get_size() == target_size and root.position == OFFSCREEN, "Physical viewport " + name)
		check(image.save_png(folder.path_join(name + ".png")) == OK, "Saved " + name)
