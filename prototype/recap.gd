extends RefCounted
## One local match. Numeric samples only. The user may keep the last finished
## run on this device. No country names, maps, network identifiers or chat.
const PATH := "user://last_match.json"
const MAX_SAMPLES := 360
const MAX_EVENTS := 120
const STRIDE := 5
enum { ERA, CARD, TAKE, HOLD, LOST, REPELLED, SIGNAL, SIGNAL_LOST, FOUNDED }
var samples: Array = []
var events: Array = []
var ended := false
var saved := false
var _game_id := 0
var _seen := -1
var _step := STRIDE
var _cards := []
var _light := -1
var _age := 0
var _towns := 1
var _choices := 0


func _event(at: int, kind: int, which := 0, power := 0, guard := 0):
	events.push_front([at, kind, which, power, guard])
	if events.size() > MAX_EVENTS:
		events.pop_back()


func update(g, me: int):
	var s: Dictionary = g.s
	if g.get_instance_id() != _game_id:
		_game_id = g.get_instance_id()
		samples.clear()
		events.clear()
		_age = 0
		_seen = -1
		_light = -1
		_step = STRIDE
		_towns = 1
		_choices = 0
		_cards.clear()
		ended = false
		saved = false
	if ended:
		return
	var p: Dictionary = s.f[me]
	ended = s.winner >= 0 or not g.alive(me)
	if s.t == _seen and p.choices == _choices and not ended:
		return
	var old_event: Array = events[0] if events else []
	if p.era != _age:
		_event(s.t, ERA, p.era)
		_age = p.era
	if p.choices != _choices:
		for i in p.cards.size():
			if p.cards[i] > (_cards[i] if i < _cards.size() else 0):
				_event(s.t, CARD, i)
		_cards = p.cards.duplicate()
		_choices = p.choices
	var owns: int = g.count(me)
	var captured := 0
	for i in range(p.reports.size() - 1, -1, -1):
		var report: Dictionary = p.reports[i]
		if report.time <= _seen or report.has("cause"):
			continue
		var us: bool = report.attacker == me
		var kind := (TAKE if report.won else REPELLED) if us else (LOST if report.won else HOLD)
		if kind == TAKE and report.target != g.BEACON:
			captured += 1
		_event(report.time, kind, report.target, report.power, report.defence)
	if owns > _towns + captured:
		_event(s.t, FOUNDED, owns)
	_towns = owns
	if s.beacon and _light != s.who[g.BEACON]:
		if _light == me:
			_event(s.t, SIGNAL_LOST)
		elif s.who[g.BEACON] == me:
			_event(s.t, SIGNAL)
		_light = s.who[g.BEACON]
	_seen = s.t
	var notable: bool = events and events[0] != old_event
	if ended or samples.is_empty() or s.t - samples[-1][0] >= _step or notable and _step == STRIDE:
		if samples and samples[-1][0] == s.t:
			samples.pop_back()
		if samples.size() >= MAX_SAMPLES:
			samples = samples.slice(0, samples.size(), 2)
			_step *= 2
		samples.append([s.t, p.gold, p.g, p.w, p.u, owns, p.choices, p.era])


func save_local() -> bool:
	if not ended or samples.is_empty():
		return false
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"format": 1, "samples": samples, "events": events}))
	file.flush()
	saved = file.get_error() == OK
	file.close()
	return saved


func _rows(data: Variant, size: int, limit: int) -> bool:
	if not data is Array or data.size() > limit:
		return false
	for entry in data:
		if not entry is Array or entry.size() != size:
			return false
		for i in size:
			var value = entry[i]
			if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or value < 0 or value > 2147483647 or value != int(value):
				return false
			entry[i] = int(value)
	return true


func read_local(g) -> bool:
	if not FileAccess.file_exists(PATH):
		return false
	var file := FileAccess.open(PATH, FileAccess.READ)
	if not file or file.get_length() > 90000:
		return false
	var doc = JSON.parse_string(file.get_as_text())
	if not doc is Dictionary or doc.get("format") != 1:
		return false
	if not _rows(doc.get("samples"), 8, MAX_SAMPLES) or not doc.samples or not _rows(doc.get("events"), 5, MAX_EVENTS):
		return false
	var tick := -1
	for sample in doc.samples:
		if sample[0] <= tick:
			return false
		tick = sample[0]
	for e in doc.events:
		if e[0] > tick or e[1] > FOUNDED or e[1] == CARD and e[2] >= g.CARDS.size():
			return false
		if e[1] in [TAKE, HOLD, LOST, REPELLED] and e[2] > 540:
			return false
	samples = doc.samples
	events = doc.events
	ended = true
	saved = true
	return true
