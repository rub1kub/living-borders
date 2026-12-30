extends RefCounted
## Shared by the map editor, lobby, simulation and receiver. A player count
## always includes the host. A place for a person is never spent on a bot.
const SCALES := [1, 3, 6, 9]
const DEFAULT_SCALE := 9
const MAX_SEATS := 16
const DRAW_INTERVALS := [60, 90, 150]
const PEACE_TIMES := [50, 120, 180]
const DEFAULT_INTERVAL := 90
const DEFAULT_PEACE := 50
const TOWNS := {1: 20, 3: 60, 6: 240, 9: 540}
const LIMITS := {1: 4, 3: 12, 6: MAX_SEATS, 9: MAX_SEATS}
const NAMES := {1: "size.small", 3: "size.medium", 6: "size.large", 9: "size.huge"}
const BASE_GRID := Vector2i(280, 160)
const CELL := 3
const BEACON := 20
const CROPS = [2, 4, 7, 9, 12, 14, 17, 19]


static func valid_timing(interval: int, peace: int) -> bool:
	return interval in DRAW_INTERVALS and peace in PEACE_TIMES


static func capacity(size_scale: int) -> int:
	return LIMITS.get(size_scale, 0)


static func towns(size_scale: int) -> int:
	return TOWNS.get(size_scale, 0)


static func valid(size_scale: int, players: int, bots: int) -> bool:
	var limit := capacity(size_scale)
	return players >= 1 and players <= limit and bots >= 0 and bots <= limit - players and players + bots >= 2


static func grid(size_scale: int) -> Vector2i:
	return BASE_GRID * size_scale if size_scale in SCALES else Vector2i.ZERO


static func classic_starts(seats: int) -> Array:
	match seats:
		2:
			return [0, 10]
		3:
			return [0, 5, 15]
		4:
			return [0, 5, 10, 15]
	return []
