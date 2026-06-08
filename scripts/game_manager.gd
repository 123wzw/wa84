extends Node

signal game_started()
signal game_over(winner: int)
signal unit_moved(unit_id: String, from: Vector2i, to: Vector2i)
signal unit_attacked(attacker_id: String, target_id: String, damage: int)
signal unit_healed(healer_id: String, target_id: String, amount: int)
signal skill_used(caster_id: String, skill_type: int, targets: Array)
signal unit_died(unit_id: String)
signal state_updated()
signal action_rejected(reason: String)
signal game_paused(disconnected_team: int)
signal game_resumed()

var _board: Board = null
var _turn_manager: TurnManager = null
var _validator: ActionValidator = null
var _units: Dictionary = {}
var _match_id: String = ""
var _is_game_active: bool = false
var _my_team: int = 0
var _selected_unit_id: String = ""
var _action_log: Array = []
var _game_paused: bool = false
var _disconnected_team: int = 0
var _saved_turn_state: Dictionary = {}
var _ai_mode: bool = false
var _ai_difficulty: int = 1
var _ai_controller = null
var _is_spectating: bool = false

func _ready():
	NetworkManager.action_received.connect(_on_action_received)
	NetworkManager.state_received.connect(_on_state_received)
	NetworkManager.client_connected.connect(_on_client_connected)
	NetworkManager.player_disconnected.connect(on_player_disconnected)
	NetworkManager.reconnect_allowed.connect(_on_reconnect_allowed)
	NetworkManager.reconnect_timeout.connect(_on_reconnect_timeout)

func _process(delta):
	if _ai_mode and _ai_controller != null and _is_game_active and not _game_paused:
		if _turn_manager != null and _turn_manager.get_current_team() == 2:
			var action = _ai_controller.process(delta)
			if action != null:
				_process_action(action, 2)

func get_board() -> Board:
	return _board

func get_turn_manager() -> TurnManager:
	return _turn_manager

func get_unit(unit_id: String) -> Unit:
	if _units.has(unit_id):
		return _units[unit_id]
	return null

func get_my_team() -> int:
	return _my_team

func is_my_turn() -> bool:
	if not _is_game_active or _game_paused:
		return false
	if _turn_manager == null:
		return false
	if _is_spectating:
		return false
	if _ai_mode and _my_team == 1 and _turn_manager.get_current_team() == 2:
		return false
	return _turn_manager.get_current_team() == _my_team

func get_selected_unit() -> Unit:
	if _selected_unit_id == "":
		return null
	return get_unit(_selected_unit_id)

func is_game_active() -> bool:
	return _is_game_active

func is_game_paused() -> bool:
	return _game_paused

func get_disconnected_team() -> int:
	return _disconnected_team

func get_match_id() -> String:
	return _match_id

func get_action_log() -> Array:
	return _action_log

func is_ai_mode() -> bool:
	return _ai_mode

func get_ai_difficulty() -> int:
	return _ai_difficulty

func is_spectating() -> bool:
	return _is_spectating

func init_game():
	_board = Board.new()
	_turn_manager = TurnManager.new()
	_validator = ActionValidator.new()
	_validator.set_board(_board)
	_units.clear()
	_action_log.clear()
	_match_id = _generate_match_id()
	_setup_units()
	_turn_manager.start_game()
	_is_game_active = true
	_ai_mode = false
	_is_spectating = false
	game_started.emit()
	_broadcast_game_state()

func init_ai_game(difficulty: int):
	_board = Board.new()
	_turn_manager = TurnManager.new()
	_validator = ActionValidator.new()
	_validator.set_board(_board)
	_units.clear()
	_action_log.clear()
	_match_id = _generate_match_id()
	_setup_units()
	_turn_manager.start_game()
	_is_game_active = true
	_ai_mode = true
	_ai_difficulty = clampi(difficulty, 0, 2)
	_is_spectating = false
	_my_team = 1
	_ai_controller = AIController.new()
	_ai_controller.setup(2, _ai_difficulty, _board, _units, _validator)
	game_started.emit()
	_broadcast_game_state()

func init_spectate():
	_is_spectating = true
	_my_team = 0

func _generate_match_id() -> String:
	return str(Time.get_ticks_msec()) + "_" + str(randi() % 10000)

