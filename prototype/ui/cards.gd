extends RefCounted

const L = preload("res://i18n/catalog.gd")
const Art = preload("res://insignia.gd")
const Deck = preload("res://deck.gd")

# Both pages share their footprint, including when the hand changes mid-press.
const WIDTH := 552.
const HEIGHT := 618.
const MARGIN := 12.
const GAP := 6.
const INNER := WIDTH - 2 * MARGIN
const BASE_TEXT := Vector2(INNER - 244, 86)
const OFFER_TEXT := Vector2(INNER - 206, 60)
const OFFER_BONUS := Vector2(INNER - 24, 62)
const BOOK_TEXT := Vector2(INNER - 154, 61)
const COLORS := [
	Color("a8d6e1"), Color("afd198"), Color("eeb873"), Color("87cecf"),
	Color("f1c982"), Color("ceb1dc"), Color("d5ab92"), Color("e5cb94")
]
var ui := preload("res://ui/dialog_layout.gd").new()
var anchor := Rect2()
var all_sets := false
var page := 0
var path := -1
var comparing := false
# Keep the exact buttons the player saw. A snapshot can replace the hand
# between rendering and input, even when a card reappears in the same slot.
var shown_draft := -1
var shown_hand := []
var revision := 0
var _deal := []
var _draft := -1
var _owned := []
var _connections := {"mask": 0, "links": {}}


func current(p: Dictionary) -> bool:
	return p.hand.size() == 3 and p.draft == shown_draft and p.hand == shown_hand


func begin(p):
	# Compare an offer, return to the hand, then reopen the same spread.
	if p.hand and p.draft == _draft and p.hand == _deal:
		return
	_deal = p.hand.duplicate()
	_draft = p.draft
	page = 0
	path = -1
	comparing = not p.hand.is_empty()
	all_sets = comparing or p.choices == 0


func handle(key: String) -> bool:
	match key:
		"book_held", "book_all", "book_hand":
			comparing = key == "book_hand"
			all_sets = key != "book_held"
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
			comparing = false
			all_sets = true
			page = 0
	return true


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


func _type_size(a, size: int) -> int:
	# A label should still rasterize to 12 pixels at the smallest text setting.
	var ratio: float = a.get_viewport_transform().y.y * ui.scale * a.options.text * .01
	return maxi(size, ceili(11.5 / ratio))


func _paragraph(a, label: String, area: Vector2, size: int) -> Dictionary:
	# Wrap at the final raster size, including the player's text preference.
	var physical: float = a.get_viewport_transform().y.y
	var ratio := physical * ui.scale
	var width := floori(area.x * ratio) - 1
	size = _type_size(a, size)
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
		if px <= 12 and step * lines.size() > area.y:
			step = roundf(px * 1.1) / ratio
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


func _picture(a, id: int, slot: Rect2, caption := "", color := Color.WHITE, pinned := false):
	# Retain the 120 x 54 pixel painting's aspect ratio at every UI scale.
	var art := Rect2(slot.position, Vector2(slot.size.x, slot.size.x * .45))
	art.position.y += (slot.size.y - art.size.y - (26. if caption else 0.)) * .5
	a.draw_texture_rect(Art.card(id, Deck.path(int(id / 3))), ui.box(art), false)
	if caption:
		if pinned:
			var tag := Rect2(art.position.x, art.end.y, art.size.x, 26)
			a.draw_rect(ui.box(tag), Color("483b28"))
		ui.center(art.get_center().x, art.end.y + 19, caption, _type_size(a, 17), color, a.bold, art.size.x - 6)


func _progress(p: Dictionary, k: int) -> String:
	var level := Deck.rank(p.cards, k)
	var owned := 0
	for id in range(k * 3, k * 3 + 3):
		if p.cards[id] > level:
			owned += 1
	return "%d/3 → ×%d" % [owned, level + 1] if level else L.t("deal.steps") % owned


