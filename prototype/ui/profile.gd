extends RefCounted
## One native editor follows the player through solo, hosting and joining.
## Only commit on submission, focus loss or departure, never on every keystroke.
const L = preload("res://i18n/catalog.gd")
const Flag = preload("res://heraldry.gd")
const CELL := 24
var field: LineEdit
var editing := false
var painting := false
var _canvas := Rect2()
var _last := -1
var _ink := 2
var _expanded := ""
var _fill := false
var _history: Array[PackedByteArray] = []
var _pixels := PackedByteArray()
var _color := -1
var _sync := false
var _preview: ImageTexture
var _saved := ""
var _banner: ImageTexture
var _saved_match := false


func setup(app):
	field = LineEdit.new()
	field.name = "Nickname"
	field.hide()
	field.max_length = 16
	field.context_menu_enabled = false
	field.select_all_on_focus = true
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.add_theme_font_override("font", app.body)
	field.focus_exited.connect(commit.bind(app))
	field.text_submitted.connect(_submit.bind(app))
	field.text_changed.connect(_fit.bind(app))
	field.text_changed.connect(_typed)
	app.add_child(field)
	_style(app, field)
	_style(app, app.addr)


func _typed(_text: String):
	if editing:
		_sync = false


func _style(app, editor: LineEdit):
	editor.add_theme_color_override("font_color", app.BONE)
	editor.add_theme_color_override("font_placeholder_color", app.LOW)
	editor.add_theme_color_override("caret_color", app.GOLD)
	editor.add_theme_color_override("selection_color", Color("385864"))
	var box := StyleBoxFlat.new()
	box.bg_color = app.DARK
	box.set_border_width_all(1)
	box.border_color = app.LINE
	box.set_corner_radius_all(4)
	box.content_margin_left = 9
	box.content_margin_right = 9
	editor.add_theme_stylebox_override("normal", box)
	var focus_box := box.duplicate() as StyleBoxFlat
	focus_box.border_color = app.GOLD
	editor.add_theme_stylebox_override("focus", focus_box)


func _fit(value: String, app):
	# A 16-letter name can be wider than the editor at the largest text scale.
	var menu_scale: float = field.get_meta(&"menu_scale", 1.)
	var size: int = app.font_pixels(19 * menu_scale)
	var available := field.size.x - 24
	while size > 12 and app.body.get_string_size(value, 0, -1, size).x > available:
		size -= 1
	field.add_theme_font_size_override("font_size", size)


func _submit(_text, app):
	field.release_focus()
	if app.page == "join":
		app.addr.grab_focus()


func commit(app):
	if not field.visible or editing:
		return
	# The last click can start a game before the GUI has changed focus.
	var value: String = app.Game.clean_name(field.text)
	if value != app.nickname:
		app.set_nickname(value)
	if field.text != app.nickname:
		field.text = app.nickname
		_fit(field.text, app)


func update(app):
	var show: bool = app.page in ["setup", "network", "join", "profile"]
	if show == field.visible:
		return
	if show:
		field.placeholder_text = L.t("room.player")
		field.text = app.nickname
		_fit(field.text, app)
	else:
		commit(app)
		field.release_focus()
	field.visible = show
	if not show:
		editing = false
		release()


func draw(app, rect: Rect2, stacked := false, menu_scale := 1.):
	var label := L.t("room.nickname")
	if editing:
		pass
	elif stacked:
		app.center(rect.get_center().x, rect.position.y - 12, label, 18, app.LOW, app.body, rect.size.x)
	else:
		app.text_at(rect.position.x - 16 * menu_scale, rect.get_center().y + 7 * menu_scale,
			label, 18 * menu_scale, app.LOW, app.body, 2, 243 * menu_scale)
	field.position = rect.position
	if field.size != rect.size or field.get_meta(&"menu_scale", 1.) != menu_scale:
		field.set_meta(&"menu_scale", menu_scale)
		field.size = rect.size
		_fit(field.text, app)


func title(a):
	var r := Rect2(a.size.x - 308., 24, 282, 58)
	var hot: bool = a.target(r, "profile")
	a.panel(r, Color("152e34ed"), a.GOLD if hot else a.LINE, 6)
	if _saved != a.options.flag:
		_saved = a.options.flag
		_banner = Flag.texture(Flag.decode(_saved))
	var left := r.position.x + 15
	if _banner:
		a.draw_texture_rect(_banner, Rect2(left, r.position.y + 13, 50, 30), false)
	else:
		a.icon("banner", left + 25, r.position.y + 29, 34)
	a.draw_rect(Rect2(left, r.end.y - 10, 50, 3), Flag.tone(maxi(0, a.options.color)))
	a.text_at(left + 64, r.position.y + 26, a.nickname, 19, a.BONE, a.bold, 0, 185)
	a.text_at(left + 64, r.position.y + 47, L.t("profile.edit"), 15, a.GOLD if hot else a.LOW, a.body, 0, 185)
	if a.steam.pending and a.directory.configured:
		a.btn(Rect2(r.position.x, 92, 282, 48), "steam_join", L.t("profile.invited"), true, 17)