func _setup_units():
	var p1_setup = [
		{"type": UnitData.UnitType.INFANTRY, "pos": Vector2i(1, 7)},
		{"type": UnitData.UnitType.ARCHER, "pos": Vector2i(2, 6)},
		{"type": UnitData.UnitType.CAVALRY, "pos": Vector2i(5, 7)},
		{"type": UnitData.UnitType.MAGE, "pos": Vector2i(6, 6)},
		{"type": UnitData.UnitType.HEALER, "pos": Vector2i(3, 6)}
	]
	var p2_setup = [
		{"type": UnitData.UnitType.INFANTRY, "pos": Vector2i(6, 0)},
		{"type": UnitData.UnitType.ARCHER, "pos": Vector2i(5, 1)},
		{"type": UnitData.UnitType.CAVALRY, "pos": Vector2i(2, 0)},
		{"type": UnitData.UnitType.MAGE, "pos": Vector2i(1, 1)},
		{"type": UnitData.UnitType.HEALER, "pos": Vector2i(4, 1)}
	]
	for i in range(p1_setup.size()):
		var info = p1_setup[i]
		var unit = Unit.new()
		var uid = "p1_" + str(i)
		unit.setup(info.type, 1, uid)
		_units[uid] = unit
		_board.set_unit_at(info.pos.x, info.pos.y, unit)
	for i in range(p2_setup.size()):
		var info = p2_setup[i]
		var unit = Unit.new()
		var uid = "p2_" + str(i)
		unit.setup(info.type, 2, uid)
		_units[uid] = unit
		_board.set_unit_at(info.pos.x, info.pos.y, unit)

func request_move(unit_id: String, target_x: int, target_y: int):
	var action = {
		"type": "move",
		"unit_id": unit_id,
		"target_x": target_x,
		"target_y": target_y
	}
	if _ai_mode:
		_process_action(action, _my_team)
	else:
		NetworkManager.send_action(action)

func request_attack(attacker_id: String, target_x: int, target_y: int):
	var action = {
		"type": "attack",
		"unit_id": attacker_id,
		"target_x": target_x,
		"target_y": target_y
	}
	if _ai_mode:
		_process_action(action, _my_team)
	else:
		NetworkManager.send_action(action)

func request_skill(caster_id: String, target_x: int, target_y: int):
	var action = {
		"type": "skill",
		"unit_id": caster_id,
		"target_x": target_x,
		"target_y": target_y
	}
	if _ai_mode:
		_process_action(action, _my_team)
	else:
		NetworkManager.send_action(action)

func request_end_turn():
	var action = {
		"type": "end_turn"
	}
	if _ai_mode:
		_process_action(action, _my_team)
	else:
		NetworkManager.send_action(action)

func _on_action_received(peer_id: int, action: Dictionary):
	if not NetworkManager.is_server():
		return
	var action_type = action.get("type", "")
	if action_type == "request_state":
		if _is_game_active:
			var state = _serialize_full_state()
			NetworkManager.send_state_to_peer(peer_id, state)
		return
	if not _is_game_active:
		return
	if _game_paused:
		action_rejected.emit("游戏暂停中，等待对手重连")
		return
	var player_id = NetworkManager.get_player_for_peer(peer_id)
	if player_id < 0:
		action_rejected.emit("Unknown player")
		return
	if _turn_manager.get_current_team() != player_id:
		action_rejected.emit("Not your turn")
		return
	_process_action(action, player_id)

func _process_action(action: Dictionary, player_id: int):
	var action_type = action.get("type", "")
	match action_type:
		"move":
			_process_move(action, player_id)
		"attack":
			_process_attack(action, player_id)
		"skill":
			_process_skill(action, player_id)
		"end_turn":
			_process_end_turn(action, player_id)
		_:
			action_rejected.emit("Unknown action type")

func _process_move(action: Dictionary, player_id: int):
	var unit_id = action.get("unit_id", "")
	var unit = get_unit(unit_id)
	if unit == null or unit.team_id != player_id:
		action_rejected.emit("Invalid unit")
		return
	var target_x = int(action.get("target_x", -1))
	var target_y = int(action.get("target_y", -1))
	var result = _validator.validate_move(unit, target_x, target_y)
	if not result.valid:
		action_rejected.emit(result.reason)
		return
	var from = _board.find_unit_pos(unit)
	_board.move_unit(from.x, from.y, target_x, target_y)
	unit.has_moved = true
	_turn_manager.mark_unit_moved(unit_id)
	_log_action(action)
	_broadcast_game_state()
	unit_moved.emit(unit_id, from, Vector2i(target_x, target_y))

func _process_attack(action: Dictionary, player_id: int):
	var unit_id = action.get("unit_id", "")
	var unit = get_unit(unit_id)
	if unit == null or unit.team_id != player_id:
		action_rejected.emit("Invalid unit")
		return
	var target_x = int(action.get("target_x", -1))
	var target_y = int(action.get("target_y", -1))
	var result = _validator.validate_attack(unit, target_x, target_y)
	if not result.valid:
		action_rejected.emit(result.reason)
		return
	var target = result.target
	var damage = target.take_damage(unit.attack)
	unit.has_acted = true
	_turn_manager.mark_unit_acted(unit_id)
	if not target.is_alive:
		_board.remove_unit(target)
		unit_died.emit(target.unit_id)
	_log_action(action)
	_log_action({"type": "damage", "attacker": unit_id, "target": target.unit_id, "damage": damage})
	_check_game_over()
	_broadcast_game_state()
	unit_attacked.emit(unit_id, target.unit_id, damage)

