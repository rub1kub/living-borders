extends RefCounted
## The atlas edits a local copy. Only an explicit selection changes the next match.
const Rules = preload("res://match_rules.gd")
const World = preload("res://maps/world.gd")
const Store = preload("res://maps/atlas_store.gd")
const Layout = preload("res://maps/placement.gd")
const L = preload("res://i18n/catalog.gd")
const Terrain = preload("res://maps/canvas_model.gd")
const SWATCH = ["1c5269", "93b76a", "386c4c", "877e71", "deb975", "d6e3dd"]
const NAMES = ["water", "meadow", "woods", "mountain", "sand", "snow"]
var app
var canvas = Terrain.new()
var field: LineEdit
var back = "title"
var map_rect = Rect2()
var editing = false
var painting = false
var choosing_saved = false
var bucket = false
var brush = 1
var radius = 6
var kind = "classic"
var label = ""
var world_seed = 623
var density = 55
var spots = []
var size_scale := Rules.DEFAULT_SCALE
var capitals := []
var plan
var saved = []
var offset = 0
var thumbnail: ImageTexture
var message = ""
var selected_id = ""
var edited = false
var cursor = Vector2.ZERO


func setup(owner):
	app = owner
	field = LineEdit.new()
	field.hide()
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.add_theme_font_override("font", app.body)
	field.add_theme_font_size_override("font_size", 17)
	field.context_menu_enabled = false
	field.text_submitted.connect(_submit)
	app.add_child(field)


func _submit(_s):
	field.release_focus()
	if not editing:
		reroll(false)


func chosen_name():
	return app.room.map_title()


func open():
	back = app.page
	app.open_menu("atlas")
	saved = Store.list_maps()
	message = ""
	offset = 0
	selected_id = ""
	var w = app.room
	choosing_saved = w.kind == "custom"
	kind = w.kind
	world_seed = w.seed_value
	label = w.label
	density = w.density
	size_scale = w.size_scale
	canvas.reset(w.tiles)
	spots = w.spots
	plan = w.plan
	capitals = w.capitals
	refresh()
	update_field()


func prepare_preview():
	if kind == "classic" and size_scale == 1:
		spots = World.Basin.SITES
	else:
		spots = Layout.arrange(canvas.tiles, world_seed, kind, size_scale)
	var seats = mini(app.room.total(), Rules.capacity(size_scale))
	plan = World.Starts.new(spots, canvas.tiles, size_scale, kind)
	capitals = plan.pick(seats)


func hide():
	painting = false
	editing = false
	field.hide()


func update_field():
	field.release_focus()
	field.visible = editing or _seeded(kind)
	field.max_length = 32 if editing else 9
	field.placeholder_text = L.t("atlas.name") if editing else L.t("atlas.seed")
	field.text = label if editing else str(world_seed)


func _seeded(key: String) -> bool:
	return key in ["random", "islands", "wall", "anthill"] or key in World.LANDFORMS


func select(key):
	if key == kind and _seeded(key):
		return
	kind = key
	selected_id = ""
	message = ""
	label = ""
	density = 55
	world_seed = 623 if key == "classic" else 12071
	size_scale = 1 if key == "classic" and back == "title" else app.room.size_scale
	regenerate()
	update_field()


func regenerate():
	canvas.reset(World.make_tiles(kind, world_seed, density))
	prepare_preview()
	refresh()


func reroll(randomize_seed = true):
	if randomize_seed:
		world_seed = randi_range(1, 999999999)
	elif field.text.is_valid_int():
		world_seed = clampi(field.text.to_int(), 0, 999999999)
	else:
		message = L.t("atlas.bad_seed")
		return
	message = ""
	regenerate()
	update_field()


func refresh():
	var img = terrain_image(canvas.tiles)
	if thumbnail:
		thumbnail.update(img)
	else:
		thumbnail = ImageTexture.create_from_image(img)