func open(a):
	_saved_match = FileAccess.file_exists(preload("res://recap.gd").PATH)
	editing = true
	_expanded = ""
	_color = a.options.color
	_pixels = Flag.decode(a.options.flag)
	_preview = Flag.texture(_pixels)
	_history.clear()
	_fill = false
	_sync = a.options.steam_name
	a.open_menu("profile")


func _save(a):
	var value: String = a.Game.clean_name(field.text)
	a.options.steam_name = _sync
	if not _sync:
		a.options.nickname = value
	a.options.flag = _pixels.hex_encode()
	a.set_option("color", _color)
	a.open_menu("title")


func _remember():
	if _history.size() >= 50:
		_history.pop_front()
	_history.append(_pixels.duplicate())


func cell_at(p: Vector2) -> int:
	if not _canvas.has_point(p):
		return -1
	var pos := Vector2i((p - _canvas.position) / CELL)
	return pos.x + pos.y * Flag.WIDTH


func press(p: Vector2, button: int) -> bool:
	if _expanded:
		return false
	var index := cell_at(p)
	if index < 0:
		return false
	field.release_focus()
	if button == MOUSE_BUTTON_RIGHT:
		_ink = _pixels[index] if _pixels else 0
		return true
	if button != 0:
		return true
	_remember()
	if not _pixels:
		_pixels.resize(Flag.SIZE)
	if _fill:
		_flood(index)
		_preview = Flag.texture(_pixels)
	else:
		painting = true
		_last = -1
		paint(p)
	return true


func _flood(index: int):
	var old := int(_pixels[index])
	if old == _ink:
		return
	var stack := [index]
	while stack:
		var i: int = stack.pop_back()
		if i < 0 or i >= Flag.SIZE or _pixels[i] != old:
			continue
		_pixels[i] = _ink
		if i % Flag.WIDTH:
			stack.append(i - 1)
		if i % Flag.WIDTH < Flag.WIDTH - 1:
			stack.append(i + 1)
		stack.append(i - Flag.WIDTH)
		stack.append(i + Flag.WIDTH)


func paint(p: Vector2):
	if not painting:
		return
	var index := cell_at(p)
	if index == _last:
		return
	if index >= 0:
		if _last < 0:
			_last = index
		var start := Vector2(_last % Flag.WIDTH, _last / Flag.WIDTH)
		var end := Vector2(index % Flag.WIDTH, index / Flag.WIDTH)
		var count := maxi(1, ceili(start.distance_to(end)))
		for n in range(count + 1):
			var pos := Vector2i(start.lerp(end, n / float(count)).round())
			_pixels[pos.y * Flag.WIDTH + pos.x] = _ink
		_preview = Flag.texture(_pixels)
	_last = index


func release():
	painting = false
	_last = -1


func handle(a, key: String):
	if key in ["more_ink", "more_color"]:
		field.release_focus()
		_expanded = "" if _expanded == key else key
		return
	if _expanded:
		_expanded = ""
		if not key.begins_with("ink_") and not key.begins_with("color_"):
			return
	match key:
		"esc":
			a.open_menu("title")
		"profile_save":
			_save(a)
		"flag_pen", "flag_fill":
			_fill = key == "flag_fill"
		"flag_undo":
			if _history:
				_pixels = _history.pop_back()
				_preview = Flag.texture(_pixels)
		"flag_restore":
			_remember()
			_pixels = PackedByteArray()
			_preview = null
		"color_auto":
			_color = -1
		"steam_name":
			var name: String = a.steam.nickname()
			if name or _sync:
				_sync = not _sync
				field.text = name if _sync else a.options.nickname
				_fit(field.text, a)
		_:
			if key.begins_with("ink_"):
				_ink = clampi(int(key.trim_prefix("ink_")), 0, Flag.TOTAL - 1)
			elif key.begins_with("color_"):
				_color = clampi(int(key.trim_prefix("color_")), 0, Flag.TOTAL - 1)


func _swatch(a, rect: Rect2, i: int, nation: bool, pad: float):
	var hot: bool = a.target(rect, ("color_" if nation else "ink_") + str(i))
	var value := Flag.tone(i, nation)
	var selected := i == (_color if nation else _ink)
	if selected or hot:
		a.draw_rect(rect.grow(-1.), a.BONE if selected else a.LOW, false, 2.)
	a.draw_rect(rect.grow(-pad), value)
	if selected:
		var c := rect.get_center()
		var line: Color = a.DARK if value.get_luminance() > .44 else a.BONE
		a.draw_polyline(PackedVector2Array([c + Vector2(-7,0), c + Vector2(-2,5), c + Vector2(8,-6)]), line, 3., true)


