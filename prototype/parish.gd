extends RefCounted
## Farms are grown around a central yard. Endpoints are placed once on local dry ground.
const H = preload("res://hearth.gd")
const M = preload("res://basin.gd")
var art = {}
var spots = []
var _offsets: Array[Vector2] = []
var actors = []
var tick = 0.
const DETAILS = [
	"stack",
	"logs",
	"wagon",
	"market",
	"fire",
	"hive",
	"well",
	"hut0",
	"hut1",
	"hut2",
	"hut3",
	"hut0",
	"hut3",
	"hut1"
]
const LAYOUT = [
	[-29, 15],
	[32, -10],
	[23, 15],
	[-13, 19],
	[7, 12],
	[35, 19],
	[-17, 10],
	[-33, -4],
	[29, 5],
	[-24, -18],
	[19, 25],
	[-4, 29],
	[13, -24],
	[-31, 24]
]


func _load_art():
	for s in [
		"hut0",
		"hut1",
		"hut2",
		"hut3",
		"market",
		"fire0",
		"fire1",
		"fire2",
		"logs",
		"wagon",
		"scaff",
		"hive",
		"net",
		"well",
		"stack"
	]:
		art[s] = load("res://art/craft/" + s + ".png")
	for j in 6:
		for k in 2:
			var s = "villager%d_%d" % [j, k]
			art[s] = load("res://art/craft/" + s + ".png")


func setup(sea):
	spots.clear()
	actors.clear()
	if art.is_empty():
		_load_art()
	spots.resize(sea.sites.size())
	if _offsets.is_empty():
		for a in range(-16, 17, 3):
			for b in range(-16, 17, 3):
				_offsets.append(Vector2(a, b))
		_offsets.sort_custom(func(a, b): return a.length_squared() < b.length_squared())


# Place only occupied settlements as they enter the detailed view. Nearby
# candidates come first, so clear terrain usually needs just a few tests.
func _place(sea, i):
	var row = []
	var p = sea.sites[i]
	var big = i in sea.map_data.capitals
	var mirror = 1 if i % 3 == 0 or i % 3 == 1 else -1
	for j in LAYOUT.size():
		var wanted = p + Vector2(LAYOUT[j][0] * mirror, LAYOUT[j][1]) * (1.13 if big else .89)
		var best = wanted
		var grade = INF
		for offset in _offsets:
			if offset.length_squared() >= (grade + .71) * (grade + .71):
				break
			var q = (wanted + offset).round()
			var score = wanted.distance_to(q)
			if score >= grade:
				continue
			if not solid(sea, i, q):
				continue
			if not solid(sea, i, q + Vector2(4, -3)) or not solid(sea, i, q + Vector2(-4, 1)):
				continue
			var delta = q - p
			if abs(delta.x) < (28 if big else 18) and delta.y < 7 and delta.y > -25:
				score += 70.
			if abs(delta.x - (31 if big else 17)) < 11 and absf(delta.y) < 14:
				score += 50.
			for other in row:
				if score >= grade:
					break
				score += (maxf(0., 13. - Vector2(q.x - other.x, (q.y - other.y) * 1.3).length()) * 4.)
			if score < grade:
				grade = score
				best = q
		if grade == INF:
			for l in 15:
				best = best.lerp(p, .16)
				if solid(sea, i, best.round()):
					break
			if not sea.classic and not solid(sea, i, best.round()):
				best = p
		row.append(best.round())
	spots[i] = row


func solid(sea, i, p):
	if not sea.classic:
		return sea.region_at(p) == i
	var q = Vector2i(p - M.BOUNDS[i])
	var img = sea.masks[i]
	if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height():
		return false
	return img.get_pixelv(q).a > .05


func img(sea, key, pt, flip = false, tint = Color.WHITE):
	var tex = art[key]
	var p = (pt - Vector2(floor(tex.get_width() * .5), tex.get_height())).round()
	if flip:
		sea.draw_texture_rect(tex, Rect2(p, Vector2(-tex.get_width(), tex.get_height())), false, tint)
	else:
		sea.draw_texture(tex, p, tint)


func begin(sea):
	actors.clear()
	tick = sea.app.now() if sea.app.running or sea.app.page in ["title", "watch"] else sea.clock


