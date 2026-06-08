class_name AIController

enum FSMState { IDLE, EVALUATE, MOVE, ATTACK, END_TURN }

var _state: int = FSMState.IDLE
var _team_id: int = 2
var _difficulty: int = 1
var _board: Board = null
var _units: Dictionary = {}
var _validator: ActionValidator = null
var _action_queue: Array = []
var _thinking: bool = false
var _turn_started: bool = false

const DIFFICULTY_DEPTH = [1, 2, 3]
const DIFFICULTY_RANDOMNESS = [0.4, 0.15, 0.0]
const ACTION_DELAY = 0.6

var _delay_timer: float = 0.0
var _pending_action: Dictionary = {}

func setup(team_id: int, difficulty: int, board: Board, units: Dictionary, validator: ActionValidator):
	_team_id = team_id
	_difficulty = clampi(difficulty, 0, 2)
	_board = board
	_units = units
	_validator = validator
	_state = FSMState.IDLE
	_action_queue.clear()
	_thinking = false

func on_turn_start():
	_state = FSMState.EVALUATE
	_turn_started = true
	_action_queue.clear()
	_thinking = false
	_delay_timer = 0.0
	_pending_action = {}

func process(delta: float):
	if not _turn_started:
		return null
	if _thinking:
		return null
	if _pending_action.has("type"):
		_delay_timer -= delta
		if _delay_timer <= 0.0:
			var action = _pending_action.duplicate()
			_pending_action = {}
			return action
		return null
	match _state:
		FSMState.IDLE:
			pass
		FSMState.EVALUATE:
			_evaluate_and_plan()
		FSMState.MOVE:
			_process_move_phase()
		FSMState.ATTACK:
			_process_attack_phase()
		FSMState.END_TURN:
			_turn_started = false
			_state = FSMState.IDLE
			return {"type": "end_turn"}
	return null

func _evaluate_and_plan():
	_action_queue.clear()
	var my_units = _get_my_units()
	if my_units.is_empty():
		_state = FSMState.END_TURN
		return
	var plan = _generate_action_plan(my_units)
	_action_queue = plan
	_state = FSMState.MOVE

func _get_my_units() -> Array:
	var result: Array = []
	for uid in _units:
		var u = _units[uid]
		if u.team_id == _team_id and u.is_alive:
			result.append(u)
	return result

func _generate_action_plan(my_units: Array) -> Array:
	var search_depth = DIFFICULTY_DEPTH[_difficulty]
	var plan: Array = []
	var simulated_units = _clone_units()
	var simulated_board = _clone_board_with_units(simulated_units)
	for unit in my_units:
		var unit_data = _find_sim_unit(simulated_units, unit.unit_id)
		if unit_data == null or not unit_data.is_alive:
			continue
		var move_action = _find_best_move(unit_data, simulated_board, simulated_units, search_depth)
		if move_action != null:
			_apply_sim_move(unit_data, move_action, simulated_board)
			plan.append(move_action)
		var attack_action = _find_best_attack(unit_data, simulated_board, simulated_units, search_depth)
		if attack_action != null:
			_apply_sim_attack(unit_data, attack_action, simulated_board, simulated_units)
			plan.append(attack_action)
		unit_data.has_moved = true
		unit_data.has_acted = true
	return plan

func _find_best_move(unit, board: Board, units: Dictionary, depth: int) -> Dictionary:
	var movable = board.get_movable_cells(unit)
	if movable.size() <= 1:
		return {}
	var best_pos = board.find_unit_pos(unit)
	var best_score = -999999.0
	var randomness = DIFFICULTY_RANDOMNESS[_difficulty]
	for cell in movable:
		if cell == best_pos:
			continue
		var score = _evaluate_position(unit, cell, board, units, depth)
		score += randf() * randomness * 100.0
		if score > best_score:
			best_score = score
			best_pos = cell
	if best_pos == board.find_unit_pos(unit):
		return {}
	return {
		"type": "move",
		"unit_id": unit.unit_id,
		"target_x": best_pos.x,
		"target_y": best_pos.y
	}

