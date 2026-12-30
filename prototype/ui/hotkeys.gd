extends "res://ui/dialog_layout.gd"
## A binding is stored only after an explicit keypress and, if it collides,
## confirmation. Escape always leaves the previous binding untouched.
const L = preload("res://i18n/catalog.gd")
const SIZE := Vector2(954, 644)
var active := false
var section := 0
var _waiting := ""
var _pending := 0
var _others := []
var _reset := false
var _error := false


func close():
	active = false
	_cancel()


func _cancel():
	_waiting = ""
	_pending = 0
	_others = []
	_reset = false
	_error = false


func capturing() -> bool:
	return active and (not _waiting.is_empty() or _reset)


func listening() -> bool:
	return capturing() and not _reset and _others.is_empty()


func capture(keys, e: InputEventKey) -> bool:
	if e.echo:
		return true
	if keys.physical(e) == KEY_ESCAPE:
		_cancel()
	elif not _reset and not _others:
		var code: int = keys.chord(e)
		if keys.valid(code) and code:
			_others = keys.conflicts(_waiting, code)
			_pending = code
			if not _others:
				_commit(keys)
	return true


func _commit(keys):
	var ok: bool = keys.reset() if _reset else keys.assign(_waiting, _pending, true)
	_cancel()
	_error = not ok


func handle(keys, key: String):
	if key in ["esc", "key_cancel"]:
		if capturing():
			_cancel()
		else:
			close()
	elif capturing():
		if key == "key_confirm" and (_reset or _others):
			_commit(keys)
		elif key == "key_clear" and _waiting and not _others:
			_pending = 0
			_commit(keys)
	elif key == "key_reset":
		_reset = true
	elif key.begins_with("key_group_"):
		section = int(key.trim_prefix("key_group_"))
		_error = false
	elif key.begins_with("key_bind_"):
		_waiting = key.trim_prefix("key_bind_")


func draw(owner, keys):
	var box := fit(owner, SIZE, .8)
	var x := box.position.x
	var y := box.position.y
	app.draw_rect(Rect2(Vector2.ZERO, app.size), Color("091a228c"))
	app.target(Rect2(Vector2.ZERO, app.size), "block")
	panel(box, Color("10242cfc"), app.LINE, 10)
	text_at(x + 29, y + 52, L.t("keys.title"), 32, app.BONE, app.head, 0, 445)
	btn(Rect2(x + 700, y + 18, 168, 44), "language", L.t("common.language"), false, 17)
	btn(Rect2(x + 882, y + 18, 45, 44), "esc", "×", false, 23)
	draw_line(Vector2(x + 28, y + 79), Vector2(x + 926, y + 79), app.LINE)
	var names: Array = keys.GROUPS.keys()
	var step := 456. / names.size()
	for n in names.size():
		var r := Rect2(x + 22, y + 92 + n * step, 221, step - 1)
		var over: bool = target(r, "key_group_" + str(n))
		if n == section or over:
			app.draw_rect(self.box(r), Color("304847" if n == section else "1c363c"))
		if n == section:
			app.draw_rect(self.box(Rect2(r.position, Vector2(4, r.size.y))), app.GOLD)
		text_at(r.position.x + 14, r.get_center().y + 6, L.t("keys.section." + names[n]),
			18, app.GOLD if n == section else app.BONE, app.bold, 0, 200)
	draw_line(Vector2(x + 258, y + 92), Vector2(x + 258, y + 546), app.LINE)
	var rows: Array = keys.GROUPS[names[section]]
	var pitch := minf(38., 456. / rows.size())
	for j in rows.size():
		_row(keys, x + 275, y + 92 + j * pitch, rows[j][0], pitch)
	draw_line(Vector2(x + 28, y + 559), Vector2(x + 926, y + 559), app.LINE)
	btn(Rect2(x + 24, y + 577, 219, 47), "key_reset", L.t("keys.reset"), false, 17)
	var info := "keys.error" if _error else "keys.click"
	text_at(x + 274, y + 596, L.t(info), 16, app.RED if _error else app.BONE, app.bold, 0, 464)
	text_at(x + 274, y + 618, L.t("keys.repeat"), 16, app.LOW, app.body, 0, 464)
	btn(Rect2(x + 761, y + 577, 166, 47), "esc", L.t("menu.done"), true, 18)
	if capturing():
		_prompt(keys, box.get_center())


func _row(keys, x: float, y: float, id: String, pitch: float):
	var code: int = keys.bindings[id]
	var key := "key_bind_" + id
	var hover := target(Rect2(x, y, 437, pitch - 2.), key)
	var color: Color = app.GOLD if hover else app.BONE
	text_at(x, y + pitch * .5 + 5, L.t("keys.action." + id), 18, color, app.body, 0, 427)
	var caption: String = keys.label(code) if code else L.t("keys.empty")
	btn(Rect2(x + 440, y + 1, 212, pitch - 4.), key, caption, false, 17)


func _prompt(keys, mid: Vector2):
	app.draw_rect(Rect2(Vector2.ZERO, app.size), Color("071319b0"))
	app.buttons.clear()
	app.target(Rect2(Vector2.ZERO, app.size), "block")
	var x := mid.x
	var y := mid.y
	var confirm := _reset or not _others.is_empty()
	var lines := ceili(_others.size() * .5)
	var height := 332. + 31. * maxi(0, lines - 1)
	var top := y - height * .5
	var width := 768. if _others else 638.
	panel(Rect2(x - width * .5, top, width, height), Color("12282fff"), app.LINE, 8)
	var title := L.t("keys.reset_title") if _reset else L.t("keys.action." + _waiting)
	center(x, top + 58, title, 27, app.BONE, app.head, width - 50)
	if _reset:
		center(x, y - 16, L.t("keys.reset_detail"), 18, app.LOW, app.body, 574)
	elif _others:
		center(x, top + 99, L.t("keys.conflict"), 18, app.GOLD, app.bold, 574)
		for j in _others.size():
			var cx := x if _others.size() == 1 else x - 172. + (j % 2) * 344.
			center(cx, top + 136 + (j / 2) * 31, L.t("keys.action." + _others[j]), 18, app.BONE, app.bold, 333)
		center(x, top + height - 131, L.t("keys.conflict_detail") % keys.label(_pending), 18, app.LOW, app.body, width - 82)
	else:
		center(x, y - 24, L.t("keys.listen"), 22, app.GOLD, app.bold, 574)
		center(x, y + 20, L.t("keys.cancel"), 17, app.LOW, app.body, 574)
	var clear: bool = not confirm and keys.bindings[_waiting] != 0
	btn(Rect2(x - (260 if confirm or clear else 110), top + height - 85, 220, 48), "key_cancel", L.t("keys.back"))
	if confirm:
		btn(Rect2(x - 24, top + height - 85, 284, 48), "key_confirm", L.t("keys.reset_now" if _reset else "keys.apply"), true)
	elif clear:
		btn(Rect2(x - 24, top + height - 85, 284, 48), "key_clear", L.t("keys.clear"), false, 18)
