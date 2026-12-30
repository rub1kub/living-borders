extends RefCounted
## Invoked by net_check on the 540-town fixture, before opening the port.
const Link = preload("res://net.gd")


static func run(game):
	var sender := Link.new()
	var receiver := Link.new()
	var state: Dictionary = game.s.duplicate(true)
	var names: Array[String] = []
	names.assign(state.names)
	state.names = names
	# Include the last card and current public progression, not just the opening sets.
	for i in state.f[0].cards.size():
		state.f[0].cards[i] = 1 + i % 8
	state.f[0].skills = [3, 2, 1]
	state.f[0].era = 9
	state.f[0].charters = PackedByteArray([0, 17, 5, 19, 9, 21, 13, 23, 16])
	state.f[0].gold = 33
	state.colors[0] = 3
	state.colors[3] = 0
	state.flags[0] = "8f43".repeat(120).hex_decode()
	state.f[0].hand = [1, 4, 7]
	state.f[0].pin = 7
	state.f[0].auto = 1
	state.f[0].draft = 5
	state.f[0].guard = true
	state.defeats = {1: {"f": 0, "at": 13, "from": game.capital(0), "power": 12, "defence": 7}}
	sender.app = {"game": {"s": state}}
	receiver.app = {"game": game.get_script().new(221, game.map_data)}
	var first := sender._public_update(state)
	assert(first.villages.size() == game.seats)
	assert(first.land[0].size() == 3628800)
	assert(first.plots.is_empty() and first.names == game.s.names)
	var public_country: Dictionary = first.f[0]
	assert(public_country.cards == state.f[0].cards and public_country.hand.is_empty())
	assert(public_country.pin == -1 and public_country.auto == -1 and public_country.draft == 0)
	assert(public_country.g == 0 and public_country.w == 0 and public_country.u == 0)
	assert(public_country.charters == state.f[0].charters)
	for wrong in [17, 24, 255]:
		var invalid_rule := first.duplicate(true)
		invalid_rule.f[0].charters[8] = wrong
		assert(not receiver._restore_update(invalid_rule))
	assert(public_country.gold == 0 and public_country.skills == [3, 2, 1] and public_country.era == 9)
	assert(not public_country.has("guard") and not public_country.has("production") and not public_country.has("artillery"))
	assert(sender._private_update(0).guard)
	state.f[0].guard = false
	assert(sender._private_update(0) == {"guard": false})
	assert(game.s.f[0].hand.is_empty() and state.f[0].hand == [1, 4, 7])
	assert(first.colors == state.colors and first.flags == state.flags)
	var wrong_colors := first.duplicate(true)
	wrong_colors.colors[0] = wrong_colors.colors[1]
	assert(not receiver._restore_update(wrong_colors))
	var wrong_flag := first.duplicate(true)
	wrong_flag.flags[0][1] = preload("res://heraldry.gd").TOTAL
	assert(not receiver._restore_update(wrong_flag))
	var war: int = game.edge(0, 1)
	assert(Link._valid_wars({war: [0, 1, 50]}, 50, game.seats))
	assert(not Link._valid_wars({war: [0, 1, 50]}, 121, game.seats, 120))
	assert(Link._valid_wars({war: [0, 1, 120]}, 121, game.seats, 120))
	for bad in [[0, 1, 51], [1, 1, 50], [0, 2, 50], [0, 1], ["0", 1, 50], [0, -1, 50]]:
		var invalid := first.duplicate()
		invalid.wars = {war: bad}
		assert(not receiver._restore_update(invalid))
	assert(receiver._restore_update(first))
	receiver.app.game.s = first
	receiver._active = true

	# Keep a long order alive for several ticks, then remove a preceding
	# order. The second claim must still reference the right list of cells.
	var cells := PackedInt32Array()
	for i in 32768:
		cells.append(i)
	state.claims = [
		{"f": 0, "cells": PackedInt32Array([33000]), "next": 0, "start": 0, "end": 4},
		{"f": 0, "cells": cells, "next": 0, "start": 0, "end": 12}
	]
	var orders := sender._public_update(state)
	var order_size := var_to_bytes(orders).size()
	assert(orders.land.is_empty() and orders.villages.is_empty())
	assert(orders.plots.is_empty() and not orders.has("names"))
	assert(not orders.has("colors") and not orders.has("flags"))
	assert(receiver._restore_update(orders))
	assert(orders.colors == state.colors and orders.flags == state.flags)
	receiver.app.game.s = orders
	state.claims.pop_front()
	state.claims[0].next = 16
	var progress := sender._public_update(state)
	var raw := var_to_bytes(progress)
	assert(not progress.claims[0].has("cells") and raw.size() < order_size / 2)
	assert(receiver._restore_update(progress))
	assert(progress.claims == state.claims)
	receiver.app.game.s = progress

	# Include an update spanning a page boundary and the truncated last page.
	for i in [Link.PAGE_SIZE - 1, Link.PAGE_SIZE, state.land.size() - 1]:
		state.land[i] = (state.land[i] + 1) % game.seats
	state.land_rev += 1
	state.villages[0].n += 1
	state.claims.clear()
	var changes := sender._public_update(state)
	assert(changes.land.size() == 3 and changes.villages.size() == 1)
	assert(receiver._restore_update(changes))
	assert(changes.land == state.land and changes.villages == state.villages)
	assert(changes.claims.is_empty())
	receiver.app.game.s = changes
	check_plots(game, sender, receiver, state)
	check_works(game, sender, receiver, state)
	check_privacy(game, sender, receiver, state)
	check_budget(sender)
	print(
		(
			"PASS delta: order=%d, progress=%d, compressed progress=%d bytes"
			% [order_size, raw.size(), raw.compress(FileAccess.COMPRESSION_ZSTD).size()]
		)
	)
	sender.free()
	receiver.free()


