extends RefCounted


## Terms shown from the point of view of the current player.
func draw(app, other):
	var g = app.game
	var s = g.s
	var me = app.me
	var id = g.edge(me, other)
	var p = s.f[me]
	var offer = s.offers.get(id, [])
	var trust = s.relations.get(id, 0)
	var b = app.base_window(g.title(other * 5), 536, 398)
	var x = b.get_center().x
	var y = b.position.y
	var mood = "Дружба" if trust >= 20 else "Вражда" if trust <= -20 else "Нейтралитет"
	if g.peace(me, other):
		mood += "     ·     Мир ещё " + app.fmt(s.truce[id] - s.t)
	app.center(x, y + 84, mood, 18, app.C[other], app.bold)
	app.bar(x, y + 108, 362)
	var left = mini(60, g.OPEN - s.t)
	if offer:
		var incoming = offer[1] == me
		var remaining = offer[2] - s.t
		var details = [
			"Перемирие на %d с" % left,
			"Получить 4 еды за 4 дерева" if incoming else "Отдать 4 еды за 4 дерева",
			"Получить 4 дерева за 4 еды" if incoming else "Отдать 4 дерева за 4 еды",
			"Принять в подарок 3 еды" if incoming else "Подарить 3 еды"
		]
		var message = "Предложение соседа" if incoming else "Ждём ответа"
		app.center(x, y + 158, message + "   ·   " + str(remaining) + " с", 19, app.LOW)
		app.center(x, y + 208, details[offer[3]], 25, app.BONE, app.head, 470)
		if incoming:
			var missing = offer[3] == 1 and p.w < 4 or offer[3] == 2 and p.g < 4
			app.btn(Rect2(x - 215, y + 288, 206, 52), "treaty5", "Отказаться", false, 18)
			app.btn(
				Rect2(x + 9, y + 288, 206, 52),
				"treaty4",
				"Мало запасов" if missing else "Принять",
				not missing,
				18,
				missing
			)
		else:
			app.btn(Rect2(x - 135, y + 288, 270, 52), "treaty5", "Отозвать предложение", false, 18)
		return
	var labels = [
		"Перемирие на %d с" % left, "Дать 4 еды за 4 дерева", "Дать 4 дерева за 4 еды", "Подарить 3 еды"
	]
	if left <= 0:
		labels[0] = "Маяк открыт. Мир недоступен"
	elif g.peace(me, other):
		labels[0] = "Перемирие действует"
	var unavailable = [left <= 0 or g.peace(me, other), p.g < 4, p.w < 4, p.g < 3]
	for k in labels.size():
		app.btn(
			Rect2(x - 201, y + 128 + k * 55, 402, 45), "treaty" + str(k), labels[k], false, 18, unavailable[k]
		)
	app.center(x, y + 372, "Соседу даётся 16 секунд на ответ", 16, app.LOW)
