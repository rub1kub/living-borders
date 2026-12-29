extends RefCounted
## A delivery is the difference between two confirmed village receipts.
## Treasury changes also include cards, purchases and taxes, so never use those.
const LIFE := 1.75
const LIMIT := 6
const RISE := 36.
const LABEL_GAP := 40.
const ICONS := ["food", "wood"]
const TINTS := [Color("ffedaa"), Color("ffe2c1"), Color("d0efb7")]
const TEXT_SIZE := 22
var _game_id := 0
var _turn := -1
var _receipts := {}
var _active := {}


func clear():
	_game_id = 0
	_turn = -1
	_receipts.clear()
	_active.clear()


func _visible(app) -> bool:
	if not app.options.floaters or app.hidden_hud or app.sea.overview or app.sea.detail < .6:
		return false
	return (
		app.page == "watch"
		or (
			app.running
			and app.page.is_empty()
			and not app.popup
			and not app.sketching
			and not app.quote
		)
	)


func update(app, dt: float):
	if not _visible(app):
		if _turn >= 0:
			clear()
		return
	var g = app.game
	if _game_id != g.get_instance_id() or _turn > g.s.t:
		clear()
		_game_id = g.get_instance_id()
	# Readable at every game speed, frozen along with the spectator or solo clock.
	var paused: bool = app.demo.paused if app.page == "watch" else app.paused
	if not paused and not _active.is_empty():
		for key in _active.keys():
			var mark = _active[key]
			mark.age += dt
			if mark.age >= LIFE:
				_active.erase(key)
	if _turn == g.s.t:
		return
	_turn = g.s.t
	var current := {}
	for i in app.sea.visible_sites:
		var owner: int = g.s.who[i]
		if owner < 0 or i == g.BEACON or (owner != app.me and app.page != "watch"):
			continue
		var v: Dictionary = g.s.villages[i]
		# Capture, relocation and founding each start a new baseline.
		var key := Vector4i(i, owner, v.origin, v.born)
		var total := Vector3i(v.received[0], v.received[1], v.n)
		current[key] = total
		var gain: Vector3i = total - _receipts.get(key, total)
		if paused or gain == Vector3i.ZERO or gain.x < 0 or gain.y < 0 or gain.z < 0:
			continue
		if _active.has(key):
			gain += _active[key].gain
		_active[key] = {"gain": gain, "age": 0.}
	_receipts = current
	for key in _active.keys():
		if not current.has(key):
			_active.erase(key)


func _anchor(app, key: Vector4i, watch: bool, top: float) -> Vector2:
	var at: Vector2 = app.sea.screen(app.game.positions[key.x])
	var min_y := top + RISE + 20.
	if at.y < min_y or at.y >= app.size.y:
		return Vector2.INF
	var home: bool = app.game.capital(key.y) == key.x
	var height: float = (43. if home else 31.) * app.sea.factor
	# world_marks keeps the selected capital's name even with labels off.
	# Reserve the full rise on one side of it, including the close-up offset.
	if home and not watch and (app.options.names or key.x == app.selected):
		var label_y: float = at.y - (59. if app.sea.detail > 1.65 else 56.) * app.sea.factor
		if label_y >= min_y + LABEL_GAP:
			return Vector2(at.x, label_y - LABEL_GAP)
		if label_y >= 99.:
			at.x += 94. if at.x < app.size.x - 220. else -94.
			return Vector2(at.x, maxf(min_y, label_y + LABEL_GAP + RISE))
	at.y = maxf(min_y, at.y - maxf(36., height))
	return at


func draw(app):
	if _active.is_empty() or not _visible(app) or app.game.get_instance_id() != _game_id:
		return
	var watch: bool = app.page == "watch"
	var top := 82. if watch else 130.
	var bottom := 125. if watch or (app.selected < 0 and not app.citizen) else 192.
	var safe := Rect2(10, top, app.size.x - 20., app.size.y - top - bottom)
	var used: Array[Rect2] = []
	var scale_y: float = app.get_viewport_transform().y.y * app.options.text * .01
	var hint := clampi(ceili(12. / maxf(.01, scale_y)), TEXT_SIZE, 32)
	var size: int = app.font_pixels(hint)
	var icon := size + 3
	var font: Font = app.bold
	var focus: int = app.demo.site if watch else app.selected
	var keys := _active.keys()
	if focus >= 0:
		for j in keys.size():
			if keys[j].x == focus:
				keys.push_front(keys.pop_at(j))
				break
	for key in keys:
		if app.game.s.who[key.x] != key.y:
			continue
		var mark = _active[key]
		var at := _anchor(app, key, watch, top)
		if not at.is_finite():
			continue
		var t: float = mark.age / LIFE
		at.y -= RISE * (1. - (1. - t) * (1. - t))
		var fields := 3 if app.sea.detail >= 1.2 or key.x == focus else 2
		var width := 0.
		var pieces := []
		for k in fields:
			if mark.gain[k] <= 0:
				continue
			var label := "+" + str(mark.gain[k])
			if width > 0.:
				width += 9.
			pieces.append([k, label, width])
			width += icon + 3. + font.get_string_size(label, 0, -1, size).x
		if pieces.is_empty():
			continue
		var box := Rect2((at - Vector2(width * .5, 18)).round(), Vector2(width, 36))
		if not safe.encloses(box) or used.any(func(r): return r.intersects(box)):
			continue
		used.append(box.grow(5.))
		var alpha := smoothstep(0., .08, t) * (1. - smoothstep(.64, 1., t))
		for piece in pieces:
			var k: int = piece[0]
			var label: String = piece[1]
			var x: float = box.position.x + piece[2]
			var img: Texture2D = app.icons[ICONS[k]] if k < 2 else app.sea.parish.art["villager2_0"]
			var w := roundf(icon * img.get_width() / float(img.get_height()))
			var rect := Rect2(roundf(x + (icon - w) * .5), roundf(at.y - icon * .5), w, icon)
			app.draw_circle(
				rect.get_center(), icon * .54, Color(app.DARK, alpha * .58), true, -1., true
			)
			app.draw_texture_rect(img, rect, false, Color(Color.WHITE, alpha))
			app.text_at(
				x + icon + 3.,
				at.y + size * .34,
				label,
				hint,
				Color(TINTS[k], alpha),
				font,
				0,
				-1,
				5
			)
		if used.size() == LIMIT:
			return