static func check_plots(game, sender, receiver, state: Dictionary):
	# Use high IDs and mutate one array in place. The sender's previous values
	# must not alias the simulation or be resent with another town's change.
	var free := []
	for i in range(state.who.size() - 1, 0, -1):
		if state.who[i] < 0 and i != game.BEACON:
			free.append(i)
		if free.size() == 3:
			break
	var a: int = free[0]
	var b: int = free[1]
	var road: int = game.capital(0)
	var point: Vector2 = game.positions[a]
	state.plots[a] = [point, road]
	state.plots[b] = [game.positions[b], road]
	state.names[1] = "Север"
	var packet: Dictionary = bytes_to_var(var_to_bytes(sender._public_update(state)))
	assert(packet.plots.size() == 2 and packet.names == state.names)
	assert(receiver._restore_update(packet))
	assert(packet.defeats == state.defeats)
	receiver.app.game.s = packet
	state.plots[a][0] = game.positions[free[2]]
	state.plots[a][1] = game.capital(1)
	var moved: Dictionary = bytes_to_var(var_to_bytes(sender._public_update(state)))
	assert(moved.plots.size() == 1 and moved.plots.has(a) and not moved.has("names"))
	assert(receiver._restore_update(moved))
	assert(moved.plots == state.plots and moved.names == state.names and packet.plots[a][0] == point)
	receiver.app.game.s = moved
	state.plots.erase(b)
	var removed: Dictionary = sender._public_update(state)
	assert(removed.plots.size() == 1 and removed.plots.has(b) and removed.plots[b] == null)
	assert(receiver._restore_update(removed))
	assert(removed.plots == state.plots and moved.plots.has(b))
	receiver.app.game.s = removed
	var idle: Dictionary = sender._public_update(state)
	assert(idle.plots.is_empty() and not idle.has("names"))
	var capital := idle.duplicate()
	capital.plots = {road: [game.positions[b], road]}
	assert(receiver._restore_update(capital) and capital.plots[road][1] == road)
	assert(receiver._valid_found(0, game.positions[b], road))
	for bad in [
		[],
		{-1: [point, road]},
		{game.BEACON: [point, road]},
		{road: [point, b]},
		{state.who.size(): [point, road]},
		{b: null},
		{a: [point]},
		{a: [0, road]},
		{a: [Vector2(NAN, 1), road]},
		{a: [Vector2(1, INF), road]},
		{a: [Vector2(7560, 0), road]},
		{a: [Vector2(0, 4320), road]},
		{a: [point, a]},
		{a: [point, game.BEACON]},
		{a: [point, -1]},
		{a: [point, state.who.size()]},
		{a: [point, "0"]},
		{a: null, b: [Vector2(-1, 0), road]}
	]:
		var invalid := idle.duplicate()
		invalid.plots = bad
		assert(not receiver._restore_update(invalid))
		assert(receiver.app.game.s.plots == state.plots)
	var unclean: Array = state.names.duplicate()
	unclean[0] = "Name\n"
	var wrong_type := []
	wrong_type.assign(state.names)
	wrong_type[0] = 1
	for bad in [null, [], wrong_type, unclean, state.names + ["extra"]]:
		var invalid := idle.duplicate()
		invalid.names = bad
		assert(not receiver._restore_update(invalid))
	assert(receiver._restore_update(idle) and is_same(idle.plots, removed.plots))
	print("PASS plots: add, replace, remove, reject invalid patches and reuse unchanged names")


