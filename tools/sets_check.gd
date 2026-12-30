extends SceneTree
## godot --headless --path prototype --script ../tools/sets_check.gd -- --silent
## One match with a scripted opening hand for the three original trios.
## Only player commands change the collection. See deck_check.gd for free drafts.
const Game = preload("res://game.gd")
const HAMLET := 1
const FIELD := 2
const FOREST := 3
const FAR_BANK := 7
const ICE_DRIFT := 2
const THICKET := 5
const GOLD := 8
var g = Game.new(12071)
var player = g.s.f[0]


func fail(reason: String) -> bool:
	printerr(
		"FAIL sets at %ds, deal %d: %s" % [g.s.t, g.s.deal, reason],
		" hand=", player.hand, " pin=", player.pin, " legacy cards=", player.cards.slice(0, 9)
	)
	return false


func next_hand(pin: int = -1) -> bool:
	if pin >= 0 and player.pin != pin and not g.act(0, Game.PIN, pin):
		return fail("could not pin card %d" % pin)
	var number: int = g.s.deal + 1
	var due := Game.FIRST + (number - 1) * Game.INTERVAL
	# Bound the wait independently of the game's next-deal timer.
	for tick in range(g.s.t + 1, due + 1):
		g.tick([])
		if g.s.t != tick or (tick < due and not player.hand.is_empty()):
			return fail("clock stopped or dealt before %ds" % due)
	if g.s.deal != number or player.draft != number or player.hand.size() != 3:
		return fail("expected three options for deal %d at %ds" % [number, due])
	for card in player.hand:
		if card is not int or card < 0 or card >= Game.CARDS.size() or player.hand.count(card) != 1:
			return fail("invalid or duplicate option")
	if pin >= 0 and (player.pin != pin or pin not in player.hand):
		return fail("pinned card %d missing" % pin)
	return true


func take(card: int) -> bool:
	var expected: Array = player.cards.duplicate()
	expected[card] += 1
	if not g.act(0, Game.PICK, card, player.draft):
		return fail("pick rejected for card %d" % card)
	if not player.hand.is_empty() or player.cards != expected:
		return fail("pick must close the hand and grant exactly one copy")
	return true


func collect() -> bool:
	# Classic bay. One field and one forest supply us. The far bank is a
	# rival field, so the opponent's thicket stacks cannot affect this route.
	if not g.act(0, Game.SETTLE, FIELD) or not g.act(0, Game.SETTLE, FOREST):
		return fail("could not settle our field and forest")
	if not g.act(1, Game.SETTLE, FAR_BANK):
		return fail("could not establish both shores")
	var ferry_checked := false
	for deal in range(1, 10):
		if not next_hand():
			return false
		if deal == 1:
			if g.act(0, Game.PIN, player.hand[0]):
				return fail("pinned a card before acquiring it")
			if g.act(0, Game.PICK, player.hand[0], player.draft - 1):
				return fail("accepted a stale draft")
		# We explicitly deal the legacy pieces to isolate their map effects.
		# Finish the winter set last, after the 50 s opening truce.
		var fresh: int = [3, 4, 5, 6, 7, 8, 0, 1, 2][deal - 1]
		if fresh not in player.hand:
			player.hand[2] = fresh
		# Preview the same route on the same tick, before and after the last winter piece.
		var winter: bool = fresh <= ICE_DRIFT and g.upgrade(0, fresh)
		if winter and not g.at_war(0, 1) and not g.act(0, Game.TREATY, 1, g.treaties.WAR):
			return fail("declare before comparing the two crossings")
		var regular = g.rate(0, FAR_BANK, Game.ATTACK) if winter else {}
		if not take(fresh):
			return false
		if winter:
			var waived = g.rate(0, FAR_BANK, Game.ATTACK)
			if regular.err or waived.err or regular.a != FIELD or waived.a != FIELD or g.iced(FIELD, FAR_BANK):
				return fail("expected the same open strait in both previews")
			if regular.w != 2 or waived.w != 0 or regular.time - waived.time != 3:
				return fail("winter set should waive the ferry surcharge and delay")
			ferry_checked = true
	var levels := [g.family(0, 0), g.family(0, 1), g.family(0, 2)]
	if not ferry_checked or player.cards.count(1) != 9 or levels != [1, 1, 1]:
		return fail("all three sets should be active together")
	return true


