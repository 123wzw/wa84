class_name ActionValidator

var _board: Board = null

func set_board(board: Board):
	_board = board

func validate_move(unit, target_x: int, target_y: int) -> Dictionary:
	if _board == null:
		return {"valid": false, "reason": "Board not initialized"}
	var pos = _board.find_unit_pos(unit)
	if pos.x == -1:
		return {"valid": false, "reason": "Unit not on board"}
	if not unit.is_alive:
		return {"valid": false, "reason": "Unit is dead"}
	if unit.has_moved:
		return {"valid": false, "reason": "Unit already moved this turn"}
	var movable = _board.get_movable_cells(unit)
	var target_pos = Vector2i(target_x, target_y)
	var found = false
	for cell in movable:
		if cell == target_pos:
			found = true
			break
	if not found:
		return {"valid": false, "reason": "Target cell out of move range or occupied"}
	var occupant = _board.get_unit_at(target_x, target_y)
	if occupant != null:
		return {"valid": false, "reason": "Cell is occupied"}
	return {"valid": true, "reason": ""}

func validate_attack(attacker, target_x: int, target_y: int) -> Dictionary:
	if _board == null:
		return {"valid": false, "reason": "Board not initialized"}
	if not attacker.is_alive:
		return {"valid": false, "reason": "Attacker is dead"}
	if attacker.has_acted:
		return {"valid": false, "reason": "Unit already acted this turn"}
	var target = _board.get_unit_at(target_x, target_y)
	if target == null:
		return {"valid": false, "reason": "No target at position"}
	if not target.is_alive:
		return {"valid": false, "reason": "Target is already dead"}
	if target.team_id == attacker.team_id:
		return {"valid": false, "reason": "Cannot attack friendly unit"}
	var attackable = _board.get_attackable_cells(attacker)
	var target_pos = Vector2i(target_x, target_y)
	var found = false
	for cell in attackable:
		if cell == target_pos:
			found = true
			break
	if not found:
		return {"valid": false, "reason": "Target out of attack range"}
	return {"valid": true, "reason": "", "target": target}

func validate_skill(caster, target_x: int, target_y: int) -> Dictionary:
	if _board == null:
		return {"valid": false, "reason": "Board not initialized"}
	if not caster.is_alive:
		return {"valid": false, "reason": "Caster is dead"}
	if not caster.can_use_skill():
		return {"valid": false, "reason": "Skill on cooldown or already acted"}
	var skill_targets = _board.get_skill_targets(caster)
	var target_pos = Vector2i(target_x, target_y)
	var found = false
	for cell in skill_targets:
		if cell == target_pos:
			found = true
			break
	if not found:
		return {"valid": false, "reason": "Invalid skill target"}
	var target = _board.get_unit_at(target_x, target_y)
	match caster.skill_type:
		UnitData.SkillType.FIREBALL:
			return _validate_fireball(caster, target_x, target_y)
		UnitData.SkillType.HEAL:
			return _validate_heal(caster, target, target_x, target_y)
		UnitData.SkillType.SHIELD_WALL:
			return _validate_shield_wall(caster)
		UnitData.SkillType.SCATTER_SHOT:
			return _validate_scatter_shot(caster, target_x, target_y)
		UnitData.SkillType.CHARGE:
			return _validate_charge(caster, target, target_x, target_y)
		_:
			return {"valid": false, "reason": "Unknown skill type"}

func _validate_fireball(caster, target_x: int, target_y: int) -> Dictionary:
	var pos = _board.find_unit_pos(caster)
	var dist = absi(target_x - pos.x) + absi(target_y - pos.y)
	if dist < 1 or dist > caster.attack_range:
		return {"valid": false, "reason": "Out of range for fireball"}
	return {"valid": true, "reason": "", "aoe_center": Vector2i(target_x, target_y), "aoe_targets": _get_aoe_targets(target_x, target_y, caster.team_id)}

func _validate_heal(caster, target, target_x: int, target_y: int) -> Dictionary:
	if target == null:
		return {"valid": false, "reason": "No target for heal"}
	if target.team_id != caster.team_id:
		return {"valid": false, "reason": "Can only heal allies"}
	if target.current_hp >= target.max_hp:
		return {"valid": false, "reason": "Target already at full HP"}
	return {"valid": true, "reason": "", "target": target}

func _validate_shield_wall(caster) -> Dictionary:
	if caster.has_status("shield_wall"):
		return {"valid": false, "reason": "Shield wall already active"}
	return {"valid": true, "reason": "", "target": caster}

func _validate_scatter_shot(caster, target_x: int, target_y: int) -> Dictionary:
	var pos = _board.find_unit_pos(caster)
	var dist = absi(target_x - pos.x) + absi(target_y - pos.y)
	if dist < 1 or dist > caster.attack_range:
		return {"valid": false, "reason": "Out of range for scatter shot"}
	var hit_targets: Array = []
	for y in range(Board.GRID_SIZE):
		for x in range(Board.GRID_SIZE):
			var d = absi(x - pos.x) + absi(y - pos.y)
			if d >= 1 and d <= caster.attack_range:
				var unit = _board.get_unit_at(x, y)
				if unit != null and unit.team_id != caster.team_id and unit.is_alive:
					hit_targets.append(unit)
	return {"valid": true, "reason": "", "scatter_targets": hit_targets}

func _validate_charge(caster, target, target_x: int, target_y: int) -> Dictionary:
	if target == null:
		return {"valid": false, "reason": "No target for charge"}
	if target.team_id == caster.team_id:
		return {"valid": false, "reason": "Cannot charge allies"}
	var pos = _board.find_unit_pos(caster)
	var dist = absi(target_x - pos.x) + absi(target_y - pos.y)
	if dist > 2:
		return {"valid": false, "reason": "Target too far for charge"}
	return {"valid": true, "reason": "", "target": target, "charge_from": pos}

func _get_aoe_targets(center_x: int, center_y: int, attacker_team: int) -> Array:
	var targets: Array = []
	var offsets = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for offset in offsets:
		var nx = center_x + offset.x
		var ny = center_y + offset.y
		var unit = _board.get_unit_at(nx, ny)
		if unit != null and unit.team_id != attacker_team:
			targets.append(unit)
	return targets
