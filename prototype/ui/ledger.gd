extends RefCounted
## Fixed widths stop resource icons from chasing changing numbers.
const L = preload("res://i18n/catalog.gd")
const Ages = preload("res://chronicle.gd")
const MATERIALS := ["gold", "food", "wood", "guard"]
const NAMES := ["reserve.gold", "reserve.wheat", "reserve.wood"]
const BRANCHES := ["era.army", "era.power", "era.resist"]
const DETAILS := ["dev.supply", "dev.attack", "dev.defence"]
var bounds := Rect2()
var dialog := preload("res://ui/dialog_layout.gd").new()


static func compact(n: int) -> String:
	if n < 10000:
		return str(n)
	var divisor: int = 1000000000 if n >= 1000000000 else 1000000 if n >= 1000000 else 1000
	var suffix := "reserve.b" if divisor == 1000000000 else "reserve.m" if divisor == 1000000 else "reserve.k"
	var unit := int(n / divisor)
	var tenth := int(n % divisor * 10 / divisor)
	return (str(unit) + (("." + str(tenth)) if unit < 100 and tenth else "") + L.t(suffix))


## Group long balances and costs without rounding any digits in the panel.
static func _amount(n: int) -> String:
	var digits := str(n)
	if n >= 10000:
		for pos in range(digits.length() - 3, 0, -3):
			digits = digits.insert(pos, " ")
	return digits


func draw(a, attack: bool):
	var g = a.game
	var f: int = a.me
	var p: Dictionary = g.s.f[f]
	var left_limit: float = a.size.x * .5 - (280. if attack else 209.)
	var scale: float = maxf(.35, a.get_viewport_transform().get_scale().x)
	var width := minf(maxf(436. if a.options.compact else 461., 295. / scale), left_limit)
	var lane := (width - 53.) / 4.
	var values := [compact(p.gold), compact(p.g), compact(p.w), "%s/%s" % [compact(p.u), compact(g.cap(f))]]
	if a.bold.get_string_size(values[3], 0, -1, 10).x > (lane - 45.) * scale:
		values[3] = compact(p.u)
	bounds = Rect2(22, 19, width, 62)
	a.panel(bounds)
	a.target(Rect2(22, 19, 51, 62), "home")
	if f < a.sea.banners.size() and a.sea.banners[f]:
		a.draw_texture_rect(a.sea.banners[f], Rect2(29, 37, 40, 24), false)
		a.draw_rect(Rect2(29, 64, 40, 3), a.C[f])
	else:
		a.icon("banner", 48, 50, 37)
	var hovered := false
	for j in 4:
		var x := 72. + j * lane
		var hot: bool = a.target(Rect2(x, 19, lane, 62), "army" if j == 3 else "stock")
		if hot:
			a.panel(Rect2(x + 1, 23, lane - 3, 54), Color("29413d"), a.LINE, 4, false)
			hovered = j < 3
		elif j:
			a.draw_line(Vector2(x, 35), Vector2(x, 65), Color("40504c"))
		var icon_size := clampf(lane * .31, 22., 43.)
		a.icon(MATERIALS[j], x + icon_size * .5 + 7, 50, icon_size)
		var start := x + icon_size + 12
		var amount_size := maxf(20. if j < 3 else 18., (12. if j < 3 else 11.) / scale)
		a.text_at(start, 50 + amount_size * .34, values[j], amount_size,
			a.GOLD if j == 0 else a.BONE, a.bold, 0, x + lane - 6 - start)
	if a.page != "" or a.popup != "":
		return
	var clock_x: float = a.size.x - (166 if a.net.mode else 282) - 23.
	var space: float = clock_x - a.size.x / 2. - (273. if attack else 197.)
	var span := clampf(space, 72., 122. if a.options.compact else 223.)
	var b := Rect2(clock_x - span - 9, 19, span, 54)
	var hot: bool = a.target(b, "progress")
	a.panel(b, a.INK, a.GOLD if hot else a.LINE, 5, false)
	if span >= 131:
		a.icon("era", b.position.x + 24, 46, 30)
		a.text_at(b.position.x + 46, 43, Ages.title(p.era), 17, a.BONE, a.bold, 0, span - 54)
		a.text_at(b.position.x + 46, 62, L.t("era.action") + "  %d%%" % floori(100 * Ages.progress(g, f)),
			14, a.GOLD, a.body, 0, span - 54)
	else:
		a.center(b.get_center().x, 51, L.t("era.action"), 17, a.GOLD, a.bold, span - 8)
	if hovered and not a.options.compact and not a.builder.active and not a.net.comms.opened and not a.sketching:
		details(a, false)


## Keep the switch and the close button in the same place on both pages.
func _side(a, development: bool) -> Rect2:
	var title := L.t("era.header" if development else "reserve.head")
	var b := dialog.side(a, title, 552., 600.)
	dialog.btn(Rect2(b.end.x - 197, b.position.y + 10, 130, 42),
		"stock" if development else "progress", L.t("reserve.head" if development else "era.action"))
	return b