func _find_best_attack(unit, board: Board, units: Dictionary, depth: int) -> Dictionary:
	var attackable = board.get_attackable_cells(unit)
	var skill_targets: Array = []
	if unit.can_use_skill():
		skill_targets = board.get_skill_targets(unit)
	var best_action: Dictionary = {}
	var best_score = -999999.0
	var randomness = DIFFICULTY_RANDOMNESS[_difficulty]
	for cell in attackable:
		var target = board.get_unit_at(cell.x, cell.y)
		if target != null:
			var score = _evaluate_attack(unit, target, board, units, depth)
			score += randf() * randomness * 50.0
			if score > best_score:
				best_score = score
				best_action = {
					"type": "attack",
					"unit_id": unit.unit_id,
					"target_x": cell.x,
					"target_y": cell.y
				}
	if unit.can_use_skill() and not skill_targets.is_empty():
		var best_skill: Dictionary = {}
		var best_skill_score = -999999.0
		for cell in skill_targets:
			var score = _evaluate_skill_at(unit, cell, board, units, depth)
			score += randf() * randomness * 50.0
			if score > best_skill_score:
				best_skill_score = score
				best_skill = {
					"type": "skill",
					"unit_id": unit.unit_id,
					"target_x": cell.x,
					"target_y": cell.y
				}
		if not best_skill.is_empty() and best_skill_score > best_score:
			best_action = best_skill
	return best_action

func _evaluate_position(unit, target_pos: Vector2i, board: Board, units: Dictionary, depth: int) -> float:
	var score = 0.0
	var enemies = _get_enemies(units)
	var nearest_enemy_dist = 999
	for enemy in enemies:
		var epos = board.find_unit_pos(enemy)
		if epos.x < 0:
			continue
		var dist = absi(target_pos.x - epos.x) + absi(target_pos.y - epos.y)
		nearest_enemy_dist = mini(nearest_enemy_dist, dist)
		if dist <= unit.attack_range:
			score += 30.0
			if unit.can_use_skill():
				score += 15.0
		var threat = _estimate_threat(enemy, unit, dist)
		score -= threat * 0.5
	score -= nearest_enemy_dist * 2.0
	var allies = _get_allies(units)
	for ally in allies:
		if ally.unit_id == unit.unit_id:
			continue
		var apos = board.find_unit_pos(ally)
		if apos.x < 0:
			continue
		var adist = absi(target_pos.x - apos.x) + absi(target_pos.y - apos.y)
		if adist <= 3:
			score += 5.0
	if unit.has_status("immobilized"):
		score -= 50.0
	if depth > 1:
		score += _minimax_position(unit, target_pos, board, units, depth - 1) * 0.3
	return score

func _evaluate_attack(attacker, target, board: Board, units: Dictionary, depth: int) -> float:
	var score = 0.0
	var estimated_dmg = maxi(attacker.attack - target.defense, 1)
	var hp_ratio = float(estimated_dmg) / float(target.max_hp)
	score += estimated_dmg * 2.0
	if target.current_hp <= estimated_dmg:
		score += 200.0
	if target.unit_type == UnitData.UnitType.MAGE or target.unit_type == UnitData.UnitType.HEALER:
		score += 40.0
	if attacker.current_hp < attacker.max_hp * 0.3:
		score -= 20.0
	if depth > 1:
		score += _minimax_attack(attacker, target, board, units, depth - 1) * 0.3
	return score

func _evaluate_skill_at(unit, cell: Vector2i, board: Board, units: Dictionary, depth: int) -> float:
	var score = 0.0
	match unit.skill_type:
		UnitData.SkillType.FIREBALL:
			var offsets = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
			for offset in offsets:
				var nx = cell.x + offset.x
				var ny = cell.y + offset.y
				var target = board.get_unit_at(nx, ny)
				if target != null and target.team_id != unit.team_id:
					score += (unit.attack + 10) * 2.0
					if target.current_hp <= unit.attack + 10:
						score += 150.0
		UnitData.SkillType.SCATTER_SHOT:
			var pos = board.find_unit_pos(unit)
			for y in range(Board.GRID_SIZE):
				for x in range(Board.GRID_SIZE):
					var d = absi(x - pos.x) + absi(y - pos.y)
					if d >= 1 and d <= unit.attack_range:
						var target = board.get_unit_at(x, y)
						if target != null and target.team_id != unit.team_id:
							score += unit.attack * 1.5
							if target.current_hp <= unit.attack:
								score += 100.0
		UnitData.SkillType.HEAL:
			var target = board.get_unit_at(cell.x, cell.y)
			if target != null and target.team_id == unit.team_id:
				var heal_pct = 30.0 / float(target.max_hp)
				score += 30.0 * heal_pct * 3.0
				if target.current_hp < target.max_hp * 0.4:
					score += 80.0
		UnitData.SkillType.SHIELD_WALL:
			score += 60.0
			if unit.current_hp < unit.max_hp * 0.5:
				score += 40.0
		UnitData.SkillType.CHARGE:
			var target = board.get_unit_at(cell.x, cell.y)
			if target != null and target.team_id != unit.team_id:
				score += (unit.attack + 10) * 2.0
				if target.current_hp <= unit.attack + 10:
					score += 150.0
	return score