func grove_growth() -> bool:
	# Observe the 60s and 75s deliveries before the next 90s draw.
	if not g.act(0, Game.SETTLE, HAMLET):
		return fail("could not found a village with the grove set")
	var born: int = g.job_at(HAMLET).end
	for tick in range(g.s.t, born + 60):
		g.tick([])
	var village = g.s.villages[HAMLET]
	var residents: int = village.n
	if village.last != g.s.t:
		return fail("expected a home on the regular 60s delivery")
	for tick in 15:
		g.tick([])
	if village.n != residents + 1 or village.last != g.s.t:
		return fail("groves should build again on the intermediate 75s delivery")
	for card in [0, 1]:
		if not next_hand(card) or not take(card):
			return false
	return true


func stack_sets() -> bool:
	# Leave the second call to arms until there is a real vacancy in the reserve.
	for card in range(GOLD):
		if not next_hand(card):
			return false
		if card == THICKET:
			# Check gross production below storage capacity. Above it some
			# of the crop and timber now go to civic research instead.
			player.g = 10
			player.w = 10
		var income = g.income(0)
		var defence = g.defence(FOREST)
		if not take(card):
			return false
		if g.family(0, card / 3) != (2 if card % 3 == 2 else 1):
			return fail("only the third distinct repeat should advance a set")
		if card == THICKET:
			# The thicket itself grants defence, so the income delta isolates the set.
			if g.defence(FOREST) != defence + 1 or g.income(0) != [income[0] + 2, income[1] + 2]:
				return fail("expected extra forest defence and both resources per connected village")
	if not grove_growth():
		return false
	# Reach a fourth winter set, beyond the three visible art stages.
	for card in [0, 1]:
		if not next_hand(card) or not take(card):
			return false
	for repeat in range(player.cards[ICE_DRIFT], 100):
		if not next_hand(ICE_DRIFT) or not take(ICE_DRIFT):
			return false
	if player.cards[ICE_DRIFT] != 100 or g.family(0, 0) != 4:
		return fail("a single large stack should not raise the whole winter set")
	if not g.act(0, Game.PIN, ICE_DRIFT) or player.pin != -1:
		return fail("could not remove the pin")
	if not next_hand():
		return false
	# Take an unpinned repeat, saving the last assembly piece for the expedition.
	if THICKET not in player.hand:
		player.hand[2] = THICKET
	return take(THICKET)


func finale() -> bool:
	if not next_hand(GOLD):
		return false
	# Choose a departure that leaves a live draw inside the 60s hold.
	for tick in range(g.s.t, g.s.next - Game.HOLD / 2):
		g.tick([])
	if not g.act(0, Game.ATTACK, Game.BEACON) or player.u >= g.cap(0):
		return fail("the beacon expedition should spend squads")
	if not take(GOLD):
		return false
	if g.family(0, 2) != 2 or player.u != g.cap(0):
		return fail("completing another assembly set should immediately refill the reserve")
	if not g.act(0, Game.ATTACK, FAR_BANK):
		return fail("could not launch the combined crossing")
	var raid = g.job_at(FAR_BANK)
	if raid.a != FIELD or raid.power - raid.units - g.perk(0, "attack") != 100 + 4 + 2:
		return fail("expedition lost ice drift, winter or assembly strength")
	for tick in range(g.s.t, raid.end):
		g.tick([])
	if g.s.who[FAR_BANK] != 0 or not g.iced(FIELD, FAR_BANK):
		return fail("crossing should take the village and leave ice behind")
	var land = g.rate(0, g.capital(1), Game.ATTACK)
	if land.err or land.a != FAR_BANK or land.power - land.u - g.perk(0, "attack") != 2:
		return fail("only assembly should boost the onward land attack beyond the era bonus")
	if not next_hand(ICE_DRIFT) or not take(ICE_DRIFT):
		return false
	if g.s.held <= 0 or player.cards[ICE_DRIFT] != 101:
		return fail("expected copy 101 while holding the beacon")
	for tick in Game.HOLD:
		if g.s.winner >= 0:
			break
		g.tick([])
	if g.s.winner != 0:
		return fail("expected a beacon victory")
	var last_deal: int = g.s.deal
	for tick in Game.INTERVAL:
		g.tick([])
	if g.s.deal != last_deal:
		return fail("dealt after victory")
	return true


func _init():
	g.s.beacon = true
	var ok := collect() and stack_sets() and finale()
	if ok:
		print("PASS card sets, ", g.s.deal, " deals, legacy stacks ", player.cards.slice(0, 9))
	quit(0 if ok else 1)
