extends Node
## Live audio only. Capture belongs to the local push-to-talk control.
## Each packet starts a fresh mono IMA ADPCM block, so loss cannot corrupt
## subsequent audio. [team:1, step index:1, sequence:2, first sample:2, nibbles]
const SAMPLE_RATE := 16000
const FRAME_MS := 20
const FRAME_SAMPLES := 320
const HEADER := 6
const PACKET_BYTES := HEADER + (FRAME_SAMPLES >> 1)
const BURST := 6
const MAX_SPEAKERS := 4
const HOLD_MS := 320
const INDEX := [-1, -1, -1, -1, 2, 4, 6, 8]
const STEPS := [
	7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50,
	55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279,
	307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282,
	1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871,
	5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818,
	18500, 20350, 22385, 24623, 27086, 29794, 32767,
]

var link
var _gain := 1.
var _muted := {}
var _sequence := 0
var _limits := {}
var _heard := {}
var _voices := {}


func _init():
	name = "Voice"


func _ready():
	set_physics_process(false)


static func _delta(step: int, code: int) -> int:
	var d := step >> 3
	if code & 1:
		d += step >> 2
	if code & 2:
		d += step >> 1
	if code & 4:
		d += step
	return -d if code & 8 else d


static func _encode(samples: PackedFloat32Array, team: bool, seq: int) -> PackedByteArray:
	var data := PackedByteArray()
	if samples.size() != FRAME_SAMPLES or not is_finite(samples[0]) or not is_finite(samples[1]):
		return data
	var value := roundi(clampf(samples[0], -1., 1.) * 32767.)
	var slope := absi(roundi(clampf(samples[1], -1., 1.) * 32767.) - value)
	var index := 0
	while index < 88 and STEPS[index] < slope:
		index += 1
	data.resize(PACKET_BYTES)
	data[0] = int(team)
	data[1] = index
	data.encode_u16(2, seq)
	data.encode_s16(4, value)
	for i in range(1, FRAME_SAMPLES):
		if not is_finite(samples[i]):
			return PackedByteArray()
		var step: int = STEPS[index]
		var diff := roundi(clampf(samples[i], -1., 1.) * 32767.) - value
		@warning_ignore("integer_division")
		var code := mini(7, (absi(diff) << 2) / step)
		if diff < 0:
			code |= 8
		var offset := HEADER + ((i - 1) >> 1)
		if i & 1:
			data[offset] = code
		else:
			data[offset] |= code << 4
		value = clampi(value + _delta(step, code), -32768, 32767)
		index = clampi(index + INDEX[code & 7], 0, 88)
	return data


static func _decode(data: PackedByteArray) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(FRAME_SAMPLES)
	var value := data.decode_s16(4)
	var index := data[1]
	out[0] = Vector2.ONE * (value / 32768.)
	for i in range(1, FRAME_SAMPLES):
		var byte := data[HEADER + ((i - 1) >> 1)]
		var code := (byte & 15) if i & 1 else (byte >> 4)
		value = clampi(value + _delta(STEPS[index], code), -32768, 32767)
		index = clampi(index + INDEX[code & 7], 0, 88)
		out[i] = Vector2.ONE * (value / 32768.)
	return out


func has_listeners() -> bool:
	return (
		link != null and link._active and link.mode != link.SOLO and link.app != null
		and link.app.running and link.app.game.s.winner < 0
		and (link.mode != link.HOST or link._seats.size() > 1)
	)


func _live() -> bool:
	return (
		has_listeners() and link._peer != null
		and link._peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED
	)


func send_frame(samples: PackedFloat32Array, team: bool) -> bool:
	if not _live() or is_muted(link.app.me) or (team and not link.app.game.s.teams):
		return false
	var packet := _encode(samples, team, _sequence)
	if packet.is_empty():
		return false
	if link.mode == link.HOST:
		if not _route(1, packet):
			return false
	elif not _accept(link.app.me, packet) or rpc_id(1, &"_upload", packet) != OK:
		return false
	_sequence = (_sequence + 1) & 0xffff
	_heard[link.app.me] = Time.get_ticks_msec()
	return true