func _estimate_threat(enemy, unit, dist: int) -> float:
	var threat = 0.0
	if dist <= enemy.attack_range:
		threat += float(enemy.attack) * 1.5
		if enemy.can_use_skill():
			threat += float(enemy.attack) * 0.5
	elif dist <= enemy.attack_range + enemy.move_range:
		threat += float(enemy.attack) * 0.5
	return threat

func _minimax_position(unit, target_pos: Vector2i, board: Board, units: Dictionary, depth: int) -> float:
	var score = 0.0
	var enemies = _get_enemies(units)
	for enemy in enemies:
		var epos = board.find_unit_pos(enemy)
		if epos.x < 0:
			continue
		var best_threat = 0.0
		for oy in range(-1, 2):
			for ox in range(-1, 2):
				var ex = epos.x + ox
				var ey = epos.y + oy
				if board.is_valid_pos(ex, ey):
					var d = absi(target_pos.x - ex) + absi(target_pos.y - ey)
					if d <= enemy.attack_range:
						best_threat = maxf(best_threat, float(enemy.attack))
		score -= best_threat
	return score

func _minimax_attack(attacker, target, board: Board, units: Dictionary, depth: int) -> float:
	var score = 0.0
	var allies = _get_allies(units)
	for ally in allies:
		if ally.unit_id == attacker.unit_id:
			continue
		var apos = board.find_unit_pos(ally)
		if apos.x < 0:
			continue
		var tpos = board.find_unit_pos(target)
		if tpos.x < 0:
			continue
		var d = absi(apos.x - tpos.x) + absi(apos.y - tpos.y)
		if d <= ally.attack_range:
			score += 20.0
	return score

func _process_move_phase():
	while not _action_queue.is_empty():
		var action = _action_queue[0]
		if action.get("type", "") == "move":
			_action_queue.pop_front()
			_pending_action = action
			_delay_timer = ACTION_DELAY
			return
		else:
			break
	_state = FSMState.ATTACK

func _process_attack_phase():
	while not _action_queue.is_empty():
		var action = _action_queue[0]
		if action.get("type", "") in ["attack", "skill"]:
			_action_queue.pop_front()
			_pending_action = action
			_delay_timer = ACTION_DELAY
			return
		else:
			_action_queue.pop_front()
	_state = FSMState.END_TURN

func _clone_units() -> Dictionary:
	var clones: Dictionary = {}
	for uid in _units:
		var u = _units[uid]
		var clone = Unit.new()
		clone.deserialize(u.serialize())
		clones[uid] = clone
	return clones

func _clone_board_with_units(cloned_units: Dictionary) -> Board:
	var board = Board.new()
	for uid in cloned_units:
		var u = cloned_units[uid]
		var pos = _board.find_unit_pos(_units[uid])
		if pos.x >= 0 and u.is_alive:
			board.set_unit_at(pos.x, pos.y, u)
	return board

func _find_sim_unit(sim_units: Dictionary, unit_id: String):
	return sim_units.get(unit_id, null)

func _apply_sim_move(unit, action: Dictionary, board: Board):
	var from = board.find_unit_pos(unit)
	if from.x >= 0:
		board.move_unit(from.x, from.y, action["target_x"], action["target_y"])

func _apply_sim_attack(unit, action: Dictionary, board: Board, units: Dictionary):
	var target = board.get_unit_at(action.get("target_x", -1), action.get("target_y", -1))
	if target != null:
		target.take_damage(unit.attack)
		if not target.is_alive:
			board.remove_unit(target)

func _get_enemies(units: Dictionary = _units) -> Array:
	var result: Array = []
	for uid in units:
		var u = units[uid]
		if u.team_id != _team_id and u.is_alive:
			result.append(u)
	return result

func _get_allies(units: Dictionary = _units) -> Array:
	var result: Array = []
	for uid in units:
		var u = units[uid]
		if u.team_id == _team_id and u.is_alive:
			result.append(u)
	return result

func is_idle() -> bool:
	return _state == FSMState.IDLE and not _turn_started