func _process_skill(action: Dictionary, player_id: int):
	var unit_id = action.get("unit_id", "")
	var unit = get_unit(unit_id)
	if unit == null or unit.team_id != player_id:
		action_rejected.emit("Invalid unit")
		return
	var target_x = int(action.get("target_x", -1))
	var target_y = int(action.get("target_y", -1))
	var result = _validator.validate_skill(unit, target_x, target_y)
	if not result.valid:
		action_rejected.emit(result.reason)
		return
	_execute_skill(unit, result)
	unit.has_acted = true
	_turn_manager.mark_unit_acted(unit_id)
	unit.use_skill()
	_log_action(action)
	_check_game_over()
	_broadcast_game_state()

func _execute_skill(caster: Unit, result: Dictionary):
	match caster.skill_type:
		UnitData.SkillType.FIREBALL:
			var targets = result.get("aoe_targets", [])
			for target in targets:
				var damage = target.take_damage(caster.attack + 10)
				if not target.is_alive:
					_board.remove_unit(target)
					unit_died.emit(target.unit_id)
			skill_used.emit(caster.unit_id, caster.skill_type, targets)
		UnitData.SkillType.HEAL:
			var target = result.get("target", null)
			if target != null:
				var healed = target.heal(30)
				unit_healed.emit(caster.unit_id, target.unit_id, healed)
			skill_used.emit(caster.unit_id, caster.skill_type, [target])
		UnitData.SkillType.SHIELD_WALL:
			caster.apply_status("shield_wall", 2)
			skill_used.emit(caster.unit_id, caster.skill_type, [caster])
		UnitData.SkillType.SCATTER_SHOT:
			var targets = result.get("scatter_targets", [])
			for target in targets:
				var damage = target.take_damage(caster.attack)
				if not target.is_alive:
					_board.remove_unit(target)
					unit_died.emit(target.unit_id)
			skill_used.emit(caster.unit_id, caster.skill_type, targets)
		UnitData.SkillType.CHARGE:
			var target = result.get("target", null)
			var charge_from = result.get("charge_from", Vector2i(-1, -1))
			if target != null and charge_from.x >= 0:
				var target_pos = _board.find_unit_pos(target)
				if target_pos.x >= 0:
					var dir_x = sign(target_pos.x - charge_from.x)
					var dir_y = sign(target_pos.y - charge_from.y)
					var adj_x = target_pos.x - dir_x
					var adj_y = target_pos.y - dir_y
					if _board.get_unit_at(adj_x, adj_y) == null and _board.is_valid_pos(adj_x, adj_y):
						_board.move_unit(charge_from.x, charge_from.y, adj_x, adj_y)
					var damage = target.take_damage(caster.attack + 10)
					if not target.is_alive:
						_board.remove_unit(target)
						unit_died.emit(target.unit_id)
			skill_used.emit(caster.unit_id, caster.skill_type, [target])

func _process_end_turn(_action: Dictionary, _player_id: int):
	var all_units = _board.get_all_units(_turn_manager.get_current_team())
	for unit in all_units:
		unit.reset_turn()
	_turn_manager.force_end_turn()
	_log_action({"type": "end_turn", "team": _player_id})
	if _ai_mode and _ai_controller != null:
		_ai_controller.setup(2, _ai_difficulty, _board, _units, _validator)
		if _turn_manager.get_current_team() == 2:
			_ai_controller.on_turn_start()
	_broadcast_game_state()

func _check_game_over():
	var p1_alive = _board.get_all_units(1).size()
	var p2_alive = _board.get_all_units(2).size()
	if p1_alive == 0:
		_is_game_active = false
		DbManager.save_match_result(_match_id, 2, _action_log)
		game_over.emit(2)
	elif p2_alive == 0:
		_is_game_active = false
		DbManager.save_match_result(_match_id, 1, _action_log)
		game_over.emit(1)

func _broadcast_game_state():
	if _ai_mode:
		state_updated.emit()
		return
	if not NetworkManager.is_server():
		return
	var state = _serialize_full_state()
	NetworkManager.broadcast_state(state)
	for spec_peer in NetworkManager.get_spectator_peers():
		NetworkManager.send_state_to_peer(spec_peer, state)

func _on_state_received(state: Dictionary):
	if NetworkManager.is_server():
		return
	_deserialize_full_state(state)
	state_updated.emit()

func _serialize_full_state() -> Dictionary:
	return {
		"type": "full_state",
		"match_id": _match_id,
		"board": _board.serialize(),
		"turn": _turn_manager.serialize(),
		"units": _serialize_units(),
		"is_active": _is_game_active,
		"game_paused": _game_paused,
		"disconnected_team": _disconnected_team
	}