# One budget per seat across both destinations. A 12 Hz game can receive
# five frames per poll. Leave one extra frame for network timing jitter.
func _accept(seat: int, data: Variant) -> bool:
	if (
		seat < 0 or seat >= link.player_limit or not data is PackedByteArray
		or data.size() != PACKET_BYTES or data[0] > 1 or data[1] > 88
		or (data[0] == 1 and not link.app.game.s.teams)
	):
		return false
	var seq: int = data.decode_u16(2)
	var now := Time.get_ticks_msec()
	var due := now - FRAME_MS * (BURST - 1)
	if _limits.has(seat):
		var last = _limits[seat]
		var distance: int = (seq - last.seq) & 0xffff
		if (distance == 0 or distance >= 0x8000) and now - last.time < 2000:
			return false
		due = maxi(due, last.due)
	if due > now:
		return false
	_limits[seat] = {"seq": seq, "time": now, "due": due + FRAME_MS}
	return true


@rpc("any_peer", "call_remote", "unreliable", 1)
func _upload(packet: Variant):
	_route(multiplayer.get_remote_sender_id(), packet)


func _route(id: int, packet: Variant) -> bool:
	if not _live() or link.mode != link.HOST or id not in link._seats:
		return false
	var sender: int = link._seats[id]
	if not _accept(sender, packet):
		return false
	var game = link.app.game
	for peer in link._seats:
		if peer == id or (packet[0] == 1 and not game.allied(sender, link._seats[peer])):
			continue
		if peer == 1:
			_receive(sender, packet)
		else:
			_deliver.rpc_id(peer, sender, packet)
	return true


@rpc("authority", "call_remote", "unreliable", 1)
func _deliver(sender: int, packet: Variant):
	if not _live() or link.mode != link.CLIENT or sender == link.app.me:
		return
	if not _accept(sender, packet) or (packet[0] == 1 and not link.app.game.allied(sender, link.app.me)):
		return
	_receive(sender, packet)


func _receive(sender: int, packet: PackedByteArray):
	if is_muted(sender) or _gain <= 0.:
		return
	var now := Time.get_ticks_msec()
	if not _voices.has(sender):
		if _voices.size() >= MAX_SPEAKERS:
			return
		_voices[sender] = {"queue": [], "player": null, "sink": null, "start": now + FRAME_MS}
		set_physics_process(true)
	_heard[sender] = now
	var voice = _voices[sender]
	voice.team = packet[0] == 1
	if voice.queue.size() >= BURST:
		voice.queue.pop_front()
	voice.queue.append(packet)
	_fill(voice, now)


func _fill(voice: Dictionary, now: int):
	# Prime one extra frame against jitter. The audio device clocks playback,
	# including when several packets arrive per video frame.
	if voice.player == null:
		if voice.queue.size() < 2 and now < voice.start:
			return
		var stream := AudioStreamGenerator.new()
		stream.mix_rate = SAMPLE_RATE
		stream.buffer_length = .08
		var player := AudioStreamPlayer.new()
		player.stream = stream
		add_child(player)
		voice.player = player
		_mix()
		player.play()
		voice.sink = player.get_stream_playback()
	while not voice.queue.is_empty() and voice.sink.can_push_buffer(FRAME_SAMPLES):
		voice.sink.push_buffer(_decode(voice.queue.pop_front()))


func _physics_process(_dt):
	if not _live():
		clear()
		return
	var now := Time.get_ticks_msec()
	for seat in _voices.keys():
		if now - _heard[seat] >= HOLD_MS:
			_stop(seat)
		else:
			_fill(_voices[seat], now)


func _mix():
	var level := _gain / maxi(1, _voices.size())
	for voice in _voices.values():
		if voice.player != null:
			voice.player.volume_linear = level


func _stop(seat: int):
	_heard.erase(seat)
	if _voices.has(seat):
		var player = _voices[seat].player
		if player != null:
			player.stop()
			player.queue_free()
		_voices.erase(seat)
		_mix()
		set_physics_process(not _voices.is_empty())


func active_speakers() -> Array[int]:
	var result: Array[int] = []
	if _live():
		var now := Time.get_ticks_msec()
		for seat in _heard:
			if now - _heard[seat] < HOLD_MS:
				result.append(seat)
	return result


func team_channel(seat: int) -> bool:
	return _voices.has(seat) and _voices[seat].team


func is_muted(seat: int) -> bool:
	return _muted.has(seat)


func set_muted(seat: int, muted: bool):
	if muted:
		_muted[seat] = true
		_stop(seat)
	else:
		_muted.erase(seat)


func set_gain(level: float):
	var next := clampf(level, 0., 1.) if is_finite(level) else 0.
	if next == _gain:
		return
	_gain = next
	if _gain <= 0.:
		for seat in _voices.keys():
			_stop(seat)
	else:
		_mix()


func clear():
	for seat in _voices.keys():
		_stop(seat)
	_muted.clear()
	_heard.clear()
	_limits.clear()
	_sequence = 0
