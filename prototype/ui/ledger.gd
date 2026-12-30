extends RefCounted
## Fixed widths stop resource icons from chasing changing numbers.
const L = preload("res://i18n/catalog.gd")
const Ages = preload("res://chronicle.gd")
const MATERIALS := ["gold", "food", "wood", "guard"]
const NAMES := ["reserve.gold", "reserve.wheat", "reserve.wood"]
const BRANCHES := ["era.army", "era.power", "era.resist"]
const DETAILS := ["dev.supply", "dev.attack", "dev.defence"]
var bounds := Rect2()
var era_page := 0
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
	var pending := Ages.pending(p)
	var action := L.t("era.action") + (" +%d" % pending if pending else "")
	a.panel(b, a.INK, a.GOLD if hot or pending else a.LINE, 5, false)
	if span >= 131:
		a.icon("era", b.position.x + 24, 46, 30)
		a.text_at(b.position.x + 46, 43, Ages.title(p.era), 17, a.BONE, a.bold, 0, span - 54)
		a.text_at(b.position.x + 46, 62, action + "  %d%%" % floori(100 * Ages.progress(g, f)),
			14, a.GOLD, a.body, 0, span - 54)
	else:
		a.center(b.get_center().x, 51, action, 17, a.GOLD, a.bold, span - 8)
	if hovered and not a.options.compact and not a.builder.active and not a.net.comms.opened and not a.sketching:
		details(a, false)


## Keep the switch and the close button in the same place on both pages.
func _side(a, development: bool) -> Rect2:
	var title := L.t("era.header" if development else "reserve.head")
	var b := dialog.side(a, title, 552., 488.)
	dialog.btn(Rect2(b.end.x - 197, b.position.y + 10, 130, 42),
		"stock" if development else "progress", L.t("reserve.head" if development else "era.action"))
	return b


static func _signed(n: int) -> String:
	return ("+" if n > 0 else "−" if n < 0 else "") + _amount(absi(n))


# Row order is gold, food, wood. The world stores them as food, wood, gold.
const STORES := [2, 0, 1]


static func flow_hint(bill: Dictionary, row: int) -> String:
	var k: int = STORES[row]
	var retained: int = bill.kept[k]
	var gross: int = bill.gross[k]
	var exchange: int = bill.exchange[k]
	var debit: int = bill.hire if k == 0 else 0
	if not debit and not exchange and retained == gross:
		return L.t("dev." + MATERIALS[row])
	var parts := PackedStringArray()
	if retained < gross:
		parts.append(L.t("dev.discount") % [retained, gross])
	else:
		parts.append(L.t("dev.credited") % retained)
	if exchange:
		var barter: bool = bill.barter > 0 and exchange == bill.barter * (2 if k == 0 else -3)
		parts.append(L.t("dev.barter" if barter else "dev.charter_flow") % _signed(exchange))
	if debit:
		parts.append(L.t("dev.debit") % debit)
	return "   ".join(parts)


static func recruits_hint(bill: Dictionary) -> String:
	var parts := PackedStringArray()
	if bill.queued:
		parts.append(L.t("dev.hire_queued") % bill.queued)
	if bill.free:
		parts.append(L.t("dev.hire_free") % bill.free)
	if bill.hire:
		parts.append(L.t("dev.hire_food") % bill.hire)
	return " · ".join(parts)


static func storage_hint(g, f: int, bill: Dictionary) -> String:
	# Name the largest loss, never recommend a second market at the same town.
	var lost: Vector3i = bill.gross - bill.kept
	var row := 0
	for n in [1, 2]:
		if lost[STORES[n]] > lost[STORES[row]]:
			row = n
	if lost[STORES[row]] <= 0:
		return L.t("dev.keep")
	var kind: int = [g.Works.MARKET, g.Works.GRANARY, g.Works.STORE][row]
	var assigned := {}
	for work in g.s.works:
		if work.f == f and work.kind == kind:
			assigned[work.home] = true
	for town in g._network(f).towns:
		if not assigned.has(town):
			return L.t("dev.limit_" + MATERIALS[row])
	return L.t("dev.spend_" + MATERIALS[row])