static func terrain_image(tiles: PackedByteArray) -> Image:
	var img = Image.create(280, 160, false, Image.FORMAT_RGB8)
	var colors = []
	for value in SWATCH:
		colors.append(Color(value))
	var beach := Color("ffe6ac")
	var shallows := Color("629b97")
	var shelf := Color("347681")
	var blue := Color("245d72")
	for y in 160:
		for x in 280:
			var i = y * 280 + x
			var k = tiles[i]
			var c: Color = colors[k]
			# Sample successive shore bands in the 280-wide grid. No extra
			# textures or distance fields are needed on each editor stroke.
			if x > 0 and x < 279 and y > 0 and y < 159:
				if k:
					if not tiles[i - 1] or not tiles[i + 1] or not tiles[i - 280] or not tiles[i + 280]:
						c = c.lerp(beach, .49)
				elif tiles[i - 1] or tiles[i + 1] or tiles[i - 280] or tiles[i + 280]:
					c = shallows
				elif x > 1 and x < 278 and y > 1 and y < 158 and (
						tiles[i - 2] or tiles[i + 2] or tiles[i - 560] or tiles[i + 560]
						or tiles[i - 281] or tiles[i + 281] or tiles[i - 279] or tiles[i + 279]):
					c = shelf
				elif x > 3 and x < 276 and y > 3 and y < 156 and (
						tiles[i - 4] or tiles[i + 4] or tiles[i - 1120] or tiles[i + 1120]
						or tiles[i - 842] or tiles[i + 842] or tiles[i - 838] or tiles[i + 838]):
					c = blue
			if k:
				c = c.darkened(((i * 71 + x * y) % 17) * .004)
			img.set_pixel(x, y, c)
	return img


func edit():
	canvas.reset(canvas.tiles)
	editing = true
	edited = false
	message = ""
	bucket = false
	update_field()


func save():
	var positions = Layout.arrange(canvas.tiles, world_seed, "custom", size_scale)
	if positions.is_empty():
		message = L.t("atlas.need_land")
		return
	var name = field.text.strip_edges()
	if not name:
		name = L.t("atlas.my_world") + " " + str(saved.size() + 1)
	var id = Store.save_map(name, canvas.tiles, world_seed)
	if id.is_empty():
		message = L.t("atlas.failed")
		return
	editing = false
	edited = false
	choosing_saved = true
	offset = 0
	saved = Store.list_maps()
	load_saved(id)
	message = L.t("atlas.saved_ok")


func load_saved(id):
	var item = Store.load_map(id)
	if not item:
		message = L.t("atlas.failed")
		return
	message = ""
	selected_id = id
	kind = "custom"
	label = item.name
	world_seed = item.seed
	canvas.reset(item.tiles)
	prepare_preview()
	refresh()
	update_field()


func apply_world(start):
	if field.visible and field.text != str(world_seed):
		reroll(false)
		if message:
			return
	if spots.is_empty():
		message = L.t("atlas.need_land")
		return
	app.room.select(kind, world_seed, density, label, canvas.tiles, size_scale, spots, plan)
	hide()
	if start and back != "network":
		app.start_solo()
	else:
		app.open_menu(back)


func cell(p):
	return Vector2i(((p - map_rect.position) / map_rect.size * Vector2(280, 160)).floor())


func press(p, button):
	if not editing or not map_rect.has_point(p):
		return false
	field.release_focus()
	var tile = 0 if button == MOUSE_BUTTON_RIGHT else brush
	cursor = p
	edited = true
	message = ""
	if bucket:
		canvas.fill(cell(p), tile)
	else:
		painting = true
		canvas.begin_stroke(cell(p), tile, radius)
	refresh()
	return true


func move(p):
	if painting and cell(p) != cell(cursor):
		canvas.stroke_to(cell(p).clamp(Vector2i.ZERO, Vector2i(279, 159)))
		refresh()
	cursor = p


func release(p):
	move(p)
	canvas.end_stroke()
	painting = false


func handle(key):
	if painting:
		release(cursor)
	if key.begins_with("map_"):
		select(key.substr(4))
	elif key.begins_with("file_"):
		load_saved(key.substr(5))
	elif key.begins_with("brush_"):
		brush = int(key.substr(6))
	else:
		match key:
			"esc":
				if editing:
					if edited and message != L.t("atlas.discard"):
						message = L.t("atlas.discard")
						return
					editing = false
					if selected_id:
						load_saved(selected_id)
					else:
						regenerate()
					update_field()
					message = ""
				else:
					app.open_menu(back)
			"ready":
				choosing_saved = false
				if kind == "custom" or kind in World.LANDFORMS:
					select("classic")
			"landforms":
				choosing_saved = false
				if kind not in World.LANDFORMS:
					select(World.LANDFORMS[0])
			"mine":
				choosing_saved = true
				if saved:
					load_saved(saved[0].id)
			"older", "newer":
				offset = clampi(offset + (8 if key == "older" else -8), 0, maxi(saved.size() - 1, 0))
			"play_map":
				apply_world(true)
			"use_map":
				apply_world(false)
			"edit":
				edit()
			"save":
				save()
			"new_seed":
				reroll()
			"apply_seed":
				reroll(false)
			"den_minus", "den_plus":
				density = clampi(density + (5 if key == "den_plus" else -5), 30, 80)
				reroll(false)
			"size_up", "size_down":
				radius = clampi(radius + (1 if key == "size_up" else -1), 1, 24)
			"undo", "redo":
				if canvas.undo() if key == "undo" else canvas.redo():
					refresh()
				message = ""
			"bucket":
				bucket = not bucket
			"clear":
				canvas.begin_stroke(Vector2i(140, 80), 0, 170)
				canvas.end_stroke()
				edited = true
				message = ""
				refresh()