func _bonus(a, k: int, level: int, unlock: bool) -> String:
	var name := L.t(Deck.BONUSES[k])
	var title := L.t("deal.raise") % [name, level] if level else L.t("deal.reward") % name
	if unlock and level == 1:
		title = L.t("deal.unlock") % name
	var bonus: String = a.game.bonus(k, maxi(1, level)) if k < Deck.CLASSIC else Deck.bonus(k, maxi(1, level), _connections.mask)
	return title + " " + bonus


func _refresh(p: Dictionary):
	if _owned != p.cards:
		_owned = p.cards.duplicate()
		_connections = Deck.connections(_owned)


func _pairing(k: int, max_stats := 2) -> String:
	var link: Dictionary = _connections.links.get(Deck.path(k), {})
	if not link:
		return ""
	var parts := PackedStringArray()
	for stat: String in link.stats:
		if parts.size() >= max_stats:
			parts.append(L.t("deck.rest") % (link.stats.size() - max_stats))
			break
		parts.append(Deck._modifier(stat, link.stats[stat]))
	var bonuses := ", ".join(parts) + "."
	if link.sources.size() > 1:
		return L.t("deck.links") % [link.sources.size(), bonuses]
	var source: int = link.sources[0]
	if source < 0:
		return L.t("deck.link_set") % [L.t(Deck.FAMILIES[-source]), bonuses]
	return L.t("deck.link") % [L.t(Deck.CARDS[source]), bonuses]


func _effect(a, id: int, copies: int) -> String:
	if id < Deck.CLASSIC * 3:
		return a.game.desc(id, copies)
	var rule := Deck._rule(id)
	var gift: Dictionary = rule.get("take", {})
	var immediate := ""
	if gift.has("gold") or gift.has("food") or gift.has("wood"):
		var packet := Deck.payout(a.game, a.me, id)
		var parts := PackedStringArray()
		for stat: String in packet.resources:
			parts.append(L.t("deck.gift." + stat) % packet.resources[stat])
		if packet.surplus:
			parts.append(L.t("deck.surplus") % packet.surplus)
		immediate = L.t("deck.instant") % ", ".join(parts)
	return Deck._describe(rule, copies, _connections.mask, immediate)


# Let the hand button keep its hit area. The book and the three choices
# occupy the same rectangle, even when the player's UI scale changes.
func _sheet(a, title: String) -> Rect2:
	var b := ui.fit(a, Vector2(WIDTH, HEIGHT), .73)
	var bottom := anchor.position.y - GAP
	var room: float = bottom - a.ledger.bounds.end.y - GAP
	ui.scale = minf(ui.scale, minf(room / HEIGHT, (a.size.x * .46 - anchor.position.x) / WIDTH))
	var origin := Vector2(anchor.position.x, bottom - HEIGHT * ui.scale)
	b.position += (origin - ui.box(b).position) / ui.scale
	ui.target(b, "block")
	ui.panel(b, Color("10242cfc"), a.LINE, 6)
	ui.text_at(b.position.x + 20, b.position.y + 40, title, 26, a.BONE, a.head, 0, WIDTH - 262)
	ui.btn(Rect2(b.end.x - 57, b.position.y + 10, 44, 42), "close", "×", false, 23)
	return b


func draft(a):
	var p: Dictionary = a.game.s.f[a.me]
	if p.hand.size() != 3:
		return
	if not current(p):
		shown_draft = p.draft
		shown_hand = p.hand.duplicate()
		revision += 1
	_refresh(p)
	# The normal new-hand cue and toasts are hidden while this sheet is open.
	var fresh: bool = p.draft > 1 and a.time - a.draw_time < 3.
	var b := _sheet(a, L.t("deal.open" if fresh else "hud.your_nation_s_fate"))
	ui.btn(Rect2(b.end.x - 232, b.position.y + 10, 164, 42), "book", L.t("deal.library"), false, _type_size(a, 19))
	for j in 3:
		var card := Rect2(b.position.x + MARGIN, b.position.y + 62 + j * 184, INNER, 176)
		_offer(a, p, p.hand[j], card)


