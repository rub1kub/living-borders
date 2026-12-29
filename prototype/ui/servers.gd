extends RefCounted
## The directory owns the connection. Only the first visible row lives here.
const L = preload("res://i18n/catalog.gd")
const Rules = preload("res://match_rules.gd")
const ROWS := 5
const ROW_HEIGHT := 76
const RULE := Color("394e4c")
var offset: int = 0


func page_by(step: int):
	offset = maxi(0, offset + step * ROWS)


func _map_title(kind: String) -> String:
	if kind == "custom":
		return L.t("servers.custom")
	return L.t("atlas.continents" if kind == "random" else "atlas." + kind)


func _code(value: String) -> String:
	return value.left(4) + "-" + value.right(4)


# Keep user-supplied titles at the row's font size, even on a narrow display.
func _fit(app, value: String, face: Font, size: int, width: float) -> String:
	var scale: float = app.get_viewport_transform().y.y
	var pixels := maxi(10, app.font_pixels(size, scale))
	var limit := floori(width * scale)
	var text := value.replace("\n", " ").replace("\r", " ").strip_edges()
	if face.get_string_size(text, 0, -1, pixels).x <= limit:
		return text
	var lo := 0
	var hi := text.length()
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if face.get_string_size(text.left(mid) + "…", 0, -1, pixels).x <= limit:
			lo = mid
		else:
			hi = mid
	return text.left(lo) + "…"


func draw(app):
	var directory = app.directory
	var count: int = directory.rooms.size()
	var pages := ceili(count / float(ROWS))
	# An automatic refresh may remove every room on the last page.
	offset = clampi(offset, 0, maxi(0, pages - 1) * ROWS)
	var width := clampf(564. / app.get_viewport_transform().x.x, 1024., 1280.)
	var p: Vector2 = app.menu._frame(width, 622, L.t("servers.title"))
	var x := p.x - width * .5 + 32
	var end := p.x + width * .5 - 32
	var y := p.y
	if pages > 1:
		app.btn(Rect2(x, y + 24, 52, 48), "server_prev", "‹", false, 28, offset == 0)
		var counter := "%d / %d" % [1 + floori(offset / float(ROWS)), pages]
		app.center(x + 105, y + 55, counter, 19, app.BONE, app.bold, 94)
		app.btn(Rect2(x + 158, y + 24, 52, 48), "server_next", "›", false, 28, offset + ROWS >= count)
	app.btn(Rect2(end - 178, y + 24, 178, 48), "server_refresh", L.t("servers.refresh"),
		false, 18, directory.busy or not directory.configured)
	if count:
		_list(app, Rect2(x, y + 138, end - x, ROW_HEIGHT * ROWS))
	else:
		_empty(app, p.x, y + 280, width - 108)
	app.draw_line(Vector2(x, y + 522), Vector2(end, y + 522), app.LINE)
	app.btn(Rect2(x, y + 541, 170, 52), "esc", L.t("menu.back"))
	var direct := L.t("servers.direct" if directory.configured else "menu.join_by_ip")
	app.btn(Rect2(end - 545, y + 541, 285, 52), "join_page", direct)
	app.btn(Rect2(end - 245, y + 541, 245, 52), "server_create", L.t("servers.create"), true, 20)


func _empty(app, x: float, y: float, width: float):
	var directory = app.directory
	var label: String = directory.status
	var hint := ""
	if directory.busy:
		if not label:
			label = L.t("network.connecting")
	elif not directory.configured or (not directory.connected and not label):
		label = L.t("servers.offline")
		hint = L.t("servers.lan_hint")
	elif not label:
		label = L.t("servers.empty")
	app.menu._emblem(x, y - 21)
	app.center(x, y + 68, label, 26, app.BONE, app.head, width)
	if directory.busy:
		_progress(app, x, y + 106)
	elif hint:
		app.center(x, y + 108, hint, 19, app.LOW, app.body, width)


func _list(app, area: Rect2):
	var directory = app.directory
	var x := area.position.x
	var w := area.size.x
	var y := area.position.y
	var map_x := x + roundf(w * .263)
	var mode_x := x + roundf(w * .501)
	var seats_x := x + roundf(w * .76)
	var name_w := map_x - x - 32
	var map_w := mode_x - map_x - 14
	var mode_w := seats_x - mode_x - 70
	app.text_at(x + 15, y - 14, L.t("servers.host"), 17, app.GOLD, app.bold, 0, name_w)
	app.text_at(map_x, y - 14, L.t("atlas.map"), 17, app.GOLD, app.bold, 0, map_w)
	app.text_at(mode_x, y - 14, L.t("teams.format"), 17, app.GOLD, app.bold, 0, mode_w)
	app.center(seats_x, y - 14, L.t("chat.players"), 17, app.GOLD, app.bold, 115)
	for i in range(offset, mini(offset + ROWS, directory.rooms.size())):
		var room: Dictionary = directory.rooms[i]
		var full: bool = room.players >= room.limit
		var row := Rect2(x, y, w, ROW_HEIGHT)
		if (i - offset) % 2 == 0:
			app.draw_rect(row, Color("182f36"))
		app.draw_line(row.position, Vector2(row.end.x, y), RULE)
		var host: String = room.name if room.name else L.t("room.player")
		host = _fit(app, host, app.bold, 20, name_w)
		app.text_at(x + 15, y + 31, host, 20, app.BONE, app.bold, 0, name_w)
		app.text_at(x + 15, y + 58, _code(room.code), 17, app.LOW, app.body, 0, name_w)
		app.text_at(map_x, y + 31, _map_title(room.map), 19, app.BONE, app.bold, 0, map_w)
		app.text_at(map_x, y + 58, L.t(Rules.NAMES[room.scale]), 17, app.LOW, app.body, 0, map_w)
		var mode := L.t(app.room.MODES[room.team])
		var goal := L.t("hud.beacon" if room.beacon else "room.capitals")
		app.text_at(mode_x, y + 31, mode, 19, app.BONE, app.bold, 0, mode_w)
		app.text_at(mode_x, y + 58, goal, 17, app.LOW, app.body, 0, mode_w)
		var seats := "%d / %d" % [room.players, room.limit]
		var bots := L.t("room.bots") + "  " + str(room.bots)
		app.center(seats_x, y + 31, seats, 20, app.LOW if full else app.MINT, app.bold, 112)
		app.center(seats_x, y + 58, bots, 17, app.LOW, app.body, 112)
		var button := Rect2(row.end.x - 146, y + 14, 132, 48)
		if full:
			app.center(button.get_center().x, y + 45, L.t("servers.full"), 18, app.LOW, app.bold, 130)
		else:
			app.btn(button, "server_join_" + room.code, L.t("servers.join"), false, 19)
		y += ROW_HEIGHT


