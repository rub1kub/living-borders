extends RefCounted
## Invoked by net_check on the 540-town fixture, before opening the port.
const Link = preload("res://net.gd")


static func run(game):
	var sender := Link.new()
	var receiver := Link.new()
	var state: Dictionary = game.s.duplicate(true)
	receiver.app = {"game": {"s": game.s, "seats": game.seats, "frontier": game.frontier}}
	var first := sender._public_update(state)
	assert(first.villages.size() == game.seats)
	assert(first.land[0].size() == 3628800)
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
	assert(receiver._restore_update(orders))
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
	print(
		(
			"PASS delta: order=%d, progress=%d, compressed progress=%d bytes"
			% [order_size, raw.size(), raw.compress(FileAccess.COMPRESSION_ZSTD).size()]
		)
	)
	sender.free()
	receiver.free()
