extends MultiplayerPeerExtension
## Match transport after the directory assigns a seat. Only the room host can
## talk to other peers. The relay rewrites the sender field on every packet.
signal finished

const HEADER := 6
const HOST_LIMIT := 8 * 1024 * 1024
const CLIENT_LIMIT := 32 * 1024
const MAX_INBOX := 128
const MAX_PENDING := 32 * 1024 * 1024

var _socket: WebSocketPeer
var _id := 0
var _target := 0
var _channel := 0
var _mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE
var _locked := false
var _announce := false
var _peers := {}
var _packets: Array[PackedByteArray] = []
var _pending: Array = []
var _backlog := 0
var _next_event := {}


func attach(socket: WebSocketPeer, id: int):
	_socket = socket
	_id = id
	_announce = id != 1


func _get_unique_id() -> int:
	return _id


func _is_server() -> bool:
	return _id == 1


func _is_server_relay_supported() -> bool:
	return false


func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	if _socket and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		return MultiplayerPeer.CONNECTION_CONNECTED
	return MultiplayerPeer.CONNECTION_DISCONNECTED


func _close() -> void:
	if _socket:
		_socket.close(1000)
		_socket = null
		finished.emit()
	_peers.clear()
	_pending.clear()
	_packets.clear()
	_backlog = 0


func _disconnect_peer(peer: int, force: bool) -> void:
	if not _is_server():
		_close()
	elif peer in _peers:
		_send_text({"op": "kick", "id": peer})
		if force:
			_peers.erase(peer)


func _set_refuse_new_connections(enable: bool) -> void:
	if _is_server() and enable != _locked:
		_locked = enable
		_send_text({"op": "lock", "value": enable})


func _is_refusing_new_connections() -> bool:
	return _locked


func _set_transfer_mode(mode: MultiplayerPeer.TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return _mode


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _set_target_peer(peer: int) -> void:
	_target = peer


func _get_max_packet_size() -> int:
	return (HOST_LIMIT if _is_server() else CLIENT_LIMIT) - HEADER


func _get_available_packet_count() -> int:
	return _packets.size()


func _get_packet_peer() -> int:
	return _packets[0].decode_s32(0) if _packets else 0


func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return _packets[0][5] as MultiplayerPeer.TransferMode if _packets else TRANSFER_MODE_RELIABLE


func _get_packet_channel() -> int:
	return _packets[0][4] if _packets else 0


func _get_packet_script() -> PackedByteArray:
	if _packets.is_empty():
		return PackedByteArray()
	return _packets.pop_front().slice(HEADER)


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if not _socket or buffer.size() > _get_max_packet_size() or _channel < 0 or _channel > 255:
		return ERR_INVALID_PARAMETER
	if _target > 0 and _target not in _peers:
		return ERR_DOES_NOT_EXIST
	var data := PackedByteArray()
	data.resize(HEADER)
	data[4] = _channel
	data[5] = _mode
	data.append_array(buffer)
	for peer in _peers:
		if (_target > 0 and peer != _target) or (_target < 0 and peer == -_target):
			continue
		# Voice frames are short-lived. A delayed frame must not queue behind
		# a large world transfer or steal space from a reliable command.
		if _mode != TRANSFER_MODE_RELIABLE and (_backlog or _socket.get_current_outbound_buffered_amount() > 65536):
			continue
		data.encode_s32(0, peer)
		if not _write(data):
			return ERR_CONNECTION_ERROR
	return OK


func _send_text(command: Dictionary):
	if _socket:
		_write(JSON.stringify(command).to_utf8_buffer(), WebSocketPeer.WRITE_MODE_TEXT)


func _write(data: PackedByteArray, type := WebSocketPeer.WRITE_MODE_BINARY) -> bool:
	var err := ERR_OUT_OF_MEMORY
	if _pending.is_empty():
		err = _socket.send(data, type)
		if err == OK:
			return true
	if err not in [ERR_OUT_OF_MEMORY, ERR_BUSY] or _backlog + data.size() > MAX_PENDING or _pending.size() >= 512:
		_close()
		return false
	_pending.append([data, type])
	_backlog += data.size()
	return true


func _control(event: Dictionary):
	var id := int(event.get("id", 0))
	if not _is_server() or id < 2 or id > 2147483647:
		_close()
		return
	match event.get("op"):
		"up":
			if id in _peers or _peers.size() >= 15:
				_close()
				return
			_peers[id] = true
			peer_connected.emit(id)
		"down":
			if _peers.erase(id):
				peer_disconnected.emit(id)
		_:
			_close()


func _poll() -> void:
	if not _socket:
		return
	_socket.poll()
	if _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		_close()
		return
	while _pending:
		var item: Array = _pending[0]
		var err := _socket.send(item[0], item[1])
		if err in [ERR_BUSY, ERR_OUT_OF_MEMORY]:
			break
		if err != OK:
			_close()
			return
		_pending.pop_front()
		_backlog -= item[0].size()
	if _announce:
		_announce = false
		_peers[1] = true
		peer_connected.emit(1)
	if _next_event:
		var event := _next_event
		_next_event = {}
		_control(event)
	while _socket and _socket.get_available_packet_count() and _packets.size() < MAX_INBOX:
		var data := _socket.get_packet()
		if _socket.was_string_packet():
			var event = JSON.parse_string(data.get_string_from_utf8()) if data.size() <= 512 else null
			if not event is Dictionary or not event.get("id") is float:
				_close()
				return
			# Let SceneMultiplayer consume all earlier packets before removal.
			if _packets:
				_next_event = event
				return
			_control(event)
		elif data.size() <= HEADER or data.decode_s32(0) not in _peers or data[5] > 2 or data[4] > 1:
			_close()
			return
		else:
			_packets.append(data)
