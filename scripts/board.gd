class_name Board

const GRID_SIZE = 8

var _cells: Array = []

func _init():
	_cells.clear()
	for y in range(GRID_SIZE):
		var row: Array = []
		for x in range(GRID_SIZE):
			row.append(null)
		_cells.append(row)

func get_unit_at(x: int, y: int):
	if not _is_valid_pos(x, y):
		return null
	return _cells[y][x]

func set_unit_at(x: int, y: int, unit) -> bool:
	if not _is_valid_pos(x, y):
		return false
	_cells[y][x] = unit
	return true

func clear_cell(x: int, y: int) -> bool:
	if not _is_valid_pos(x, y):
		return false
	_cells[y][x] = null
	return true

func move_unit(from_x: int, from_y: int, to_x: int, to_y: int) -> bool:
	if not _is_valid_pos(from_x, from_y) or not _is_valid_pos(to_x, to_y):
		return false
	var unit = _cells[from_y][from_x]
	if unit == null:
		return false
	if _cells[to_y][to_x] != null:
		return false
	_cells[from_y][from_x] = null
	_cells[to_y][to_x] = unit
	return true

func remove_unit(unit) -> bool:
	for y in range(GRID_SIZE):
		for x in range(GRID_SIZE):
			if _cells[y][x] == unit:
				_cells[y][x] = null
				return true
	return false

func find_unit_pos(unit) -> Vector2i:
	for y in range(GRID_SIZE):
		for x in range(GRID_SIZE):
			if _cells[y][x] == unit:
				return Vector2i(x, y)
	return Vector2i(-1, -1)

func get_all_units(team_id: int = -1) -> Array:
	var result: Array = []
	for y in range(GRID_SIZE):
		for x in range(GRID_SIZE):
			var u = _cells[y][x]
			if u != null:
				if team_id == -1 or u.team_id == team_id:
					result.append(u)
	return result

func get_movable_cells(unit) -> Array:
	var pos = find_unit_pos(unit)
	if pos.x == -1:
		return []
	var stats = UnitData.get_stats(unit.unit_type)
	var move_range = stats["move_range"]
	if unit.has_status("immobilized"):
		return [pos]
	var visited: Dictionary = {}
	var queue: Array = [{"pos": pos, "dist": 0}]
	visited[pos] = true
	var result: Array = [pos]
	while queue.size() > 0:
		var current = queue.pop_front()
		if current.dist >= move_range:
			continue
		var neighbors = _get_neighbors(current.pos.x, current.pos.y)
		for n in neighbors:
			if not visited.has(n):
				visited[n] = true
				var occupant = get_unit_at(n.x, n.y)
				if occupant == null:
					result.append(n)
					queue.append({"pos": n, "dist": current.dist + 1})
				elif occupant.team_id == unit.team_id:
					queue.append({"pos": n, "dist": current.dist + 1})
	return result

func get_attackable_cells(unit) -> Array:
	var pos = find_unit_pos(unit)
	if pos.x == -1:
		return []
	var stats = UnitData.get_stats(unit.unit_type)
	var attack_range = stats["attack_range"]
	var result: Array = []
	for y in range(GRID_SIZE):
		for x in range(GRID_SIZE):
			var dist = absi(x - pos.x) + absi(y - pos.y)
			if dist >= 1 and dist <= attack_range:
				var target = get_unit_at(x, y)
				if target != null and target.team_id != unit.team_id:
					result.append(Vector2i(x, y))
	return result

func get_skill_targets(unit) -> Array:
	var pos = find_unit_pos(unit)
	if pos.x == -1:
		return []
	var stats = UnitData.get_stats(unit.unit_type)
	var skill_type = stats["skill_type"]
	var result: Array = []
	match skill_type:
		UnitData.SkillType.FIREBALL:
			for y in range(GRID_SIZE):
				for x in range(GRID_SIZE):
					var dist = absi(x - pos.x) + absi(y - pos.y)
					if dist >= 1 and dist <= stats["attack_range"]:
						result.append(Vector2i(x, y))
		UnitData.SkillType.HEAL:
			for y in range(GRID_SIZE):
				for x in range(GRID_SIZE):
					var dist = absi(x - pos.x) + absi(y - pos.y)
					if dist >= 1 and dist <= stats["attack_range"]:
						var target = get_unit_at(x, y)
						if target != null and target.team_id == unit.team_id and target.current_hp < target.max_hp:
							result.append(Vector2i(x, y))
		UnitData.SkillType.SCATTER_SHOT:
			for y in range(GRID_SIZE):
				for x in range(GRID_SIZE):
					var dist = absi(x - pos.x) + absi(y - pos.y)
					if dist >= 1 and dist <= stats["attack_range"]:
						var target = get_unit_at(x, y)
						if target != null and target.team_id != unit.team_id and target.is_alive:
							result.append(Vector2i(x, y))
			if result.is_empty():
				for y in range(GRID_SIZE):
					for x in range(GRID_SIZE):
						var dist = absi(x - pos.x) + absi(y - pos.y)
						if dist >= 1 and dist <= stats["attack_range"]:
							result.append(Vector2i(x, y))
		_:
			result = get_attackable_cells(unit)
	return result

func serialize() -> Dictionary:
	var data: Dictionary = {}
	for y in range(GRID_SIZE):
		for x in range(GRID_SIZE):
			var u = _cells[y][x]
			if u != null:
				data[str(x) + "," + str(y)] = u.serialize()
	return data

func deserialize(data: Dictionary):
	_cells.clear()
	for y in range(GRID_SIZE):
		var row: Array = []
		for x in range(GRID_SIZE):
			row.append(null)
		_cells.append(row)
	for key in data:
		var parts = key.split(",")
		var x = int(parts[0])
		var y = int(parts[1])
		var unit_data = data[key]
		var unit = Unit.new()
		unit.deserialize(unit_data)
		_cells[y][x] = unit

func is_valid_pos(x: int, y: int) -> bool:
	return x >= 0 and x < GRID_SIZE and y >= 0 and y < GRID_SIZE

func _is_valid_pos(x: int, y: int) -> bool:
	return is_valid_pos(x, y)

func _get_neighbors(x: int, y: int) -> Array:
	var result: Array = []
	var offsets = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for offset in offsets:
		var nx = x + offset.x
		var ny = y + offset.y
		if _is_valid_pos(nx, ny):
			result.append(Vector2i(nx, ny))
	return result