static func check_works(game, sender, receiver, state: Dictionary):
	var home: int = game.capital(0)
	var pos: Vector2 = game.positions[home]
	state.works = [
		{"kind": 4, "f": 0, "pos": pos, "start": 0, "end": 12, "home": home, "launch": pos + Vector2.ONE}
	]
	var first: Dictionary = bytes_to_var(var_to_bytes(sender._public_update(state)))
	assert(first.works == state.works and receiver._restore_update(first))
	receiver.app.game.s = first
	state.works[0].f = -1
	state.works[0].home = -1
	var changed: Dictionary = bytes_to_var(var_to_bytes(sender._public_update(state)))
	assert(changed.has("works") and receiver._restore_update(changed))
	assert(changed.works == state.works and first.works[0].f == 0)
	receiver.app.game.s = changed
	var idle: Dictionary = sender._public_update(state)
	assert(not idle.has("works"))
	for bad in [
		{"kind": game.Works.NAMES.size()}, {"f": game.seats}, {"pos": Vector2(-1, 0)}, {"launch": Vector2.INF},
		{"home": state.who.size()}, {"start": -1}, {"end": "12"}
	]:
		var invalid := idle.duplicate()
		invalid.works = [state.works[0].merged(bad, true)]
		assert(not receiver._restore_update(invalid))
	assert(receiver._restore_update(idle) and is_same(idle.works, changed.works))
	state.works.clear()
	var cleared: Dictionary = sender._public_update(state)
	assert(cleared.works.is_empty() and receiver._restore_update(cleared))
	assert(cleared.works.is_empty() and not sender._public_update(state).has("works"))
	print("PASS works: build, change owner in place, reuse, reject invalid data, clear")


# Also used by the real four-player ENet match. Both owners have a laden
# ship, one earlier payment and a camp. Their teammate gets only public art.
static func install_receipts(game, s: Dictionary):
	s.relations[game.edge(0, 1)] = 74
	s.relations[game.edge(2, 3)] = -29
	s.nomads = []
	s.fleet = []
	s.works = []
	for f in [1, 2]:
		var home: int = game.capital(f)
		var pos: Vector2 = game.positions[home]
		s.works.append({"kind": game.Works.HARBOR, "f": f, "pos": pos, "start": 0, "end": 12, "home": home, "launch": pos})
		s.fleet.append({
			"base": f - 1, "f": f, "trade": true, "p": pos, "face": Vector2.RIGHT,
			"trail": PackedVector2Array([pos]), "hp": 4, "hull": 4, "until": 0,
			"cargo": 4 + f, "pay": 2 + f, "paid_on": 10 + f
		})
		s.nomads.append({"a": home, "b": home, "start": 12, "end": 25, "host": f, "item": 1, "paid": f})


