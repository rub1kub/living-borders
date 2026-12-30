extends RefCounted

const L = preload("res://i18n/catalog.gd")
const Art = preload("res://insignia.gd")
const Deck = preload("res://deck.gd")
const WIDTH := 1160.
const COLUMN := 364.
const GAP := 12.
const MARGIN := 22.
const ROW := 150.
const OFFER_TEXT := Vector2(COLUMN - 30, 88)
const OFFER_BONUS := Vector2(COLUMN - 30, 75)
const BOOK_TEXT := Vector2(COLUMN - 24, ROW - 84)
const BOOK_BONUS := Vector2(2 * COLUMN + GAP - 24, 46)
const COLORS := [
	Color("a8d6e1"), Color("afd198"), Color("eeb873"), Color("87cecf"),
	Color("f1c982"), Color("ceb1dc"), Color("d5ab92"), Color("e5cb94")
]
var ui := preload("res://ui/dialog_layout.gd").new()
var all_sets := false
var page := 0
var path := -1


func begin(p):
	page = 0
	path = -1
	all_sets = p.choices == 0


func handle(key: String) -> bool:
	match key:
		"book_held", "book_all":
			all_sets = key == "book_all"
			page = 0
			path = -1
		"book_prev":
			page = maxi(0, page - 1)
		"book_next":
			page += 1
		_:
			if not key.begins_with("path_"):
				return false
			var category := int(key.trim_prefix("path_"))
			path = -1 if path == category else category
			all_sets = true
			page = 0
	return true


func _window(a, height: float, bottom: bool) -> Rect2:
	var b := ui.fit(a, Vector2(WIDTH, height), .78)
	# Keep both screens below alerts, even if one appears during a press.
	ui.scale = minf(ui.scale, (a.size.y - 140.) / height)
	var y: float = a.size.y - height * ui.scale - 16.
	if not bottom:
		var screen := Rect2(Vector2.ZERO, a.size)
		a.target(screen, "close")
		a.draw_rect(screen, Color("04151985"))
		y = maxf(124., ui.box(b).position.y)
	b.position.y += (y - ui.box(b).position.y) / ui.scale
	ui.panel(b, Color("0d2229fd"), a.LINE, 8)
	ui.target(b, "block")
	ui.btn(Rect2(b.end.x - 65, b.position.y + 12, 44, 44), "close", "×", false, 24)
	return b


func _wrap(face: Font, words: PackedStringArray, width: int, px: int) -> PackedStringArray:
	var lines := PackedStringArray()
	var row := ""
	for token in words:
		var candidate := token if not row else row + " " + token
		if row and face.get_string_size(candidate, 0, -1, px).x > width:
			lines.append(row)
			row = token
		else:
			row = candidate
	if row:
		lines.append(row)
	return lines


func _paragraph(a, label: String, area: Vector2, size: int) -> Dictionary:
	# Wrap at the final raster size, including the player's text preference.
	var physical: float = a.get_viewport_transform().y.y
	var ratio := physical * ui.scale
	var width := floori(area.x * ratio) - 1
	var words := label.split(" ", false)
	for i in range(words.size() - 1, 0, -1):
		if words[i] in ["с", "с.", "s", "s."] and words[i - 1].is_valid_int():
			words[i - 1] += " " + words[i]
			words.remove_at(i)
	var lines: PackedStringArray
	var step: float
	while true:
		var px := maxi(10, a.font_pixels(size * ui.scale, physical))
		lines = _wrap(a.body, words, width, px)
		step = roundf(px * 1.18) / ratio
		if step * lines.size() <= area.y or px <= 10:
			break
		size -= 1
	return {"lines": lines, "step": step, "size": size}


func _description(a, label: String, rect: Rect2, shade: Color, size := 19, middle := false):
	var text := _paragraph(a, label, rect.size, size)
	var y := rect.position.y
	if middle:
		y += (rect.size.y - text.step * text.lines.size()) * .5
	for j in text.lines.size():
		ui.text_at(rect.position.x, y + text.step * (j + .78),
			text.lines[j], text.size, shade, a.body, 0, rect.size.x)