func _progress(app, x: float, y: float):
	for i in 5:
		app.diamond(Vector2(x + (i - 2) * 18, y), 4, app.GOLD if i == int(app.time * 4) % 5 else app.LINE)


func draw_lobby(app):
	var net = app.net
	var directory = app.directory
	var host: bool = net.mode == net.HOST
	var ready: bool = net.player_limit > 0 and net.humans == net.player_limit
	var online: bool = directory.online or not directory.code.is_empty()
	var role := L.t("servers.host" if host else "room.player")
	if not host and net.player_limit > 0:
		role += " %d" % (app.me + 1)
	if not online:
		role += "   ·   " + L.t("servers.lan")
	elif host:
		role += "   ·   " + L.t("servers.public" if directory.public_room else "servers.private")
	var p: Vector2 = app.menu._frame(742, 552, L.t("menu.lobby"), role)
	var x := p.x
	var y := p.y
	var address: String = net.local_ip if not online else ""
	if not directory.code.is_empty():
		address = _code(directory.code)
	app.panel(Rect2(x - 327, y + 146, 654, 78), app.DARK, RULE, 5, false)
	app.text_at(x - 302, y + 192, "ID" if online else "IP", 20, app.LOW, app.bold, 0, 36)
	app.text_at(x - 258, y + 196, address if address else "—", 32, app.GOLD, app.bold, 0, 348)
	var invite := L.t("servers.copied" if directory.copied else "servers.invite")
	var blocked: bool = address.is_empty() or net.preparing
	app.btn(Rect2(x + 108, y + 159, 205, 52), "invite", invite,
		not blocked and not (ready and host), 20, blocked)
	if net.player_limit <= 0:
		app.center(x, y + 335, net.status, 21, app.BONE, app.bold, 642)
		_progress(app, x, y + 375)
		app.btn(Rect2(x - 158, y + 467, 316, 54), "esc", L.t("menu.leave_lobby"))
		return
	_summary(app, x, y)
	if net.preparing:
		app.center(x, y + 446, net.load_progress(), 19, app.GOLD, app.bold, 646)
		if host:
			_progress(app, x + 168, y + 494)
	elif net.status in [L.t("room.sync_timeout"), L.t("network.invalid_setup")]:
		app.center(x, y + 446, net.status, 19, app.RED, app.body, 642)
	elif not host:
		app.center(x, y + 446, L.t("menu.the_host_will_start_the_match"), 19, app.BONE, app.body, 642)
	elif ready:
		app.center(x, y + 446, L.t("menu.ready_to_start"), 19, app.MINT, app.bold, 642)
	elif not online:
		app.center(x, y + 446, L.t("menu.share_your_ip_with_friends_udp"), 17, app.LOW, app.body, 642)
	if host and not net.preparing:
		app.btn(Rect2(x + 10, y + 467, 316, 54), "begin", L.t("menu.start_match"), ready, 20, not ready)
	app.btn(Rect2(x - 326 if host else x - 158, y + 467, 316, 54), "esc", L.t("menu.leave_lobby"))


func _summary(app, x: float, y: float):
	var net = app.net
	var title: String = net.map_name if net.map_name else _map_title(net.map_kind)
	app.center(x, y + 267, _fit(app, title, app.head, 28, 648), 28, app.BONE, app.head, 648)
	var summary := L.t("room.summary") % [
		L.t(Rules.NAMES[net.map_scale]), Rules.towns(net.map_scale), net.bot_count
	]
	app.center(x, y + 298, summary, 18, app.LOW, app.body, 648)
	var goal := L.t("hud.beacon" if net.beacon else "room.capitals")
	var mode := L.t(app.room.MODES[net.team_mode]) + "   ·   " + goal
	if net.team_mode:
		var side: int = 1 if net.team_mode == app.Game.COOP else app.me % 2 + 1
		mode = L.t("teams.lobby") % [mode, side]
	app.center(x, y + 329, mode, 18, app.BONE, app.body, 648)
	var count := L.t("room.waiting") % [net.humans, net.player_limit]
	app.center(x, y + 375, count, 19, app.GOLD, app.bold, 648)
	for i in net.player_limit:
		var pos := Vector2(x + (i - (net.player_limit - 1) * .5) * 27, y + 401)
		app.diamond(pos, 9, app.C[i] if i < net.humans else app.LINE)
		if i >= net.humans:
			app.diamond(pos, 6, app.INK)