func draw():
	var corner = ((app.size - Vector2(1180, 704)) * .5).round()
	var x = corner.x
	var y = corner.y
	var a = app
	a.draw_rect(Rect2(Vector2.ZERO, a.size), Color("031216ac"))
	a.panel(Rect2(corner, Vector2(1180, 704)), Color("10252e"), a.LINE, 10)
	a.text_at(x + 30, y + 54, L.t("atlas.editor" if editing else "atlas.library"), 36, a.BONE, a.head, 0, 590)
	a.btn(Rect2(x + 1110, y + 16, 46, 43), "esc", "×", false, 23)
	a.draw_line(corner + Vector2(27, 78), corner + Vector2(1153, 78), a.LINE)
	map_rect = Rect2(x + 310, y + 106, 840, 480)
	a.panel(map_rect.grow(4), a.DARK, a.LINE, 5, false)
	if kind == "classic" and size_scale == 1 and not editing:
		a.draw_texture_rect_region(preload("res://art/basin.png"), map_rect, Rect2(150, 150, 840, 480))
	else:
		a.draw_texture_rect(thumbnail, map_rect, false)
	if editing:
		draw_editor(x, y)
	else:
		draw_browser(x, y)
	if message:
		a.panel(Rect2(x + 335, y + 514, 790, 52), a.INK, a.GOLD, 5, false)
		a.center(x + 730, y + 548, message, 19, a.BONE, a.bold, 750)


func draw_browser(x, y):
	var a = app
	var heading = label if label else L.t("atlas." + kind)
	var details = L.t("room.map_detail") % [840 * size_scale, 480 * size_scale, Rules.towns(size_scale)]
	a.text_at(x + 640, y + 50, details, 17, a.LOW, a.body, 2, 318)
	a.text_at(x + 1092, y + 51, heading, 25, a.GOLD, a.head, 2, 426)
	var new_maps: bool = kind in World.LANDFORMS
	a.btn(Rect2(x + 28, y + 102, 88, 42), "ready", L.t("atlas.ready"), not choosing_saved and not new_maps, 16)
	a.btn(Rect2(x + 121, y + 102, 90, 42), "landforms", L.t("atlas.landforms"), not choosing_saved and new_maps, 16)
	a.btn(Rect2(x + 216, y + 102, 69, 42), "mine", L.t("atlas.mine"), choosing_saved, 16)
	if choosing_saved:
		for n in range(offset, mini(offset + 8, saved.size())):
			var entry = saved[n]
			a.btn(
				Rect2(x + 28, y + 155 + (n - offset) * 43, 257, 39),
				"file_" + entry.id,
				entry.name,
				entry.id == selected_id,
				17
			)
		if saved.size() > 8:
			a.btn(Rect2(x + 28, y + 520, 122, 40), "newer", "‹", false, 22, offset == 0)
			a.btn(Rect2(x + 159, y + 520, 126, 40), "older", "›", false, 22, offset + 8 >= saved.size())
		if saved.is_empty():
			a.wrap_text(x + 36, y + 202, L.t("atlas.empty"), 232, 17, a.LOW, 24)
	else:
		var collection: Array = World.LANDFORMS if new_maps else World.STANDARD
		for idx in collection.size():
			var key = collection[idx]
			var r = Rect2(x + 28, y + 154 + 43 * idx, 257, 41)
			var hover = a.target(r, "map_" + key)
			if kind == key or hover:
				a.panel(r, Color("233e41"), a.LINE if not hover else a.GOLD, 4, false)
			a.text_at(
				r.position.x + 13,
				r.position.y + 27,
				L.t("atlas." + key),
				18,
				a.GOLD if kind == key else a.BONE,
				a.bold if kind == key else a.body,
				0,
				222
			)
	_draw_starts()
	var bottom = y + 615
	a.btn(Rect2(x + 28, bottom, 257, 56), "edit", L.t("atlas.edit"), false, 19)
	if field.visible:
		field.position = Vector2(x + 309, bottom + 10)
		field.size = Vector2(132, 40)
		a.btn(Rect2(x + 447, bottom + 10, 59, 40), "apply_seed", L.t("atlas.ok"), false, 16)
		a.btn(Rect2(x + 512, bottom + 10, 140, 40), "new_seed", L.t("atlas.reroll"), false, 16)
		if new_maps:
			var lines := L.t("terrain." + kind).split("\n")
			for line in lines.size():
				a.text_at(x + 670, bottom + 23 + line * 22, lines[line], 16, a.LOW, a.body, 0, 210)
		if kind == "random":
			a.text_at(x + 670, bottom + 35, L.t("atlas.land"), 16, a.LOW)
			a.btn(Rect2(x + 732, bottom + 10, 40, 40), "den_minus", "−", false, 20, density <= 30)
			a.center(x + 804, bottom + 36, str(density) + "%", 17, a.BONE, a.bold)
			a.btn(Rect2(x + 837, bottom + 10, 40, 40), "den_plus", "+", false, 20, density >= 80)
	else:
		a.text_at(x + 311, bottom + 35, L.t("atlas.legend" if a.room.beacon else "room.solo_detail"), 17, a.LOW, a.body, 0, 536)
	if back in ["network", "setup"]:
		a.btn(Rect2(x + 891, bottom, 259, 56), "use_map", L.t("atlas.choose"), true, 19)
	else:
		a.btn(Rect2(x + 891, bottom, 126, 56), "use_map", L.t("atlas.choose"), false, 17)
		a.btn(Rect2(x + 1026, bottom, 124, 56), "play_map", L.t("atlas.play"), true, 19)