func draft(a):
	var g = a.game
	var s = g.s
	var p = s.f[a.me]
	if p.hand.size() != 3:
		return
	var show_bonus: bool = p.hand.any(func(id): return g.upgrade(a.me, id))
	var b := _window(a, 530 if show_bonus else 430, true)
	var x := b.position.x + MARGIN
	var y := b.position.y
	ui.text_at(x, y + 45, L.t("hud.your_nation_s_fate"), 31, a.BONE, a.head, 0, 382)
	ui.text_at(b.end.x - 280, y + 42, L.t("deal.left") % a.fmt(s.next - s.t),
		20, a.LOW, a.bold, 2, 450)
	ui.btn(Rect2(b.end.x - 253, y + 12, 174, 44), "book",
		L.t("deal.held" if p.choices else "deal.all"), false, 19)
	for j in 3:
		var id: int = p.hand[j]
		var card := Rect2(x + j * (COLUMN + GAP), y + 70, COLUMN, b.size.y - 90)
		_offer(a, p, id, card)


func _offer(a, p: Dictionary, id: int, card: Rect2):
	var k := int(id / 3)
	var route := Deck.path(k)
	var key := "take" + str(id)
	var hover := ui.target(card, key)
	var down: bool = hover and a.pressed and a.pressed_id == key
	var fill := Color("40504a") if down else Color("28454a") if hover else Color("172f37")
	a.draw_rect(ui.box(card), fill)
	var art := Rect2(card.position, Vector2(COLUMN, 164))
	a.draw_texture_rect(Art.card(id, route), ui.box(art), false)
	if hover:
		ui.draw_line(art.position + Vector2(0, 164), art.end, a.GOLD, 6 if down else 3)
	var x := card.position.x + 15
	var y := art.end.y
	var w := COLUMN - 30
	var auto: bool = p.auto == id
	ui.text_at(x, y + 29, L.t(Deck.FAMILIES[k]), 18, COLORS[route], a.bold, 0, w - 119 if auto else w)
	if auto:
		ui.text_at(x + w, y + 29, L.t("hud.auto_pick").strip_edges(), 17, a.LOW, a.bold, 2, 112)
	var n: int = p.cards[id] + 1
	var title := L.t(Deck.CARDS[id]) + ("  ×" + str(n) if n > 1 else "")
	ui.text_at(x, y + 64, title, 26, a.GOLD if hover else a.BONE, a.head, 0, w)
	_description(a, a.game.desc(id, n), Rect2(Vector2(x, y + 76), OFFER_TEXT), a.BONE, 21)
	if a.game.upgrade(a.me, id):
		var level: int = a.game.family(a.me, k) + 1
		var bonus := L.t(Deck.BONUSES[k])
		bonus = L.t("deal.can") + " · " + bonus if level == 1 else bonus + "  ×" + str(level)
		ui.text_at(x, y + 190, bonus, 19, a.GOLD, a.bold, 0, w)
		_description(a, a.game.bonus(k, level), Rect2(Vector2(x, y + 197), OFFER_BONUS), a.MINT)


func _sets(p: Dictionary) -> Array:
	var result := []
	var current := int(p.last / 3) if p.last >= 0 else -1
	for k in Deck.FAMILIES.size():
		if path >= 0 and Deck.path(k) != path:
			continue
		var first: int = 3 * k
		if all_sets or p.cards[first] or p.cards[first + 1] or p.cards[first + 2]:
			if not all_sets and k == current:
				result.push_front(k)
			else:
				result.append(k)
	return result