static func check_recipient(game, me: int):
	var s: Dictionary = game.s
	assert(s.fleet.size() == 2 and s.nomads.size() == 2)
	for ship in s.fleet:
		var own: bool = me == 0 or me == ship.f
		assert(ship.cargo == (4 + ship.f if own else 1))
		assert(ship.pay == (2 + ship.f if own else 0) and ship.paid_on == (10 + ship.f if own else -10))
	for camp in s.nomads:
		assert(camp.paid == (camp.host if me == 0 or me == camp.host else 0))
	assert(s.relations.get(game.edge(0, 1)) == (74 if me in [0, 1] else null))
	assert(s.relations.get(game.edge(2, 3)) == (-29 if me in [0, 2, 3] else null))


static func check_privacy(game, sender, receiver, state: Dictionary):
	state.t = 15
	install_receipts(game, state)
	receiver.app.me = 1
	var public: Dictionary = bytes_to_var(var_to_bytes(sender._public_update(state)))
	assert(not public.has("relations") and not public.has("offers"))
	for ship in public.fleet:
		assert(ship.cargo == 1 and ship.pay == 0 and ship.paid_on == -10)
	for camp in public.nomads:
		assert(camp.paid == 0)
	assert(receiver._restore_update(public))
	var owner: Dictionary = sender._private_update(1)
	assert(owner.receipts == PackedInt64Array([5, 3, 11, 1]))
	assert(sender._private_update(3).receipts.is_empty())
	for bad in [
		{"production": [{}, {}, {}]}, {"artillery": -1}, {"artillery": "none"},
		{"trust": PackedByteArray([100])}, {"trust": []}, {"receipts": []},
		{"receipts": PackedInt64Array()}, {"receipts": PackedInt64Array([5, -1, 11, 1])},
		{"receipts": PackedInt64Array([5, 3, 20, 1])}, {"receipts": PackedInt64Array([5, 3, 11, 3])}
	]:
		assert(not receiver._restore_private(public.duplicate(true), owner.merged(bad, true)))
	assert(receiver._restore_private(public, owner))
	receiver.app.game.s = public
	check_recipient(receiver.app.game, 1)
	assert(not public.f[1].has("trust") and not public.f[1].has("receipts"))

	# Other ships change position in the list. Reuse the owner's previous
	# receipt values without retransmitting them or disclosing foreign ones.
	state.fleet.reverse()
	state.nomads.reverse()
	state.fleet[0].pay += 1
	state.relations[game.edge(2, 3)] = -25
	var same: Dictionary = sender._private_update(1)
	var pair: Dictionary = sender._private_update(3)
	assert(same.is_empty() and pair.size() == 1 and pair.has("trust"))
	var next: Dictionary = sender._public_update(state)
	assert(receiver._restore_update(next) and receiver._restore_private(next, same))
	receiver.app.game.s = next
	check_recipient(receiver.app.game, 1)
	state.nomads.pop_back()
	state.fleet.pop_back()
	var gone: Dictionary = sender._private_update(1)
	assert(gone.size() == 1 and gone.receipts.is_empty())
	next = sender._public_update(state)
	assert(receiver._restore_update(next) and receiver._restore_private(next, gone))
	assert(next.fleet[0].pay == 0 and next.nomads[0].paid == 0)
	print("PASS private trust, shipment and camp receipts, reordering and removal")


static func check_budget(sender):
	sender.mode = Link.HOST
	sender._seats = {1: 0, 10: 1, 11: 2}
	assert(not sender._accept_command(10))
	sender._active = true
	assert(not sender._accept_command(1) and not sender._accept_command(12))
	for n in Link.COMMANDS_PER_SECOND:
		assert(sender._accept_command(10))
	assert(not sender._accept_command(10) and sender._accept_command(11))
	sender._recent[10][0] -= 1000
	assert(sender._accept_command(10))
