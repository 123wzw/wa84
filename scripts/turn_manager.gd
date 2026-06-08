class_name TurnManager

signal turn_changed(team_id: int, phase: int)
signal turn_ended(team_id: int)

var current_team: int = 1
var current_phase: int = UnitData.TurnPhase.MOVE
var turn_number: int = 1
var _units_moved_this_turn: Dictionary = {}
var _units_acted_this_turn: Dictionary = {}

func start_game():
	current_team = 1
	current_phase = UnitData.TurnPhase.MOVE
	turn_number = 1
	_units_moved_this_turn.clear()
	_units_acted_this_turn.clear()

func get_current_team() -> int:
	return current_team

func get_current_phase() -> int:
	return current_phase

func advance_phase():
	match current_phase:
		UnitData.TurnPhase.MOVE:
			current_phase = UnitData.TurnPhase.ATTACK
		UnitData.TurnPhase.ATTACK:
			current_phase = UnitData.TurnPhase.END
		UnitData.TurnPhase.END:
			end_turn()

func can_unit_move(unit) -> bool:
	if unit.team_id != current_team:
		return false
	if unit.has_moved or unit.has_acted:
		return false
	return current_phase == UnitData.TurnPhase.MOVE or current_phase == UnitData.TurnPhase.ATTACK

func can_unit_attack(unit) -> bool:
	if unit.team_id != current_team:
		return false
	if unit.has_acted:
		return false
	return current_phase == UnitData.TurnPhase.ATTACK or current_phase == UnitData.TurnPhase.MOVE

func can_unit_use_skill(unit) -> bool:
	return can_unit_attack(unit) and unit.can_use_skill()

func mark_unit_moved(unit_id: String):
	_units_moved_this_turn[unit_id] = true

func mark_unit_acted(unit_id: String):
	_units_acted_this_turn[unit_id] = true

func end_turn():
	turn_ended.emit(current_team)
	current_team = 2 if current_team == 1 else 1
	if current_team == 1:
		turn_number += 1
	current_phase = UnitData.TurnPhase.MOVE
	_units_moved_this_turn.clear()
	_units_acted_this_turn.clear()
	turn_changed.emit(current_team, current_phase)

func force_end_turn():
	current_phase = UnitData.TurnPhase.END
	end_turn()

func serialize() -> Dictionary:
	return {
		"current_team": current_team,
		"current_phase": current_phase,
		"turn_number": turn_number,
		"units_moved": _units_moved_this_turn.duplicate(),
		"units_acted": _units_acted_this_turn.duplicate()
	}

func deserialize(data: Dictionary):
	current_team = data.get("current_team", 1)
	current_phase = data.get("current_phase", 0)
	turn_number = data.get("turn_number", 1)
	_units_moved_this_turn = data.get("units_moved", {})
	_units_acted_this_turn = data.get("units_acted", {})