# Capital choices belong to the live map. Only the fixed objective is known.
func _draw_starts():
	if not app.room.beacon or spots.size() <= Rules.BEACON or capitals.is_empty():
		return
	var scale_px: float = maxf(.35, app.get_viewport_transform().get_scale().x)
	var pt: Vector2 = map_rect.position + spots[Rules.BEACON] * map_rect.size / (Vector2(840, 480) * size_scale)
	var span := Vector2.ONE * maxf(26., 18. / scale_px)
	var corner := (pt - span * .5).round().clamp(map_rect.position, map_rect.end - span)
	app.draw_texture_rect(app.sea.markers[-1][2], Rect2(corner, span), false)


func draw_editor(x, y):
	var a = app
	field.position = Vector2(x + 690, y + 18)
	field.size = Vector2(397, 42)
	for k in 6:
		var r = Rect2(x + 28, y + 104 + k * 47, 257, 43)
		var hover = a.target(r, "brush_" + str(k))
		if k == brush or hover:
			a.panel(r, Color("283d41"), a.GOLD if k == brush else a.LINE, 4, false)
		a.draw_rect(Rect2(r.position + Vector2(13, 10), Vector2(23, 23)), Color(SWATCH[k]))
		a.text_at(
			x + 81,
			r.position.y + 28,
			L.t("atlas." + NAMES[k]),
			18,
			a.GOLD if k == brush else a.BONE,
			a.body,
			0,
			190
		)
	a.btn(
		Rect2(x + 28, y + 402, 257, 44),
		"bucket",
		L.t("atlas.bucket" if bucket else "atlas.brush"),
		bucket,
		17
	)
	a.btn(Rect2(x + 28, y + 459, 49, 43), "size_down", "−", false, 22, bucket or radius <= 1)
	a.center(x + 156, y + 488, L.t("atlas.size") + "  " + str(radius), 17, a.BONE, a.bold, 150)
	a.btn(Rect2(x + 236, y + 459, 49, 43), "size_up", "+", false, 22, bucket or radius >= 24)
	a.btn(Rect2(x + 28, y + 539, 124, 46), "undo", L.t("atlas.undo"), false, 17)
	a.btn(Rect2(x + 160, y + 539, 125, 46), "redo", L.t("atlas.redo"), false, 17)
	a.btn(Rect2(x + 28, y + 615, 257, 56), "clear", L.t("atlas.clear"), false, 18)
	a.wrap_text(x + 311, y + 638, L.t("atlas.how"), 525, 17, a.LOW, 23)
	a.btn(Rect2(x + 865, y + 615, 285, 56), "save", L.t("atlas.save"), true, 18)
	if map_rect.has_point(cursor):
		a.draw_arc(cursor, 4 if bucket else radius * 3 + 1, 0, TAU, 48, a.DARK, 3)
		a.draw_arc(cursor, 4 if bucket else radius * 3 + 1, 0, TAU, 48, a.BONE, 1.5)
