extends SceneTree
## All screens and the wire protocol use one capacity table.
const Rules = preload("res://match_rules.gd")
var checks := 0
var failed := 0


func check(condition: bool, label: String):
	checks += 1
	if not condition:
		failed += 1
		printerr("FAIL ", label)


func _init():
	var expected := {1: [20, 4], 3: [60, 12], 6: [240, 16], 9: [540, 16]}
	for k in [-12, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 999]:
		var row = expected.get(k, [0, 0])
		check(Rules.towns(k) == row[0] and Rules.capacity(k) == row[1], "sizes %d" % k)
		check(Rules.grid(k) == (Vector2i(280, 160) * k if k in expected else Vector2i.ZERO), "grid %d" % k)
		for people in range(-1, 19):
			for bots in range(-1, 19):
				var ok = people > 0 and bots >= 0 and people + bots >= 2 and people + bots <= row[1]
				check(Rules.valid(k, people, bots) == ok, "seats %d/%d/%d" % [k, people, bots])
	check(Rules.grid(9).x * Rules.grid(9).y == 3628800, "giant ownership budget")
	check(Rules.classic_starts(2) == [0, 10], "opposite shores in a duel")
	check(Rules.classic_starts(5).is_empty(), "classic size limit")
	print("Match rules: %d checks, %d failures" % [checks, failed])
	quit(int(failed > 0))
