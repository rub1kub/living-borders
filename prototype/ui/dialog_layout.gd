extends RefCounted
## Keep dense dialogs readable on a small display without zooming the world
## or changing the user's HUD size. The same transform applies to pointer hits.
var app
var scale := 1.
var _center := Vector2.ZERO


func fit(owner, bounds: Vector2, minimum := .69) -> Rect2:
	app = owner
	_center = app.size * .5
	var room: Vector2 = (app.size - Vector2.ONE * 24) / bounds
	var physical: float = app.get_viewport_transform().y.y
	scale = minf(minf(room.x, room.y), maxf(1., minimum / physical))
	return Rect2((_center - bounds * .5).round(), bounds)


func point(p: Vector2) -> Vector2:
	return _center + (p - _center) * scale


func box(rect: Rect2) -> Rect2:
	return Rect2(point(rect.position), rect.size * scale)


func target(rect: Rect2, key: String) -> bool:
	return app.target(box(rect), key)


func panel(rect: Rect2, fill: Color, border: Color, radius: float, shadow := true):
	app.panel(box(rect), fill, border, radius * scale, shadow)


func btn(rect: Rect2, key: String, title: String, accent := false, size := 19, disabled := false):
	app.btn(box(rect), key, title, accent, size * scale, disabled)


# Preserve duplicate country numbers even when a long nickname needs
# elision. Shrinking the whole caption would make a single wide name tiny.
func fit_name(value: String, face: Font, size: int, width: float) -> String:
	var physical: float = app.get_viewport_transform().y.y
	var pixels := maxi(10, app.font_pixels(size * scale, physical))
	var limit := floori(width * scale * physical)
	var text := value.replace("\n", " ").replace("\r", " ").strip_edges()
	if face.get_string_size(text, 0, -1, pixels).x <= limit:
		return text
	var suffix := "…"
	var mark := text.rfind(" #")
	if mark > 0 and text.substr(mark + 2).is_valid_int() and text.length() - mark <= 4:
		suffix += text.substr(mark)
		text = text.left(mark)
	var lo := 0
	var hi := text.length() + 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if face.get_string_size(text.left(mid) + suffix, 0, -1, pixels).x <= limit:
			lo = mid
		else:
			hi = mid
	return text.left(lo).strip_edges() + suffix


func text_at(x, y, text, size, color, face, align := 0, width := -1.):
	var p := point(Vector2(x, y))
	app.text_at(p.x, p.y, text, size * scale, color, face, align, width * scale)


func center(x, y, text, size, color, face, width := -1.):
	text_at(x, y, text, size, color, face, 1, width)


func wrap_text(x, y, text, width, size, color, step):
	var p := point(Vector2(x, y))
	app.wrap_text(p.x, p.y, text, width * scale, size * scale, color, step * scale)


func icon(key: String, x, y, width):
	var p := point(Vector2(x, y))
	app.icon(key, p.x, p.y, width * scale)


func draw_line(a: Vector2, b: Vector2, color: Color, weight := 1., smooth := false):
	app.draw_line(point(a), point(b), color, weight * scale, smooth)


func draw_circle(p: Vector2, radius: float, color: Color, fill := true, weight := -1., smooth := false):
	app.draw_circle(point(p), radius * scale, color, fill, weight * scale if weight > 0. else -1., smooth)


func popup(owner, heading: String, width: float, height: float) -> Rect2:
	var b := fit(owner, Vector2(width, height), .75)
	if app.danger():
		var clearance: float = minf(88., app.size.y - height * scale - 8.)
		b.position.y += maxf(0., (clearance - box(b).position.y) / scale)
	var screen := Rect2(Vector2.ZERO, app.size)
	var menu: bool = app.page != ""
	app.target(screen, "block" if menu else "close")
	app.draw_rect(screen, Color("04151965"))
	panel(b, Color("0e232afc"), app.GOLD, 9)
	app.stroke(box(b.grow(-5)), Color("4c5546"), 5)
	target(b, "block")
	center(_center.x, b.position.y + 49, heading, 32, app.BONE, app.head, width - 150)
	btn(Rect2(b.end.x - 61, b.position.y + 14, 44, 40), "esc" if menu else "close", "×", false, 25)
	return b


# In-match panels share the left edge, leaving the map, clock and both
# bottom corners usable. Only the actual rectangle intercepts input.
func side(owner, heading: String, width := 520., height := 590.) -> Rect2:
	var b := fit(owner, Vector2(width, height), .73)
	scale = minf(scale, minf((app.size.y - 188.) / height, (app.size.x * .46 - 16.) / width))
	b.position += (Vector2(20, 86) - box(b).position) / scale
	target(b, "block")
	panel(b, Color("10242cfc"), app.LINE, 6)
	if heading:
		text_at(b.position.x + 22, b.position.y + 40, heading, 26, app.BONE, app.head, 0, width - 93)
	btn(Rect2(b.end.x - 57, b.position.y + 10, 44, 42), "close", "×", false, 23)
	return b
