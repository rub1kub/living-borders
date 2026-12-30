extends RefCounted
## Strategic zoom uses a separate label pass. Simultaneous orders around a
## distant frontier should never cover a capital or the central objective.
const L = preload("res://i18n/catalog.gd")
var boxes: Array[Rect2] = []
var targets := []
var hint_area := Rect2()


# Measure the same face and physical size that will be drawn, so tap targets
# follow the visible names even when the rest of the HUD has been shrunk.
func caption(app, title: String, nominal: int, col: Color) -> Dictionary:
	var scale: float = app.get_viewport_transform().get_scale().y
	var size := maxi(nominal, ceili(12. / (scale * app.options.text * .01)))
	var pixels: int = app.font_pixels(size, scale)
	var face: Font = app.bold if pixels < 16 else app.head
	var ink := col.lerp(app.BONE, .29 if pixels < 16 else .12)
	var span := face.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels)
	return {"size": size, "font": face, "color": ink,
		"width": ceilf(span.x / scale), "height": pixels / scale}


func draw(app):
	var game = app.game
	var sea = app.sea
	boxes.clear()
	targets.clear()
	var mark: int = game.BEACON
	var own: int = game.capital(app.me)
	var order := [own, mark] if game.s.beacon else [own]
	if sea.hover >= 0 and sea.hover not in order and game.s.who[sea.hover] >= 0:
		order.append(sea.hover)
	for f in game.seats:
		if not game.alive(f):
			continue
		var i: int = game.capital(f)
		if i not in order:
			order.append(i)
	var taken: Array[Rect2] = [
		Rect2(0, 0, app.size.x, 82),
		Rect2(0, app.size.y - 96, app.size.x, 96),
		Rect2(app.size.x - 349, 78, 349, 55)
	]
	# Indicators are laid out by the map pass before country names.
	if app.layers.mode == app.layers.FRONTS and app.page == "":
		taken.append_array(app.layers.reserved)
	var announcing = app.time < app.until and not app.notice.is_empty()
	if announcing:
		var span: float = (
			app.body.get_string_size(app.notice, HORIZONTAL_ALIGNMENT_LEFT, -1, app.font_pixels(17)).x + 50
		)
		taken.append(Rect2((app.size.x - span) * .5, 78, span, 48))
	if app.paused:
		taken.append(Rect2(app.size.x * .5 - 83, 118 if announcing else 79, 166, 52))
	if app.selected >= 0 or app.builder.active or app.builder.picked >= 0:
		taken.append(Rect2(app.size.x * .5 - 428, app.size.y - 266, 856, 266))
	for i in order:
		var pt = sea.screen(game.positions[i])
		taken.append(Rect2(pt - Vector2(11, 11), Vector2(22, 22)))
		if game.capital(game.s.who[i]) == i:
			taken.append(sea.marker_flag(pt))
	# A tip is optional. Never bury a southern capital or its flag under it.
	hint_area = Rect2()
	if app.options.hints and not game.s.f[app.me].settled and game.s.t < (18 if app.options.compact else 60):
		var tip := Rect2(app.size.x * .5 - 309, app.size.y - 142, 618, 45)
		if not _overlaps(taken, tip):
			hint_area = tip
			taken.append(tip)
	for i in order:
		var f = game.s.who[i]
		var forced = sea.hover == i or i == app.selected
		if not app.options.names and i != mark and not forced:
			continue
		if i != mark and f < 0:
			continue
		var pt: Vector2 = sea.screen(game.positions[i])
		if not Rect2(Vector2.ZERO, app.size).has_point(pt):
			continue
		var title: String = game.country(f) if game.capital(f) == i else game.title(i)
		if i != mark and f != app.me and game.allied(f, app.me):
			title = L.t("teams.ally") + "  ·  " + title
		if i == mark and f >= 0:
			title += "  " + str(game.HOLD - game.s.held) + L.t("hud.s")
		var important = i == own or i == mark or forced
		var style := caption(app, title, 20 if important else 17, app.BONE if f < 0 else app.C[f])
		var width: float = style.width + 16.
		var height := ceilf(style.height) + 10.
		var gap := maxf(14., 10. / app.get_viewport_transform().get_scale().y) if i == own else 14.
		var offsets = [
			Vector2(0, -height * .5 - gap),
			Vector2(0, height * .5 + gap),
			Vector2(width * .5 + gap + 1, 0),
			Vector2(-width * .5 - gap - 1, 0)
		]
		if i == mark:
			offsets.reverse()
		if game.capital(f) == i:
			if sea.marker_flag(pt).position.x < pt.x:
				offsets[3].x -= 14
			else:
				offsets[2].x += 14
		if important:
			for distance in [28., 51.]:
				for k in 4:
					offsets.append(offsets[k] + offsets[k].normalized() * distance)
		for move in offsets:
			var rect = Rect2(pt + move - Vector2(width, height) * .5, Vector2(width, height))
			if rect.position.x < 4 or rect.end.x > app.size.x - 4:
				continue
			if _overlaps(taken, rect):
				continue
			taken.append(rect.grow(2))
			boxes.append(rect)
			targets.append(i)
			var p = rect.get_center().round()
			if important:
				app.panel(rect, Color("0c2028dd"), Color(style.color, .65), 4, false)
			app.center(
				p.x,
				p.y + style.height * .33,
				title,
				style.size,
				style.color,
				style.font,
				width - 8,
				0 if important else 4
			)
			break


func _overlaps(rects: Array[Rect2], target: Rect2) -> bool:
	for rect in rects:
		if rect.intersects(target):
			return true
	return false


func pick(p: Vector2) -> int:
	for idx in boxes.size():
		if boxes[idx].has_point(p):
			return targets[idx]
	return -1
