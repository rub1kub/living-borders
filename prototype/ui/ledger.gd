extends RefCounted
## Fixed widths stop resource icons from chasing changing numbers.
const L = preload("res://i18n/catalog.gd")
const Ages = preload("res://chronicle.gd")
const MATERIALS := ["gold", "food", "wood", "guard"]
const NAMES := ["reserve.gold", "reserve.wheat", "reserve.wood"]
const BRANCHES := ["era.army", "era.power", "era.resist"]
const DETAILS := ["era.supply", "era.push", "era.protect"]
var bounds := Rect2()
var hovered := false
var dialog = preload("res://ui/dialog_layout.gd").new()

static func compact(n: int) -> String:
	if n < 10000:
		return str(n)
	var divisor: int = 1000000000 if n >= 1000000000 else 1000000 if n >= 1000000 else 1000
	var suffix := "reserve.b" if divisor == 1000000000 else "reserve.m" if divisor == 1000000 else "reserve.k"
	var unit := int(n / divisor)
	var tenth := int(n % divisor * 10 / divisor)
	return (str(unit) + (("." + str(tenth)) if unit < 100 and tenth else "") + L.t(suffix))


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
	hovered = false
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


func details(a, full := true):
	var g = a.game
	var f: int = a.me
	var p: Dictionary = g.s.f[f]
	var funds := [p.gold, p.g, p.w]
	var stocks := g.Economy.capacity(g, f) as Vector3i
	var limits := [stocks.z, stocks.x, stocks.y]
	var flows: Array = [g.gold_income(f)] + g.income(f)
	var b := Rect2(22, 87, 500, 239)
	if full:
		b = dialog.popup(a, L.t("reserve.head"), 655, 388)
	else:
		dialog.fit(a, b.size, .01)
		a.panel(b)
	var x := b.position.x + 25
	var y := b.position.y + (92 if full else 29)
	var w := b.size.x - 50.
	dialog.text_at(x, y, L.t("reserve.next") % [g.INCOME - g.s.t % g.INCOME], 17, a.BONE, a.bold, 0, w*.33)
	for j in 3:
		var title := ["reserve.count", "reserve.flow", "reserve.limit"][j] as String
		dialog.text_at(x+w*(.53+.235*j),y,L.t(title),16,a.LOW,a.body,2,w*.22)
	for k in 3:
		y += 38
		dialog.icon(MATERIALS[k], x+12, y-7, 25)
		dialog.text_at(x+33,y,L.t(NAMES[k]),18,a.GOLD if k == 0 else a.BONE,a.bold,0,w*.31-33)
		dialog.text_at(x+w*.53,y,str(funds[k]),19,a.BONE,a.bold,2,w*.22)
		dialog.text_at(x+w*.765,y,"+"+str(flows[k]),18,a.MINT if flows[k] else a.LOW,a.bold,2,w*.21)
		dialog.text_at(x+w,y,str(limits[k]),18,a.GOLD if funds[k] > limits[k] else a.LOW,a.body,2,w*.21)
	dialog.draw_line(Vector2(x,y+16),Vector2(x+w,y+16),a.LINE)
	dialog.text_at(x,y+44,L.t("reserve.surplus"),17,a.BONE,a.body,0,w)
	dialog.text_at(x,y+71,L.t("reserve.cost"),17,a.LOW,a.body,0,w)
	if full:
		dialog.btn(Rect2(x,y+104,w*.43,48),"home",L.t("reserve.town"),false,18)
		dialog.btn(Rect2(x+w*.45,y+104,w*.55,48),"progress",L.t("era.header"),true,18)


func progress(a):
	var g = a.game
	var p: Dictionary = g.s.f[a.me]
	var b: Rect2 = dialog.popup(a, L.t("era.header"), 768, 534)
	var x := b.position.x + 36
	var y := b.position.y + 102
	var w := b.size.x - 72.
	dialog.icon("era", x + 21, y - 6, 42)
	dialog.text_at(x + 56,y,Ages.title(p.era),24,a.GOLD,a.head,0,262)
	dialog.text_at(x+w,y,L.t("era.science") % [p.tech, Ages.threshold(p.era), Ages.rate(g,a.me)],18,a.BONE,a.bold,2,343)
	a.draw_rect(dialog.box(Rect2(x,y+18,w,5)),Color("385150"))
	a.draw_rect(dialog.box(Rect2(x,y+18,w*Ages.progress(g,a.me),5)),a.GOLD)
	var current: String = L.t("era.boon" + str(p.era % 8)) if p.era else L.t("era.base")
	dialog.text_at(x,y+55,L.t("era.benefit"),17,a.LOW,a.body,0,218)
	dialog.text_at(x+w,y+55,current,18,a.BONE,a.bold,2,457)
	dialog.text_at(x,y+86,L.t("era.next") % Ages.title(p.era+1),17,a.LOW,a.body,0,310)
	dialog.text_at(x+w,y+86,L.t("era.boon"+str((p.era+1)%8)),18,a.MINT,a.bold,2,370)
	for j in 3:
		var row := y+118+j*93
		var price := Ages.cost(p,j)
		var ready: bool = p.gold >= price
		dialog.draw_line(Vector2(x,row),Vector2(x+w,row),Color("344b4d"))
		dialog.icon(["army","attack","defence"][j],x+20,row+46,38)
		var label := L.t(BRANCHES[j])
		if p.skills[j]:
			label += "  " + L.t("era.rank") % p.skills[j]
		dialog.text_at(x+55,row+36,label,21,a.BONE,a.bold,0,443)
		dialog.text_at(x+55,row+65,L.t(DETAILS[j]),17,a.LOW,a.body,0,452)
		var box := Rect2(x+w-172,row+19,172,54)
		dialog.btn(box,"train_"+str(j),"",false,18,not ready)
		var ink: Color = a.BONE if ready else a.LOW
		dialog.text_at(box.position.x+12,row+53,L.t("era.train"),17,ink,a.bold,0,81)
		dialog.icon("gold",box.end.x-65,row+46,23)
		dialog.text_at(box.end.x-12,row+53,str(price),18,a.GOLD if ready else a.LOW,a.bold,2,38)
