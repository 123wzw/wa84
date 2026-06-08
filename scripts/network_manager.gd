extends Node

signal server_started()
signal client_connected(peer_id: int)
signal client_disconnected(peer_id: int)
signal connection_succeeded()
signal connection_failed()
signal server_disconnected()
signal state_received(state: Dictionary)
signal action_received(peer_id: int, action: Dictionary)
signal reconnect_allowed(peer_id: int)
signal reconnect_timeout(player_id: int)
signal player_disconnected(player_id: int)

const DEFAULT_PORT = 7777
const MAX_PLAYERS = 2
const MAX_SPECTATORS = 8
const RECONNECT_TIMEOUT = 30.0

var _is_server: bool = false
var _is_client: bool = false
var _is_spectator: bool = false
var _peer: ENetMultiplayerPeer = null
var _player_peers: Dictionary = {}
var _spectator_peers: Array = []
var _disconnected_players: Dictionary = {}
var _reconnect_timers: Dictionary = {}

func is_server() -> bool:
	return _is_server

func is_client() -> bool:
	return _is_client

func is_spectator() -> bool:
	return _is_spectator

func is_network_active() -> bool:
	return _is_server or _is_client or _is_spectator

func get_peer_id_for_player(player_id: int) -> int:
	if _player_peers.has(player_id):
		return _player_peers[player_id]
	return -1

func get_player_for_peer(peer_id: int) -> int:
	for player_id in _player_peers:
		if _player_peers[player_id] == peer_id:
			return player_id
	return -1

func start_server(port: int = DEFAULT_PORT) -> bool:
	_peer = ENetMultiplayerPeer.new()
	var err = _peer.create_server(port, MAX_PLAYERS + MAX_SPECTATORS)
	if err != OK:
		push_error("Failed to create server: " + str(err))
		return false
	multiplayer.multiplayer_peer = _peer
	_is_server = true
	_is_client = false
	_is_spectator = false
	_player_peers[1] = 1
	_spectator_peers.clear()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	server_started.emit()
	return true

func join_server(address: String, port: int = DEFAULT_PORT) -> bool:
	_peer = ENetMultiplayerPeer.new()
	var err = _peer.create_client(address, port)
	if err != OK:
		push_error("Failed to create client: " + str(err))
		return false
	multiplayer.multiplayer_peer = _peer
	_is_server = false
	_is_client = true
	_is_spectator = false
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	return true

func join_as_spectator(address: String, port: int = DEFAULT_PORT) -> bool:
	_peer = ENetMultiplayerPeer.new()
	var err = _peer.create_client(address, port)
	if err != OK:
		push_error("Failed to create spectator client: " + str(err))
		return false
	multiplayer.multiplayer_peer = _peer
	_is_server = false
	_is_client = false
	_is_spectator = true
	multiplayer.connected_to_server.connect(_on_spectator_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	return true

func get_spectator_peers() -> Array:
	return _spectator_peers

func disconnect_peer():
	if _peer != null:
		_peer.close()
	_peer = null
	_is_server = false
	_is_client = false
	_is_spectator = false
	_player_peers.clear()
	_spectator_peers.clear()
	_disconnected_players.clear()
	for timer_key in _reconnect_timers:
		var timer = _reconnect_timers[timer_key]
		if timer is SceneTreeTimer:
			timer.time_left = 0
	_reconnect_timers.clear()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func send_state_to_peer(peer_id: int, state: Dictionary):
	if not is_server():
		return
	_send_state_rpc.rpc_id(peer_id, state)

func broadcast_state(state: Dictionary):
	if not is_server():
		return
	_send_state_rpc.rpc(state)

func send_action(action: Dictionary):
	if is_server():
		action_received.emit(1, action)
	elif is_client():
		_receive_action_rpc.rpc_id(1, multiplayer.get_unique_id(), action)

func broadcast_action_result(result: Dictionary):
	if not is_server():
		return
	_action_result_rpc.rpc(result)

func request_reconnect(match_id: String):
	if not is_client():
		return
	_reconnect_request_rpc.rpc_id(1, match_id, multiplayer.get_unique_id())

func _on_peer_connected(peer_id: int):
	client_connected.emit(peer_id)
	if is_server():
		if _disconnected_players.has(2):
			_handle_reconnect(2, peer_id)
		elif not _player_peers.has(2):
			_player_peers[2] = peer_id
		else:
			_spectator_peers.append(peer_id)

func _on_peer_disconnected(peer_id: int):
	client_disconnected.emit(peer_id)
	if is_server():
		_spectator_peers.erase(peer_id)
		var player_id = get_player_for_peer(peer_id)
		if player_id >= 0:
			_player_peers.erase(player_id)
			_start_reconnect_timer(player_id, peer_id)
			player_disconnected.emit(player_id)

func _on_connected_to_server():
	_player_peers[2] = multiplayer.get_unique_id()
	connection_succeeded.emit()

func _on_spectator_connected():
	_spectator_peers.append(multiplayer.get_unique_id())
	connection_succeeded.emit()

func _on_connection_failed():
	_is_client = false
	connection_failed.emit()

func _on_server_disconnected():
	_is_client = false
	server_disconnected.emit()

func _start_reconnect_timer(player_id: int, old_peer_id: int):
	_disconnected_players[player_id] = {
		"old_peer_id": old_peer_id,
		"disconnect_time": Time.get_ticks_msec()
	}
	var timer = get_tree().create_timer(RECONNECT_TIMEOUT)
	timer.timeout.connect(_on_reconnect_timeout.bind(player_id))
	_reconnect_timers[player_id] = timer

func _on_reconnect_timeout(player_id: int):
	if _disconnected_players.has(player_id):
		_disconnected_players.erase(player_id)
	_reconnect_timers.erase(player_id)
	reconnect_timeout.emit(player_id)

func _handle_reconnect(player_id: int, new_peer_id: int):
	if _disconnected_players.has(player_id):
		_disconnected_players.erase(player_id)
	if _reconnect_timers.has(player_id):
		var timer = _reconnect_timers[player_id]
		if timer is SceneTreeTimer:
			timer.time_left = 0
		_reconnect_timers.erase(player_id)
	_player_peers[player_id] = new_peer_id
	reconnect_allowed.emit(new_peer_id)

@rpc("any_peer", "call_remote", "reliable")
func _receive_action_rpc(peer_id: int, action: Dictionary):
	action_received.emit(peer_id, action)

@rpc("authority", "call_remote", "reliable")
func _send_state_rpc(state: Dictionary):
	state_received.emit(state)

@rpc("authority", "call_remote", "reliable")
func _action_result_rpc(result: Dictionary):
	state_received.emit({"type": "action_result", "data": result})

@rpc("any_peer", "call_remote", "reliable")
func _reconnect_request_rpc(match_id: String, peer_id: int):
	if is_server():
		var player_id = get_player_for_peer(peer_id)
		if player_id < 0:
			for pid in _disconnected_players:
				_handle_reconnect(pid, peer_id)
				break