func yard(sea, i, back):
	var v = sea.model.s.villages[i]
	var home = i == sea.model.capital(sea.model.s.who[i])
	if spots[i] == null:
		_place(sea, i)
	var p = sea.sites[i]
	var mark = spots[i]
	var q
	var n = mini(14, (10 if home else 7) + int(v.prosper * .65))
	if back:
		for j in range(n):
			if j in [0, 1, 3, 5, 7, 9, 10, 11, 12, 13]:
				sea.line(p + Vector2(0, 3), mark[j], Color("af814ba3"), 2)
				sea.line(p + Vector2(0, 3), mark[j], Color("e0b363b5"))
		# Ripe, cut, newly growing crops alternate in strips.
		q = mark[0]
		for j in 9 if sea.classic or sea.model.is_crop(i) else 0:
			var pos = q + Vector2(j - 6, 3 - floor(j * .3))
			var gold = fposmod((tick - v.born - v.paused) + j * .7 + i * 2, 15.)
			var height = 0 if gold < 4. else 1 if gold < 8. else 2
			var c = Color("e7b348") if gold > 9. else Color("9bb649")
			sea.line(pos, pos + Vector2(4, 4), Color("876131"))
			if height > 0 and j % 2 == 0:
				for k in 4:
					var foot = pos + Vector2(k, k)
					sea.line(foot, foot + Vector2(0, -height), c)
		var j = sea.model.job_at(i)
		if j and j.kind == 1:
			img(sea, "scaff", p + Vector2(31 if home else 17, 2))
	for j in range(n):
		q = mark[j]
		if (q.y < p.y) != back:
			continue
		var kind = DETAILS[j]
		if j == 4:
			kind = "fire" + str(int(tick * 5 + i) % 3)
		if j == 3 and not home and v.prosper < 1:
			kind = "well"
		if j == 6 and not home and v.prosper < 1:
			continue
		if j >= 7:
			kind = "hut" + str((j + i) % 4)
		if j > 7 and j == n - 1 and v.prosper > 0 and tick - v.last < 8.:
			kind = "scaff"
		if sea.detail < 1.18 and not home and j in [2, 5, 6]:
			continue
		sea.line(q - Vector2(3, 0), q + Vector2(5, 0), Color("1d302988"), 2.)
		img(sea, kind, q)
		if j == 4:
			var spark = fposmod(tick * 1.6 + i, 1.)
			sea.draw_rect(
				Rect2((q + Vector2(sin(spark * 6), -6 - 6 * spark)).round(), Vector2.ONE),
				Color(1., .78, .3, 1. - spark)
			)
		if j >= 7 and j % 2 == 1 and sea.detail > 1.4:
			sea.smoke(q - Vector2(-3, 10))
	if back:
		return
	for h in v.n:
		var role = H.role(v, h)
		var a = H.phase(v, h, tick)
		var source = p + Vector2((h % 3 - 1) * 6, 6)
		if h >= 7 and n > 7:
			source = mark[7 + (h - 7) % (n - 7)] + Vector2(0, 1)
		var destination = mark[role] + Vector2(2 * ((h / 6) % 3 - 1), 3)
		if role == 4:
			destination = mark[4] + Vector2(4 * sin(tick * .91 + h), 3 * cos(tick * 1.04 + h))
		var skin = [0, 5, 5, 1, 2, 0][role]
		var load_skin = [3, 4, 5, 1, 2, 1][role]
		var u = minf(1., a / .32) if a < .57 else clampf(1. - (a - .57) / .37, 0., 1.)
		var active = a < .32 or a >= .57 and a < .94
		var face_left = (destination.x < source.x) != (a > .57)
		if a >= .57:
			skin = load_skin
		var pt = source.lerp(destination, u)
		pt.y += sin(PI * u) * (2.0 + 1.4 * (h % 4))
		if v.alert >= 0:
			var delay = tick - v.alert
			pt = pt.lerp(p + Vector2(0, 4), smoothstep(0., 2., delay))
			if delay > 2. and h > 1:
				continue
			active = delay < 2.
		elif v.safe >= 0 and tick - v.safe < 1.5:
			pt = (p + Vector2(0, 4)).lerp(pt, smoothstep(0., 1.5, tick - v.safe))
		var step = int(tick * 5 + h) % 2 if active else 0
		if active:
			pt.y += step * .7
		elif a < .57:
			pt.y += round(sin(tick * 5 + h) * .8)
		if h >= 5 and sea.detail < 1.3:
			continue
		if not solid(sea, i, pt if sea.classic else pt.round()):
			pt = source if sea.classic or solid(sea, i, source.round()) else p
		actors.append([pt.round(), skin, step, face_left, i, h])


func finish(sea):
	actors.sort_custom(func(a, b): return a[0].y < b[0].y)
	for unit in actors:
		var p = unit[0]
		var chosen = sea.app.citizen == [unit[4], unit[5]]
		if chosen:
			sea.line(p - Vector2(4, -1), p + Vector2(4, 1), Color("ffde74"), 2)
			sea.line(p - Vector2(2, 15), p - Vector2(0, 13), Color("ffdf91"), 2)
			sea.line(p + Vector2(2, -15), p - Vector2(0, 13), Color("ffdf91"), 2)
		else:
			sea.line(p - Vector2(2, 0), p + Vector2(3, 0), Color("253c2f98"), 2)
		img(sea, "villager%d_%d" % [unit[1], unit[2]], p, unit[3])


func nearby(q):
	var best = []
	var dist = 6.
	for unit in actors:
		var d = q.distance_to(unit[0] - Vector2(0, 5))
		if d < dist:
			dist = d
			best = [unit[4], unit[5]]
	return best
