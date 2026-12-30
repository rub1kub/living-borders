extends "first_input.gd"
## godot --headless --path prototype --script ../tools/landforms_input.gd -- --silent
const World = preload("res://maps/world.gd")
const L = preload("res://i18n/catalog.gd")


func run():
	if not isolate_profile():
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(960, 540)
	await frame()
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	app.set_option("ui", 110)
	app.set_option("text", 115)
	app.room._resize(3)
	await frame()
	for lang in ["ru", "en"]:
		app.set_option("language", lang)
		await button("atlas")
		await button("landforms")
		var atlas = app.atlas
		for kind in World.LANDFORMS:
			await button("map_" + kind)
			check(atlas.kind == kind and atlas.spots.size() == 61 and atlas.field.visible,
				"Playable " + kind + " preview " + lang)
			check(not L.t("terrain." + kind).begins_with("terrain.") and not L.t("atlas." + kind).begins_with("atlas."),
				"Translated " + kind + " " + lang)
			for entry in app.buttons:
				if not Rect2(Vector2.ZERO, app.size).encloses(entry[0]) or app.hit(entry[0].get_center()) != entry[1]:
					check(false, "Misplaced control " + str(entry[1]))
			if kind in ["caldera", "passes", "whirlpool"]:
				await capture_frame("atlas-" + lang + "-" + kind)
		var prior: PackedByteArray = atlas.canvas.tiles
		atlas.field.text = "987654321"
		await button("apply_seed")
		var changed: PackedByteArray = atlas.canvas.tiles
		check(atlas.world_seed == 987654321 and changed != prior, "Seed changes actual geography")
		await button("edit")
		check(atlas.editing and atlas.canvas.tiles == changed, "Editor receives the same map")
		await button("esc")
		await button("use_map")
		check(app.page == "title" and app.room.kind == "whirlpool" and app.room.tiles == changed,
			"Current preview enters match setup")
		await button("atlas")
		check(app.atlas.kind == "whirlpool" and app.atlas.world_seed == 987654321, "Reopen current terrain")
		await button("ready")
		await button("map_world")
		check(app.atlas.kind == "world", "Existing collection still available")
		await button("esc")
	finish()