func _offer(a, p: Dictionary, id: int, card: Rect2):
	var k := int(id / 3)
	var key := "take" + str(id)
	var hover := ui.target(card, key)
	var down: bool = hover and a.pressed and a.pressed_id == key
	var fill := Color("40504a") if down else Color("28454a") if hover else Color("19343c")
	a.draw_rect(ui.box(card), fill)
	var unlock: bool = a.game.upgrade(a.me, id)
	var link := _pairing(k)
	var banded: bool = unlock or not link.is_empty()
	var automatic: bool = p.auto == id
	var tint: Color = a.RED if a.game.s.next - a.game.s.t <= 7 else a.GOLD
	if automatic:
		# Match the single countdown on the hand button.
		a.draw_rect(ui.box(card.grow(-1.)), tint, false, 1.5 * ui.scale)
	var art := Rect2(card.position + Vector2(12, 0), Vector2(170, 108) if banded else Vector2(208, 176))
	_picture(a, id, art, L.t("hud.auto_pick").strip_edges() if automatic else "", tint)
	var x := art.end.x + 12
	var w := card.end.x - x - 12
	var y := card.position.y + (0 if banded else 15)
	var progress := _progress(p, k)
	var steps := 116 if Deck.rank(p.cards, k) else 68
	ui.text_at(x, y + 22, L.t(Deck.FAMILIES[k]), _type_size(a, 18), COLORS[Deck.path(k)], a.bold, 0, w - steps - 6)
	ui.text_at(x + w, y + 22, progress, _type_size(a, 17), a.LOW, a.bold, 2, steps)
	var n: int = p.cards[id] + 1
	var title := L.t(Deck.CARDS[id]) + ("  ×" + str(n) if n > 1 else "")
	ui.text_at(x, y + (47 if banded else 56), title, 23, a.GOLD if hover else a.BONE, a.bold, 0, w)
	var area := Rect2(Vector2(x, y + (51 if banded else 67)), OFFER_TEXT if banded else BASE_TEXT)
	_description(a, _effect(a, id, n), area, a.BONE, 20)
	if banded:
		var level: int = a.game.family(a.me, k) + 1
		var band := Rect2(card.position + Vector2(12, 111), OFFER_BONUS)
		_description(a, _bonus(a, k, level, true) if unlock else link, band, a.MINT, 18, true)


func _sets(p: Dictionary) -> Array:
	var result := []
	if comparing and p.hand:
		for id in p.hand:
			var k := int(id / 3)
			if k not in result:
				result.append(k)
		return result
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
	_refresh(p)
	if comparing and (_draft != p.draft or _deal != p.hand):
		begin(p)
	var groups := _sets(p)
	var count := groups.size()
	page = clampi(page, 0, maxi(0, count - 1))
	var b := _sheet(a, L.t("deal.library") + " (%d)" % Deck.CARDS.size())
	var x := b.position.x + MARGIN
	var y := b.position.y
	if p.hand:
		ui.btn(Rect2(b.end.x - 232, y + 10, 164, 42), "cards", L.t("hud.back_to_picks"), false, _type_size(a, 19))
		_tab(a, Rect2(x, y + 60, 118, 40), "book_hand", L.t("deck.dealt"), comparing)
		_tab(a, Rect2(x + 122, y + 60, 76, 40), "book_held", L.t("deck.mine"), not all_sets, not p.choices)
		_tab(a, Rect2(x + 202, y + 60, 76, 40), "book_all", L.t("deck.all"), all_sets and path < 0 and not comparing)
	else:
		_tab(a, Rect2(x, y + 60, 123, 40), "book_held", L.t("deal.held"), not all_sets, not p.choices)
		_tab(a, Rect2(x + 127, y + 60, 115, 40), "book_all", L.t("deal.all"), all_sets and path < 0)
	if count > 1:
		var size := _type_size(a, 17)
		var left := 284 if p.hand else 248
		var width := (INNER - left - 84.) * .5
		ui.btn(Rect2(x + left, y + 60, width, 40), "book_prev", L.t("deal.prev"), false, size, page == 0)
		ui.center(x + left + width + 42, y + 87, "%d/%d" % [page + 1, count], size, a.BONE, a.bold, 80)
		ui.btn(Rect2(x + INNER - width, y + 60, width, 40), "book_next", L.t("deal.next"), false, size, page + 1 == count)
	for i in Deck.PATHS.size():
		var tab := Rect2(x + (i % 4) * 133, y + 106 + int(i / 4) * 39, 129, 36)
		_tab(a, tab, "path_" + str(i), L.t(Deck.PATHS[i]), path == i)
	var link := ""
	if groups:
		var k: int = groups[page]
		var finisher := _finisher(a, p, k)
		_family(a, p, k, x, y + 184, finisher)
		link = L.t("deal.finisher") % L.t(Deck.CARDS[finisher]) if finisher >= 0 else _pairing(k, 1)
	var hint := link if link else L.t("deal.repeat" if p.choices else "deal.missing")
	ui.center(b.get_center().x, b.end.y - 15, hint, _type_size(a, 17), a.MINT if link else a.LOW, a.body, INNER - 6)


