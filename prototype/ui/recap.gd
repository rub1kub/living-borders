extends RefCounted
## Secondary page of the result panel. Touch any column of the chart to read
## the actual sample at that time. Event paging never touches the simulation.
const L = preload("res://i18n/catalog.gd")
const History = preload("res://recap.gd")
const TITLES := ["reserve.gold","reserve.wheat","reserve.wood","recap.units","recap.towns","hud.cards"]
const ICONS := ["gold", "food", "wood", "guard", "banner", "cards"]
const COLORS := ["ffcd66","cee289","e6ad83","8dd9d4","adcafa","d2b7eb"]
const KEYS := ["","recap.pick","recap.take","recap.hold","recap.lost","recap.stopped","recap.signal","recap.signal_lost","recap.settle"]
const ROWS := 4
var open := false
var page := 0
var metric := 4
var sample := 0
var data: RefCounted
var chart := Rect2()
var failed := false


func show(source):
	data = source
	open = true
	sample = source.samples.size() - 1
	page = 0
	metric = 4
	failed = false


func handle(key: String, pos: Vector2):
	if key == "esc":
		open = false
	elif key == "recap_save":
		failed = not data.save_local()
	elif key == "recap_prev":
		page = maxi(0, page - 1)
	elif key == "recap_next":
		page = mini(page + 1, maxi(0, data.events.size() - 1) / ROWS)
	elif key.begins_with("metric_"):
		metric = clampi(int(key.trim_prefix("metric_")), 1, TITLES.size())
	elif key == "recap_chart":
		var at: float = clampf((pos.x - chart.position.x) / chart.size.x, 0., 1.) * (data.samples[-1][0] - data.samples[0][0]) + data.samples[0][0]
		sample = 0
		for i in data.samples.size():
			if absf(data.samples[i][0] - at) < absf(data.samples[sample][0] - at):
				sample = i


func _describe(g, e: Array) -> String:
	var i: int = e[2]
	match e[1]:
		History.ERA:
			return L.t("era.reached") % g.Chronicle.title(i)
		History.CARD:
			return L.t("recap.pick") % L.t(g.CARDS[i])
		History.SIGNAL, History.SIGNAL_LOST:
			return L.t(KEYS[e[1]])
		History.FOUNDED:
			return L.t("recap.settle") % i
	return L.t(KEYS[e[1]]) % [g.title(i), e[3], e[4]]