func details(a, full := true):
	var g = a.game
	var f: int = a.me
	var p: Dictionary = g.s.f[f]
	var funds := [p.gold, p.g, p.w]
	var stocks := g.Economy.capacity(g, f) as Vector3i
	var limits := [stocks.z, stocks.x, stocks.y]
	var flows: Array = [g.gold_income(f)] + g.income(f)
	var b: Rect2
	var brief: bool = not full and a.get_viewport_transform().x.x < .6
	if full:
		b = _side(a, false)
	else:
		# The hover preview shares the space below the HUD with notifications.
		var top := 125 if a.notice != "" and a.time < a.until else 87
		b = Rect2(22, top, 500, 239)
		dialog.fit(a, b.size, .01)
		a.panel(b)
	var x := b.position.x + 20
	var header := b.position.y + (88 if full else 29)
	var w := b.size.x - 40.
	var title_size := 18 if full else 16
	var row_size := 22 if full else 18
	var count := x + w * .52
	var income := x + w * .72
	var timer := L.t("dev.quick_next" if brief else "reserve.next") % [g.INCOME - g.s.t % g.INCOME]
	dialog.text_at(x, header, timer, title_size, a.BONE, a.bold, 0, w * .30)
	dialog.text_at(count, header, L.t("reserve.head" if brief else "reserve.count"), title_size, a.LOW, a.body, 2, w * .21)
	dialog.text_at(income, header, L.t("dev.yield") % g.INCOME, title_size, a.LOW, a.body, 2, w * .18)
	dialog.text_at(x + w, header, L.t("dev.quick_limit" if brief else "reserve.limit"), title_size, a.LOW, a.body, 2, w * .26)
	for k in 3:
		var y := header + (46 + 79 * k if full else 38 * (k + 1))
		dialog.icon(MATERIALS[k], x + 15, y - 8, 33 if full else 25)
		dialog.text_at(x + 40, y, L.t(NAMES[k]), row_size, a.GOLD if k == 0 else a.BONE, a.bold, 0, w * .28 - 40)
		dialog.text_at(count, y, _amount(funds[k]), row_size, a.BONE, a.bold, 2, w * .23)
		dialog.text_at(income, y, "+" + str(flows[k]), row_size, a.MINT if flows[k] else a.LOW, a.bold, 2, w * .18)
		dialog.text_at(x + w, y, str(limits[k]), row_size, a.GOLD if funds[k] > limits[k] else a.LOW, a.body, 2, w * .26)
		if full:
			var hint := "dev.limit_" if funds[k] > limits[k] else "dev."
			dialog.text_at(x + 40, y + 29, L.t(hint + MATERIALS[k]), 19, a.LOW, a.body, 0, w - 40)
	if full:
		_note(a, x, b.position.y + 376, w, "science", "dev.surplus", "dev.keep")
		_note(a, x, b.position.y + 452, w, "army", "dev.hire", "dev.hire_need")
		dialog.btn(Rect2(x, b.end.y - 74, w, 54), "home", L.t("reserve.town"), false, 20)
	else:
		dialog.text_at(x, b.end.y - 52, L.t("dev.quick_surplus" if brief else "reserve.surplus"), 17, a.BONE, a.body, 0, w)
		dialog.text_at(x, b.end.y - 25, L.t("dev.quick_hire" if brief else "reserve.cost"), 17, a.LOW, a.body, 0, w)


func _note(a, x: float, y: float, width: float, icon: String, title: String, detail: String):
	dialog.icon(icon, x + 15, y - 6, 32)
	dialog.text_at(x + 40, y, L.t(title), 19, a.BONE, a.body, 0, width - 40)
	dialog.text_at(x + 40, y + 28, L.t(detail), 18, a.LOW, a.body, 0, width - 40)