func _tab(a, b: Rect2, key: String, title: String, active: bool, disabled := false):
	var hover := not disabled and ui.target(b, key)
	var fill := Color("365054") if hover else Color("474333") if active else Color("19333b")
	a.draw_rect(ui.box(b), fill)
	var color: Color = a.DIM if disabled else a.GOLD if active else a.BONE if hover else a.LOW
	ui.center(b.get_center().x, b.get_center().y + 6, title, _type_size(a, 18), color, a.bold, b.size.x - 10)


# Two cards in the hand can share a set, but only one can complete it.
func _finisher(a, p: Dictionary, k: int) -> int:
	if comparing:
		for id in p.hand:
			if int(id / 3) == k and a.game.upgrade(a.me, id):
				return id
	return -1


func _copies(p: Dictionary, id: int) -> int:
	return p.cards[id] + int(comparing and id in p.hand)


func _family(a, p: Dictionary, k: int, x: float, y: float, finisher: int):
	var level: int = a.game.family(a.me, k) + int(finisher >= 0)
	ui.text_at(x + 10, y + 25, L.t(Deck.FAMILIES[k]), 22, COLORS[Deck.path(k)], a.bold, 0, INNER - 162)
	ui.text_at(x + INNER - 10, y + 24, _progress(p, k), _type_size(a, 18), a.LOW, a.bold, 2, 132)
	var band := Rect2(Vector2(x + 12, y + 30), OFFER_BONUS)
	_description(a, _bonus(a, k, level, finisher >= 0), band, a.MINT if level else a.LOW, 18, true)
	for j in 3:
		var id := k * 3 + j
		_entry(a, Rect2(x, y + 98 + j * 101, INNER, 96), id, p, id == finisher)


func _entry(a, b: Rect2, id: int, p: Dictionary, finisher: bool):
	var copies: int = p.cards[id]
	var pinned: bool = p.pin == id
	var hover := copies > 0 and ui.target(b, "pin" + str(id))
	var offered: bool = id in p.hand
	var fill := Color("28454a") if hover else Color("1d383f") if copies else Color("142c34")
	a.draw_rect(ui.box(b), fill)
	var caption := L.t("deck.offered") if offered else ""
	if copies:
		caption = L.t(("deal.unpin" if hover else "deal.pinned") if pinned else "deal.pin")
	_picture(a, id, Rect2(b.position + Vector2(10, 0), Vector2(120, b.size.y)),
		caption, a.GOLD if offered or pinned or hover else a.LOW, pinned)
	var x := b.position.x + 142
	var title := L.t(Deck.CARDS[id]) + ("  ×" + str(copies) if copies else "")
	var preview := _copies(p, id)
	if preview > copies and copies:
		title += " → ×" + str(preview)
	var color: Color = a.MINT if finisher else a.GOLD if offered else a.BONE if copies else a.LOW
	ui.text_at(x, b.position.y + 26, title, 20, color, a.bold, 0, BOOK_TEXT.x)
	var area := Rect2(Vector2(x, b.position.y + 31), BOOK_TEXT)
	_description(a, _effect(a, id, maxi(1, preview)), area, a.BONE if offered or copies else a.LOW, 19)
