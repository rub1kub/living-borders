extends RefCounted
const L = preload("res://i18n/catalog.gd")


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
	var mood = (
		L.t("diplomacy.friendly")
		if trust >= 20
		else L.t("diplomacy.hostile") if trust <= -20 else L.t("diplomacy.neutral")
	)
	if g.peace(me, other):
		mood += L.t("diplomacy.truce_ends_in") + app.fmt(s.truce[id] - s.t)
	app.center(x, y + 84, mood, 18, app.C[other], app.bold)
	app.bar(x, y + 108, 362)
	var left = mini(60, g.OPEN - s.t)
	if offer:
		var incoming = offer[1] == me
		var remaining = offer[2] - s.t
		var details = [
			L.t("diplomacy.truce_for_s") % left,
			L.t("diplomacy.get_4_food_for_4_wood") if incoming else L.t("diplomacy.give_4_food_for_4_wood"),
			L.t("diplomacy.get_4_wood_for_4_food") if incoming else L.t("diplomacy.give_4_wood_for_4_food"),
			L.t("diplomacy.receive_3_food_as_a_gift") if incoming else L.t("diplomacy.gift_3_food")
		]
		var message = L.t("diplomacy.incoming_offer") if incoming else L.t("diplomacy.awaiting_reply")
		app.center(x, y + 158, message + "   ·   " + str(remaining) + L.t("hud.s"), 19, app.LOW)
		app.center(x, y + 208, details[offer[3]], 25, app.BONE, app.head, 470)
		if incoming:
			var missing = offer[3] == 1 and p.w < 4 or offer[3] == 2 and p.g < 4
			app.btn(Rect2(x - 215, y + 288, 206, 52), "treaty5", L.t("diplomacy.decline"), false, 18)
			app.btn(
				Rect2(x + 9, y + 288, 206, 52),
				"treaty4",
				L.t("diplomacy.low_on_supplies") if missing else L.t("diplomacy.accept"),
				not missing,
				18,
				missing
			)
		else:
			app.btn(Rect2(x - 135, y + 288, 270, 52), "treaty5", L.t("diplomacy.withdraw_offer"), false, 18)
		return
	var labels = [
		L.t("diplomacy.truce_for_s") % left,
		L.t("diplomacy.give_4_food_for_4_wood_2"),
		L.t("diplomacy.give_4_wood_for_4_food_2"),
		L.t("diplomacy.gift_3_food")
	]
	if left <= 0:
		labels[0] = L.t("diplomacy.beacon_open_no_more_truces")
	elif g.peace(me, other):
		labels[0] = L.t("diplomacy.truce_in_effect")
	var unavailable = [left <= 0 or g.peace(me, other), p.g < 4, p.w < 4, p.g < 3]
	for k in labels.size():
		app.btn(
			Rect2(x - 201, y + 128 + k * 55, 402, 45), "treaty" + str(k), labels[k], false, 18, unavailable[k]
		)
	app.center(x, y + 372, L.t("diplomacy.your_neighbor_has_16_seconds_to"), 16, app.LOW)