func details(a, full := true):
	var g = a.game
	var f: int = a.me
	var p: Dictionary = g.s.f[f]
	var funds := [p.gold, p.g, p.w]
	var bill: Dictionary = g.Economy.collect(g, f, true)
	var stocks: Vector3i = g.Economy.capacity(g, f)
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
	dialog.text_at(income, header, L.t("dev.yield"), title_size, a.LOW, a.body, 2, w * .18)
	dialog.text_at(x + w, header, L.t("dev.quick_limit" if brief else "reserve.limit"), title_size, a.LOW, a.body, 2, w * .26)
	for k in 3:
		var y := header + (36 + 61 * k if full else 38 * (k + 1))
		dialog.icon(MATERIALS[k], x + 15, y - 8, 33 if full else 25)
		dialog.text_at(x + 40, y, L.t(NAMES[k]), row_size, a.GOLD if k == 0 else a.BONE, a.bold, 0, w * .28 - 40)
		dialog.text_at(count, y, _amount(funds[k]), row_size, a.BONE, a.bold, 2, w * .23)
		var slot: int = STORES[k]
		var delta: int = bill.net[slot]
		var value_color: Color = a.MINT if delta > 0 else a.RED if delta < 0 else a.LOW
		dialog.text_at(income, y, _signed(delta), row_size, value_color, a.bold, 2, w * .18)
		var limit: int = bill.limits[slot]
		var threshold := str(limit)
		if full and limit != stocks[slot]:
			threshold = "%d→%d" % [stocks[slot], limit]
		dialog.text_at(x + w, y, threshold, row_size, a.GOLD if funds[k] > limit else a.LOW, a.body, 2, w * .26)
		if full:
			dialog.text_at(x + 40, y + 25, flow_hint(bill, k), 18, a.LOW, a.body, 0, w - 40)
	var gain: int = bill.after_units - p.u
	var hire := L.t("dev.full" if bill.full else "dev.low_food")
	var tip := L.t("dev.hire_full" if bill.full else "dev.hire_need")
	if gain:
		hire = L.t("dev.hire") % gain
		tip = recruits_hint(bill)
	var science := L.t("dev.research_surplus") % bill.science if bill.science else L.t("dev.surplus")
	if full:
		_note(a, x, b.position.y + 304, w, "science", science, storage_hint(g, f, bill))
		_note(a, x, b.position.y + 366, w, "army", hire, tip)
		dialog.btn(Rect2(x, b.end.y - 63, w, 48), "home", L.t("reserve.town"), false, 20)
	else:
		var summary := L.t("dev.barter_count") % bill.barter if bill.barter else science
		dialog.text_at(x, b.end.y - 52, summary, 17, a.BONE, a.body, 0, w)
		dialog.text_at(x, b.end.y - 25, hire, 17, a.LOW, a.body, 0, w)


func _note(a, x: float, y: float, width: float, icon: String, title: String, detail: String):
	dialog.icon(icon, x + 15, y + 5, 30)
	dialog.text_at(x + 40, y, title, 19, a.BONE, a.bold, 0, width - 40)
	dialog.text_at(x + 40, y + 28, detail, 18, a.LOW, a.body, 0, width - 40)


func handle(a, key: String) -> bool:
	if a.popup != "progress":
		return false
	var p: Dictionary = a.game.s.f[a.me]
	match key:
		"dev_more":
			era_page = p.charters.size() + 1 if p.has("charters") else p.era + 1
		"dev_back":
			era_page = 0
		"dev_prev":
			era_page = maxi(1, era_page - 1)
		"dev_next":
			era_page = mini(p.era + Ages.NAMES.size(), era_page + 1)
		_:
			return false
	return true