func draw(a):
	var scale := clampf(.74 / maxf(.3, a.get_viewport_transform().y.y), 1.,
		minf((a.size.x - 36.) / 904., (a.size.y - 28.) / 652.))
	var frame := Rect2((a.size - Vector2(904,652)*scale)*.5, Vector2(904,652)*scale)
	var x := frame.position.x + 32. * scale
	var y := frame.position.y
	var w := frame.size.x - 64. * scale
	a.draw_rect(Rect2(Vector2.ZERO, a.size), Color("05141bb0"))
	a.panel(frame, Color("10252eff"), a.LINE, 12)
	a.target(frame, "block")
	a.text_at(x, y + 56*scale, L.t("recap.title"), 34*scale, a.BONE, a.head, 0, w * .56)
	a.btn(Rect2(x + w - 148*scale, y + 23*scale, 148*scale, 45*scale), "esc", L.t("menu.back"), false, 19*scale)
	var record: Array = data.samples[sample]
	var gap := 6. * scale
	for i in TITLES.size():
		var box := Rect2(x + i*(w+gap)/6, y + 90*scale, (w-5*gap)/6, 78*scale)
		var over: bool = a.target(box, "metric_%d" % (i+1))
		var accent := Color(COLORS[i])
		a.panel(box, Color("243c41") if over or i+1 == metric else a.DARK, accent if i+1 == metric else a.LINE, 5, false)
		a.center(box.get_center().x, box.position.y+26*scale, L.t(TITLES[i]), 16*scale, a.LOW, a.body, box.size.x - 8*scale)
		a.icon(ICONS[i],box.position.x + 24*scale,box.position.y + 53*scale,25*scale)
		a.center(box.get_center().x + 13*scale, box.position.y+61*scale, str(record[i+1]), 21*scale,
			accent if i+1 == metric else a.BONE, a.bold, box.size.x-50*scale)
	var level := 1
	for s in data.samples:
		level = maxi(level, s[metric])
	var start_time: int = data.samples[0][0]
	var duration := maxi(1, data.samples[-1][0] - start_time)
	var color := Color(COLORS[metric-1])
	chart = Rect2(x, y + 216*scale, w, 110*scale)
	a.target(chart.grow(8*scale),"recap_chart")
	var points := PackedVector2Array()
	for s in data.samples:
		points.append(Vector2(x+w*(s[0]-start_time)/duration, chart.end.y-chart.size.y*s[metric]/level))
	for ratio in [0., .5, 1.]:
		var start := chart.position + Vector2(0, ratio * chart.size.y)
		a.draw_line(start, start+Vector2(w,0), Color("30434a"), scale)
	if points.size() > 1:
		a.draw_polyline(points, color, 3. * scale, true)
	var ptr: Vector2 = points[sample]
	a.draw_line(Vector2(ptr.x,chart.position.y),Vector2(ptr.x,chart.end.y), Color(color,.6), 1.5*scale)
	a.draw_circle(ptr, 5.5*scale, color)
	a.text_at(x, y+201*scale, L.t("recap.peak") % [L.t(TITLES[metric-1]), level], 17*scale, color, a.bold, 0, w*.46)
	a.text_at(x+w, y+201*scale, _time_and_era(a, record), 17*scale, a.BONE, a.bold, 2, w*.5)
	a.text_at(x, y+355*scale, a.fmt(data.samples[0][0]), 16*scale, a.LOW, a.body)
	a.center(frame.get_center().x, y+355*scale, L.t("recap.chart"), 16*scale, a.LOW, a.body, w*.70)
	a.text_at(x+w, y+355*scale, a.fmt(data.samples[-1][0]), 16*scale, a.LOW, a.body, 2)
	for j in ROWS:
		var index := page * ROWS + j
		if index >= data.events.size():
			break
		var e: Array = data.events[index]
		var ry := y + (408+41*j)*scale
		a.text_at(x,ry,a.fmt(e[0]),18*scale,a.GOLD,a.bold)
		var ink: Color = a.RED if e[1] in [History.LOST, History.SIGNAL_LOST] else a.BONE
		a.text_at(x+87*scale,ry,_describe(a.game,e),19*scale,ink,a.body,0,w-89*scale)
	if not data.events:
		a.center(frame.get_center().x,y+472*scale,L.t("recap.none"),20*scale,a.LOW,a.body,w)
	var total := maxi(1, ceili(data.events.size()/float(ROWS)))
	if total > 1:
		a.btn(Rect2(x,y+569*scale,60*scale,48*scale),"recap_prev","‹",false,26*scale,page==0)
		a.center(x+121*scale,y+600*scale,"%d / %d" % [page+1,total],18*scale,a.BONE,a.bold)
		a.btn(Rect2(x+182*scale,y+569*scale,60*scale,48*scale),"recap_next","›",false,26*scale,page+1==total)
	var message := "recap.saved" if data.saved else "recap.failed" if failed else "recap.local"
	a.text_at(x+w-217*scale,y+600*scale,L.t(message),15*scale,a.LOW,a.body,2,350*scale)
	a.btn(Rect2(x+w-200*scale,y+569*scale,200*scale,48*scale),"recap_save",
		L.t("recap.kept" if data.saved else "recap.keep"),false,18*scale,data.saved)


func _time_and_era(a, record: Array) -> String:
	return a.fmt(record[0]) + "    " + a.game.Chronicle.title(record[7])