func collection(a):
	var p: Dictionary = a.game.s.f[a.me]
	var groups := _sets(p)
	var count := maxi(1, ceili(groups.size() / 3.))
	page = clampi(page, 0, count - 1)
	var rows := mini(3, groups.size() - page * 3)
	var b := _window(a, 176 + rows * ROW, false)
	var x := b.position.x + MARGIN
	var y := b.position.y
	ui.text_at(x, y + 44, L.t("deal.title") % Deck.CARDS.size(), 29, a.BONE, a.head, 0, 345)
	_tab(a, Rect2(x + 376, y + 12, 172, 44), "book_held", L.t("deal.held"),
		not all_sets, not p.choices)
	_tab(a, Rect2(x + 564, y + 12, 172, 44), "book_all", L.t("deal.all"), all_sets and path < 0)
	if p.hand:
		ui.btn(Rect2(b.end.x - 253, y + 12, 174, 44), "cards", L.t("hud.back_to_picks"), false, 19)
	var lane := (WIDTH - 2 * MARGIN) / Deck.PATHS.size()
	a.draw_rect(ui.box(Rect2(x, y + 68, WIDTH - 2 * MARGIN, 44)), Color("172f37"))
	for i in Deck.PATHS.size():
		var tab := Rect2(x + i * lane, y + 68, lane, 44)
		_tab(a, tab, "path_" + str(i), L.t(Deck.PATHS[i]), path == i)
	for row in rows:
		_set_row(a, p, groups[page * 3 + row], x, y + 114 + row * ROW)
	var foot := b.end.y - 52
	var hint := L.t("deal.note" if p.choices else "deal.missing")
	ui.text_at(x, foot + 29, hint, 18, a.LOW, a.body, 0, 774 if count > 1 else WIDTH - 2 * MARGIN)
	if count > 1:
		ui.btn(Rect2(x + 796, foot, 104, 42), "book_prev", L.t("deal.prev"), false, 17, page == 0)
		ui.center(x + 950, foot + 28, "%d / %d" % [page + 1, count], 18, a.BONE, a.bold, 88)
		ui.btn(Rect2(x + 1000, foot, 116, 42), "book_next", L.t("deal.next"),
			false, 17, page + 1 == count)


func _tab(a, b: Rect2, key: String, title: String, active: bool, disabled := false):
	var hover := not disabled and ui.target(b, key)
	if hover:
		a.draw_rect(ui.box(b), Color("28454a"))
	if active:
		ui.draw_line(b.end - Vector2(b.size.x, 0), b.end, a.GOLD, 3)
	var color: Color = a.DIM if disabled else a.GOLD if active else a.BONE if hover else a.LOW
	ui.center(b.get_center().x, b.get_center().y + 7, title, 18, color, a.bold, b.size.x - 12)


func _set_row(a, p: Dictionary, k: int, x: float, y: float):
	var level: int = a.game.family(a.me, k)
	var owned := 0
	for j in 3:
		var id := k * 3 + j
		var copies: int = p.cards[id]
		if copies > 0:
			owned += 1
		var card := Rect2(x + j * (COLUMN + GAP), y + 48, COLUMN, ROW - 50)
		_entry(a, card, id, copies, p.pin == id)
	ui.text_at(x + 12, y + 32, L.t(Deck.FAMILIES[k]), 22, COLORS[Deck.path(k)], a.head, 0, 246)
	ui.text_at(x + COLUMN - 12, y + 31, L.t("deal.steps") % owned, 17, a.LOW, a.bold, 2, 86)
	var bonus := L.t(Deck.BONUSES[k]) + ("  ×" + str(level) if level else "")
	var effect: String = bonus + "  ·  " + a.game.bonus(k, maxi(1, level))
	var band := Rect2(Vector2(x + COLUMN + GAP + 12, y + 1), BOOK_BONUS)
	_description(a, effect, band, a.MINT if level else a.LOW, 18, true)


func _entry(a, b: Rect2, id: int, copies: int, pinned: bool):
	var hover := copies > 0 and ui.target(b, "pin" + str(id))
	if copies:
		a.draw_rect(ui.box(b), Color("28454a") if hover else Color("1d383f"))
	else:
		a.draw_rect(ui.box(b), Color("122931"))
	if pinned or hover:
		var pos := b.position + Vector2(b.size.x - 25, 0)
		var flag := PackedVector2Array()
		for offset in [Vector2(-8, 0), Vector2(8, 0), Vector2(8, 22), Vector2(0, 16), Vector2(-8, 22)]:
			flag.append(ui.point(pos + offset))
		a.draw_colored_polygon(flag, a.GOLD if pinned else a.LOW)
	var x := b.position.x + 12
	var y := b.position.y
	var title := L.t(Deck.CARDS[id]) + ("  ×" + str(copies) if copies else "")
	ui.text_at(x, y + 25, title, 20, a.BONE if copies else a.LOW,
		a.bold, 0, COLUMN - (57 if copies else 24))
	var body := Rect2(Vector2(x, y + 32), BOOK_TEXT)
	_description(a, a.game.desc(id, maxi(1, copies)), body, a.BONE if copies else a.LOW)