func progress(a):
	var g = a.game
	var p: Dictionary = g.s.f[a.me]
	var b := _side(a, true)
	var x := b.position.x + 20
	var y := b.position.y
	var w := b.size.x - 40.
	var info := Ages.forecast(g, a.me)
	if era_page:
		_timeline(a, p, b, info)
		return
	var duration: String = a.fmt(info.eta)
	if info.eta >= 3600:
		duration = "%d:%s" % [info.eta / 3600, a.fmt(info.eta % 3600)]
	dialog.icon("era", x + 18, y + 86, 36)
	dialog.text_at(x + 46, y + 94, Ages.title(p.era), 24, a.GOLD, a.bold, 0, w - 222)
	dialog.text_at(x + w, y + 92, L.t("dev.research") % [p.tech, Ages.threshold(p.era)],
		18, a.LOW, a.body, 2, 166)
	var next := L.t("dev.upcoming") % [Ages.title(p.era + 1), duration]
	dialog.text_at(x, y + 128, next, 20, a.BONE, a.bold, 0, w)
	dialog.text_at(x, y + 154, _benefit(p.era + 1), 19, a.MINT, a.body, 0, w)
	var waiting := Ages.pending(p)
	var action := L.t("dev.choose") % Ages.title(p.charters.size() + 1) if waiting else L.t("dev.more")
	dialog.btn(Rect2(x, y + 170, w, 46), "dev_more", action, waiting > 0, 20)
	dialog.text_at(x, y + 252, L.t("dev.skills"), 22, a.BONE, a.head, 0, w)
	for j in 3:
		_training(a, Rect2(x, y + 266 + j * 70, w, 64), j)


func _benefit(era: int) -> String:
	var phase := era % Ages.NAMES.size()
	match phase:
		2: return L.t("dev.cover")
		3: return L.t("dev.trade")
		6: return L.t("dev.navy")
	return L.t("era.boon" + str(phase))


func _training(a, row: Rect2, branch: int):
	var p: Dictionary = a.game.s.f[a.me]
	var info := Ages.training(a.game, a.me, branch)
	var x := row.position.x
	var y := row.position.y
	var box := Rect2(row.end.x - 144, y + 6, 144, 53)
	var content := box.position.x - x - 56
	var label := L.t(BRANCHES[branch])
	if p.skills[branch]:
		label += "   " + L.t("era.rank") % p.skills[branch]
	var change := L.t(DETAILS[branch]) % [info.before, info.after]
	if branch == 0 and info.next_recruits > info.recruits:
		change += L.t("dev.recruit_gain")
	dialog.icon(["army", "attack", "defence"][branch], x + 15, y + 29, 32)
	dialog.text_at(x + 42, y + 24, label, 21, a.BONE, a.bold, 0, content)
	dialog.text_at(x + 42, y + 51, change, 19, a.MINT, a.body, 0, content)
	var pending: bool = a.net.training_pending(branch)
	var ready: bool = info.available and info.shortfall == 0 and not pending
	dialog.btn(box, "train_" + str(branch), "", false, 18, not ready)
	if pending:
		dialog.center(box.get_center().x, y + 38, L.t("dev.pending"), 17, a.LOW, a.body, box.size.x - 12)
		return
	var cx := box.get_center().x
	var price := _amount(info.price)
	var price_width := minf(102., price.length() * 15.)
	var center_y := y + (32 if ready else 20)
	dialog.icon("gold", cx - price_width * .5 - 3, center_y, 24)
	dialog.center(cx + 14, center_y + 7, price, 20, a.GOLD, a.bold, price_width)
	if not ready:
		var need := L.t("dev.short") % _amount(info.shortfall) if info.available else L.t("dev.closed")
		dialog.center(cx, y + 50, need, 17, a.LOW, a.body, box.size.x - 12)