func _deserialize_full_state(state: Dictionary):
	if state.get("type", "") != "full_state":
		return
	_match_id = state.get("match_id", _match_id)
	if _board == null:
		_board = Board.new()
	_board.deserialize(state.get("board", {}))
	if _turn_manager == null:
		_turn_manager = TurnManager.new()
	_turn_manager.deserialize(state.get("turn", {}))
	_deserialize_units(state.get("units", {}))
	_is_game_active = state.get("is_active", true)
	_game_paused = state.get("game_paused", false)
	_disconnected_team = state.get("disconnected_team", 0)

func _serialize_units() -> Dictionary:
	var data: Dictionary = {}
	for uid in _units:
		data[uid] = _units[uid].serialize()
	return data

func _deserialize_units(data: Dictionary):
	_units.clear()
	for uid in data:
		var unit = Unit.new()
		unit.deserialize(data[uid])
		_units[uid] = unit
	for y in range(Board.GRID_SIZE):
		for x in range(Board.GRID_SIZE):
			var board_unit = _board.get_unit_at(x, y)
			if board_unit != null:
				if _units.has(board_unit.unit_id):
					_board.set_unit_at(x, y, _units[board_unit.unit_id])

func _log_action(action: Dictionary):
	var entry = action.duplicate()
	entry["timestamp"] = Time.get_ticks_msec()
	entry["turn"] = _turn_manager.turn_number
	_action_log.append(entry)

func _on_client_connected(peer_id: int):
	if NetworkManager.is_server():
		if NetworkManager.get_player_for_peer(peer_id) == 2:
			_my_team = 1
			if _is_game_active:
				var state = _serialize_full_state()
				NetworkManager.send_state_to_peer(peer_id, state)
		elif peer_id in NetworkManager.get_spectator_peers():
			if _is_game_active:
				var state = _serialize_full_state()
				NetworkManager.send_state_to_peer(peer_id, state)

func _on_reconnect_allowed(peer_id: int):
	if NetworkManager.is_server() and _is_game_active:
		_game_paused = false
		_disconnected_team = 0
		_restore_turn_state()
		var state = _serialize_full_state()
		NetworkManager.broadcast_state(state)
		game_resumed.emit()

func _on_reconnect_timeout(player_id: int):
	if _is_game_active:
		_game_paused = false
		_disconnected_team = 0
		var winner = 1 if player_id == 2 else 2
		_is_game_active = false
		DbManager.save_match_result(_match_id, winner, _action_log)
		game_over.emit(winner)

func on_player_disconnected(player_id: int):
	if not _is_game_active or not NetworkManager.is_server():
		return
	_game_paused = true
	_disconnected_team = player_id
	_save_turn_state()
	var state = _serialize_full_state()
	NetworkManager.broadcast_state(state)
	game_paused.emit(player_id)

func _save_turn_state():
	_saved_turn_state = {
		"current_team": _turn_manager.get_current_team(),
		"current_phase": _turn_manager.get_current_phase(),
		"turn_number": _turn_manager.turn_number,
		"units_moved": _turn_manager._units_moved_this_turn.duplicate(),
		"units_acted": _turn_manager._units_acted_this_turn.duplicate(),
		"unit_has_moved": {},
		"unit_has_acted": {}
	}
	for uid in _units:
		var u = _units[uid]
		_saved_turn_state["unit_has_moved"][uid] = u.has_moved
		_saved_turn_state["unit_has_acted"][uid] = u.has_acted

func _restore_turn_state():
	if _saved_turn_state.is_empty():
		return
	_turn_manager.current_team = _saved_turn_state.get("current_team", 1)
	_turn_manager.current_phase = _saved_turn_state.get("current_phase", 0)
	_turn_manager.turn_number = _saved_turn_state.get("turn_number", 1)
	_turn_manager._units_moved_this_turn = _saved_turn_state.get("units_moved", {})
	_turn_manager._units_acted_this_turn = _saved_turn_state.get("units_acted", {})
	var has_moved_map = _saved_turn_state.get("unit_has_moved", {})
	var has_acted_map = _saved_turn_state.get("unit_has_acted", {})
	for uid in _units:
		if has_moved_map.has(uid):
			_units[uid].has_moved = has_moved_map[uid]
		if has_acted_map.has(uid):
			_units[uid].has_acted = has_acted_map[uid]
	_saved_turn_state.clear()

func set_my_team(team: int):
	_my_team = team

func send_full_state_to_peer(peer_id: int):
	if NetworkManager.is_server() and _is_game_active:
		var state = _serialize_full_state()
		NetworkManager.send_state_to_peer(peer_id, state)

func select_unit(unit_id: String):
	_selected_unit_id = unit_id

func deselect_unit():
	_selected_unit_id = ""
