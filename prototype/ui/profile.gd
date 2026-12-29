extends RefCounted
## One native editor follows the player through solo, hosting and joining.
## Only commit on submission, focus loss or departure, never on every keystroke.
const L = preload("res://i18n/catalog.gd")
var field: LineEdit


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
	app.add_child(field)
	_style(app, field)
	_style(app, app.addr)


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
	var size: int = app.font_pixels(19)
	var available := field.size.x - 24
	while size > 12 and app.body.get_string_size(value, 0, -1, size).x > available:
		size -= 1
	field.add_theme_font_size_override("font_size", size)


func _submit(_text, app):
	field.release_focus()
	if app.page == "join":
		app.addr.grab_focus()


func commit(app):
	if not field.visible:
		return
	# The last click can start a game before the GUI has changed focus.
	var value: String = app.Game.clean_name(field.text)
	if value != app.nickname:
		app.set_nickname(value)
	if field.text != app.nickname:
		field.text = app.nickname
		_fit(field.text, app)


func update(app):
	var show: bool = app.page in ["setup", "network", "join"]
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


func draw(app, rect: Rect2, stacked := false):
	var label := L.t("room.nickname")
	if stacked:
		app.center(rect.get_center().x, rect.position.y - 12, label, 18, app.LOW, app.body, rect.size.x)
	else:
		app.text_at(rect.position.x - 16, rect.get_center().y + 7, label, 18, app.LOW, app.body, 2, 243)
	field.position = rect.position
	if field.size != rect.size:
		field.size = rect.size
		_fit(field.text, app)