func _timeline(a, p: Dictionary, b: Rect2, info: Dictionary):
	var x := b.position.x + 20
	var y := b.position.y
	var w := b.size.x - 40.
	dialog.icon("science", x + 14, y + 73, 28)
	dialog.text_at(x + 35, y + 80, L.t("dev.research") % [p.tech, Ages.threshold(p.era)],
		20, a.BONE, a.bold, 0, w - 232)
	dialog.text_at(x + w, y + 80, L.t("dev.collection") % [info.next_in, info.gain], 19, a.MINT, a.bold, 2, 182)
	var sources := PackedStringArray([L.t("dev.base") % Ages.BASE_RESEARCH])
	for key in ["urban", "academies", "cards", "surplus", "treaties"]:
		if info[key]:
			sources.append(L.t("dev.source_" + key) % info[key])
	dialog.text_at(x, y + 105, "   ".join(sources), 18, a.LOW, a.body, 0, w)
	var academy := 1 + Ages.rank(p, Ages.SITES.find(Ages.W.ACADEMY))
	dialog.text_at(x, y + 129, L.t("dev.academy") % academy, 18, a.BONE, a.body, 0, w)
	if info.target <= a.game.s.who.size() - 2:
		dialog.text_at(x, y + 152, L.t("dev.accelerate") % [info.towns, info.target], 18, a.BONE, a.body, 0, w)
	var last: int = p.era + Ages.NAMES.size()
	dialog.btn(Rect2(x, y + 162, 50, 44), "dev_prev", "‹", false, 27, era_page <= 1)
	dialog.center(x + w * .5, y + 191, Ages.title(era_page), 23, a.GOLD, a.bold, w - 122)
	dialog.btn(Rect2(x + w - 50, y + 162, 50, 44), "dev_next", "›", false, 27, era_page >= last)
	dialog.center(x + w * .5, y + 225, _benefit(era_page), 19, a.MINT, a.body, w)
	var claimed: int = p.charters.size() if p.has("charters") else 0
	var unlocked: bool = p.has("charters") and era_page <= p.era and era_page == claimed + 1
	var state := "dev.pick" if unlocked else "dev.taken" if era_page <= claimed else "dev.future"
	if not p.has("charters"):
		state = "dev.old_host"
	elif era_page <= p.era and era_page > claimed + 1:
		state = "dev.earlier"
	dialog.center(x + w * .5, y + 248, L.t(state), 18, a.BONE, a.bold, w)
	for side in Ages.OPTIONS:
		var option := Ages.charter(era_page, side)
		var picked: bool = era_page <= claimed and p.charters[era_page - 1] == option
		var area := Rect2(x, y + 258 + side * 56, w, 51)
		_charter(a, area, option, side, unlocked, picked)
	dialog.btn(Rect2(x, y + 429, w, 43), "dev_back", L.t("dev.back"), false, 19)


func _charter(a, area: Rect2, id: int, side: int, available: bool, picked: bool):
	var key := "train_" + str(Ages.command(era_page, side))
	var hover := available and dialog.target(area, key)
	var tone: Color = a.GOLD if hover or available else a.MINT if picked else a.LINE
	dialog.panel(area, Color("244441") if hover or picked else Color("1a363c"), tone, 4, false)
	var x := area.position.x + 12
	var y := area.position.y
	var w := area.size.x - 24
	var kind: int = Ages.SITES[id] if id < Ages.SITES.size() else 0
	if kind:
		a.sea.structures.icon(a, kind, dialog.point(Vector2(x + 17, y + 26)), 34 * dialog.scale)
	else:
		const SYMBOLS = [
			"army", "craft", "nomads", "attack", "guard", "trade", "bell", "sea",
			"diplomacy", "craft", "nomads", "science", "banner"
		]
		dialog.icon(SYMBOLS[id - 11], x + 17, y + 26, 30)
	var color: Color = a.MINT if picked else a.BONE if available else a.LOW
	dialog.text_at(x + 43, y + 32, L.t("dev.name" + str(id)), 20, color, a.bold, 0, 168)
	dialog.text_at(x + 221, y + 20, L.t("dev.site" + str(id)), 17, a.LOW, a.body, 0, w - 221)
	dialog.text_at(x + 221, y + 42, L.t("dev.gain" + str(id)), 18, color, a.bold, 0, w - 221)