func _palette(a, origin: Vector2, step: Vector2, nation: bool):
	for i in Flag.COUNT:
		_swatch(a, Rect2(origin + Vector2(i % 8, i / 8) * step, step), i, nation, 4.)
	var key := "more_color" if nation else "more_ink"
	var r := Rect2(origin + Vector2(8. * step.x + 4., 2.), Vector2(step.x - 4., 2. * step.y - 4.))
	var hot: bool = a.target(r, key)
	var current := _color if nation else _ink
	a.panel(r, a.INK, a.BONE if _expanded == key or hot else a.GOLD if current >= Flag.COUNT else a.LINE, 4.)
	for k in 6:
		var chip := Rect2(r.position + Vector2(5 + k * (r.size.x - 10) / 6., 7), Vector2(ceilf((r.size.x - 10) / 6.), 16.))
		a.draw_rect(chip, Color.from_hsv(k / 6., .64, .96))
	if current >= 0:
		a.draw_rect(Rect2(r.position + Vector2(5., 27.), Vector2(r.size.x - 10., 18.)), Flag.tone(current, nation))
	a.center(r.get_center().x, r.end.y - 12, "+" if key != _expanded else "−", 23, a.BONE, a.bold)


func _all_colours(a, at: Vector2):
	var nation := _expanded == "more_color"
	var step := Vector2(32, 32)
	var area := Rect2(at, step * Vector2(16, 8))
	a.panel(area.grow(6), a.INK, a.LINE, 6)
	a.target(area.grow(6), "block")
	for i in range(Flag.COUNT, Flag.TOTAL):
		var pos := area.position + Vector2(i % 16, (i - Flag.COUNT) / 16) * step
		_swatch(a, Rect2(pos, step), i, nation, 2.)


func editor(a):
	var x: float = roundf(a.size.x * .5 - 466)
	var y: float = roundf(a.size.y * .5 - 311)
	a.draw_rect(Rect2(Vector2.ZERO, a.size), Color("06181fc9"))
	a.panel(Rect2(x, y, 932, 622), a.INK, a.LINE, 10)
	x += 32.
	a.text_at(x, y + 60, L.t("profile.title"), 38, a.BONE, a.head, 0, 440)
	var side: float = x + 528.
	a.text_at(x, y + 118, L.t("profile.flag"), 22, a.BONE, a.bold)
	for i in 4:
		var id: String = ["flag_pen", "flag_fill", "flag_undo", "flag_restore"][i]
		var active: bool = i == 0 and not _fill or i == 1 and _fill
		var disabled: bool = i == 2 and not _history or i == 3 and not _pixels
		a.btn(Rect2(x + 90 + i * 99, y + 91, 93, 42), id, L.t("profile." + id), active, 16, disabled)
	_canvas = Rect2(x, y + 149, CELL * Flag.WIDTH, CELL * Flag.HEIGHT)
	a.draw_rect(_canvas.grow(2), a.LINE)
	if _preview:
		a.draw_texture_rect(_preview, _canvas, false)
	else:
		a.draw_rect(_canvas, Flag.PAINTS[0])
	for n in range(1, Flag.WIDTH):
		var top := _canvas.position + Vector2(n * CELL, 0)
		a.draw_line(top, top + Vector2(0, _canvas.size.y), Color("51647239"))
	for n in range(1, Flag.HEIGHT):
		var left := _canvas.position + Vector2(0, n * CELL)
		a.draw_line(left, left + Vector2(_canvas.size.x, 0), Color("51647239"))
	_palette(a, Vector2(x, y + 453), Vector2(53.33, 48), false)
	if _preview:
		a.draw_texture_rect(_preview, Rect2(x + 392, y + 26, 80, 48), false)
	a.text_at(x, y + 582, L.t("profile.draw"), 16, a.LOW, a.body, 0, 480)
	a.draw_line(Vector2(side - 24, y + 32), Vector2(side - 24, y + 588), a.LINE)
	a.text_at(side, y + 61, L.t("profile.name"), 22, a.BONE, a.bold)
	draw(a, Rect2(side, y + 80, 340, 54))
	var steam_ok: bool = a.steam.ready and not a.steam.nickname().is_empty()
	a.btn(Rect2(side, y + 150, 340, 48), "steam_name", L.t("profile.unlink" if _sync else "profile.sync"), _sync, 17, not steam_ok and not _sync)
	a.text_at(side, y + 227, L.t("profile.detail" if steam_ok else "profile.offline" if a.steam.ready else "profile.standalone"), 16, a.LOW, a.body, 0, 340)
	a.text_at(side, y + 299, L.t("profile.color"), 22, a.BONE, a.bold, 0, 210)
	a.btn(Rect2(side + 234, y + 269, 106, 40), "color_auto", L.t("profile.auto"), _color < 0, 16)
	_palette(a, Vector2(side, y + 326), Vector2(37.77, 43), true)
	a.text_at(side, y + 449, L.t("profile.conflict"), 16, a.LOW, a.body, 0, 340)
	if _saved_match:
		a.btn(Rect2(side, y + 469, 340, 43), "recap_last", L.t("recap.last"), false, 16)
	a.btn(Rect2(side, y + 532, 135, 56), "esc", L.t("profile.cancel"), false, 19)
	a.btn(Rect2(side + 145, y + 532, 195, 56), "profile_save", L.t("profile.save"), true, 19)
	if _expanded:
		var pos := Vector2(side + 340 - 512 - 44, y + 148) if _expanded == "more_color" else Vector2(x - 16, y + 184)
		_all_colours(a, pos)