func progress(a):
	var g = a.game
	var p: Dictionary = g.s.f[a.me]
	var b := _side(a, true)
	var x := b.position.x + 20
	var y := b.position.y
	var w := b.size.x - 40.
	var info := Ages.forecast(g, a.me)
	var duration: String = a.fmt(info.eta)
	if info.eta >= 3600:
		duration = "%d:%s" % [info.eta / 3600, a.fmt(info.eta % 3600)]
	var col := w * .5 - 8
	var next := x + w - col
	dialog.text_at(x, y + 76, L.t("dev.now"), 18, a.LOW, a.body, 0, col)
	dialog.icon("era", next + 10, y + 69, 23)
	dialog.text_at(next + 28, y + 76, L.t("dev.eta") % duration, 18, a.LOW, a.body, 0, col - 28)
	for i in 2:
		var era: int = p.era + i
		var left := x if i == 0 else next
		var benefit := _benefit(era) if era else L.t("dev.first")
		dialog.text_at(left, y + 103, Ages.title(era), 22, a.GOLD if i == 0 else a.BONE, a.bold, 0, col)
		dialog.text_at(left, y + 128, benefit, 18, a.BONE if i == 0 else a.MINT, a.body, 0, col)
	dialog.text_at(x, y + 164, L.t("dev.research") % [p.tech, Ages.threshold(p.era)], 20, a.BONE, a.bold, 0, 201)
	dialog.text_at(x + 212, y + 164, L.t("dev.steady") % [info.steady, g.INCOME], 18, a.BONE, a.body, 0, 154)
	dialog.text_at(x + w, y + 164, L.t("dev.collection") % [info.next_in, info.gain], 18, a.MINT, a.bold, 2, 139)
	a.draw_rect(dialog.box(Rect2(x, y + 174, w, 6)), Color("385150"))
	a.draw_rect(dialog.box(Rect2(x, y + 174, w * Ages.progress(g, a.me), 6)), a.GOLD)
	var sources := PackedStringArray([L.t("dev.base") % Ages.BASE_RESEARCH])
	for key in ["urban", "academies", "cards"]:
		if info[key]:
			sources.append(L.t("dev." + key) % info[key])
	dialog.text_at(x, y + 204, "    ".join(sources), 18, a.BONE, a.body, 0, w)
	if info.surplus or not info.cards:
		var extra := L.t("dev.surplus_gain") % info.surplus if info.surplus else L.t("dev.other")
		dialog.text_at(x, y + 227, extra, 18, a.MINT if info.surplus else a.LOW, a.body, 0, w)
	dialog.text_at(x, y + 250, L.t("dev.academy"), 18, a.LOW, a.body, 0, w)
	# Leave out a town goal that cannot fit on a small map. The capital
	# and the Beacon cannot count as additional linked towns.
	if info.target <= g.s.who.size() - 2:
		dialog.text_at(x, y + 273, L.t("dev.accelerate") % [info.towns, info.target], 18, a.LOW, a.body, 0, w)
	dialog.text_at(x, y + 308, L.t("dev.skills"), 23, a.BONE, a.head, 0, w - 170)
	dialog.text_at(x + w - 35, y + 308, _amount(p.gold), 21, a.GOLD, a.bold, 2, 130)
	dialog.icon("gold", x + w - 14, y + 301, 28)
	for j in 3:
		_training(a, Rect2(x, y + 319 + j * 91, w, 91), j)


func _benefit(era: int) -> String:
	var phase := era % Ages.NAMES.size()
	match phase:
		2: return L.t("dev.cover")
		3: return L.t("dev.trade")
		6: return L.t("dev.navy")
	return L.t("era.boon" + str(phase))


func _training(a, row: Rect2, branch: int):
	var g = a.game
	var p: Dictionary = g.s.f[a.me]
	var info := Ages.training(g, a.me, branch)
	var level: int = p.skills[branch]
	var x := row.position.x
	var y := row.position.y
	var detail := ""
	match branch:
		0:
			if info.next_recruits > info.recruits:
				detail = L.t("dev.recruits") % [info.recruits, info.next_recruits]
			else:
				detail = L.t("dev.recruit_rank") % (level + 2)
		1:
			detail = L.t("dev.march")
		2:
			detail = L.t("dev.defended")
	var change := L.t(DETAILS[branch]) % [info.before, info.after]
	var box := Rect2(row.end.x - 151, y + 9, 151, 72)
	var content := box.position.x - x - 52
	dialog.icon(["army", "attack", "defence"][branch], x + 15, y + 20, 32)
	dialog.text_at(x + 40, y + 27, L.t(BRANCHES[branch]), 21, a.BONE, a.bold, 0, 140)
	dialog.text_at(x + 189, y + 27, L.t("era.rank") % level, 18, a.LOW, a.body, 0, content - 149)
	dialog.text_at(x + 40, y + 52, change, 19, a.MINT, a.bold, 0, content)
	dialog.text_at(x + 40, y + 76, detail, 18, a.BONE, a.body, 0, content)
	var ready: bool = info.available and info.shortfall == 0
	dialog.btn(box, "train_" + str(branch), "", false, 18, not ready)
	var cx := box.get_center().x
	var price := _amount(info.price)
	var price_width := minf(102., price.length() * 15.)
	dialog.icon("gold", cx - price_width * .5 - 3, y + 31, 25)
	dialog.center(cx + 14, y + 38, price, 21, a.GOLD, a.bold, price_width)
	var action := L.t("era.train")
	if not ready:
		action = L.t("dev.short") % _amount(info.shortfall) if info.available else L.t("dev.closed")
	dialog.center(cx, y + 64, action, 19 if ready else 17, a.BONE if ready else a.LOW,
		a.bold if ready else a.body, box.size.x - 12)
