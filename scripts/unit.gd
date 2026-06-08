class_name Unit

var unit_id: String = ""
var unit_type: int = UnitData.UnitType.INFANTRY
var team_id: int = 0
var current_hp: int = 100
var max_hp: int = 100
var attack: int = 20
var defense: int = 10
var move_range: int = 3
var attack_range: int = 1
var skill_type: int = UnitData.SkillType.SHIELD_WALL
var skill_cooldown_max: int = 3
var skill_cooldown: int = 0
var has_moved: bool = false
var has_acted: bool = false
var is_alive: bool = true
var status_effects: Dictionary = {}

func _init():
	pass

func setup(type: int, team: int, id: String):
	unit_id = id
	unit_type = type
	team_id = team
	var stats = UnitData.get_stats(type)
	max_hp = stats["max_hp"]
	current_hp = max_hp
	attack = stats["attack"]
	defense = stats["defense"]
	move_range = stats["move_range"]
	attack_range = stats["attack_range"]
	skill_type = stats["skill_type"]
	skill_cooldown_max = stats["skill_cooldown"]
	skill_cooldown = 0

func take_damage(dmg: int) -> int:
	var actual_dmg = maxi(dmg - defense, 1)
	if has_status("shield_wall"):
		actual_dmg = maxi(actual_dmg / 2, 1)
	current_hp -= actual_dmg
	if current_hp <= 0:
		current_hp = 0
		is_alive = false
	return actual_dmg

func heal(amount: int) -> int:
	var healed = mini(amount, max_hp - current_hp)
	current_hp += healed
	return healed

func can_use_skill() -> bool:
	return skill_cooldown <= 0 and not has_acted

func use_skill():
	skill_cooldown = skill_cooldown_max

func reset_turn():
	has_moved = false
	has_acted = false
	if skill_cooldown > 0:
		skill_cooldown -= 1
	var expired: Array = []
	for key in status_effects:
		status_effects[key] -= 1
		if status_effects[key] <= 0:
			expired.append(key)
	for key in expired:
		status_effects.erase(key)

func apply_status(effect_name: String, duration: int):
	status_effects[effect_name] = duration

func has_status(effect_name: String) -> bool:
	return status_effects.has(effect_name)

func serialize() -> Dictionary:
	return {
		"unit_id": unit_id,
		"unit_type": unit_type,
		"team_id": team_id,
		"current_hp": current_hp,
		"max_hp": max_hp,
		"attack": attack,
		"defense": defense,
		"move_range": move_range,
		"attack_range": attack_range,
		"skill_type": skill_type,
		"skill_cooldown_max": skill_cooldown_max,
		"skill_cooldown": skill_cooldown,
		"has_moved": has_moved,
		"has_acted": has_acted,
		"is_alive": is_alive,
		"status_effects": status_effects.duplicate()
	}

func deserialize(data: Dictionary):
	unit_id = data.get("unit_id", "")
	unit_type = data.get("unit_type", 0)
	team_id = data.get("team_id", 0)
	current_hp = data.get("current_hp", 100)
	max_hp = data.get("max_hp", 100)
	attack = data.get("attack", 20)
	defense = data.get("defense", 10)
	move_range = data.get("move_range", 3)
	attack_range = data.get("attack_range", 1)
	skill_type = data.get("skill_type", 0)
	skill_cooldown_max = data.get("skill_cooldown_max", 3)
	skill_cooldown = data.get("skill_cooldown", 0)
	has_moved = data.get("has_moved", false)
	has_acted = data.get("has_acted", false)
	is_alive = data.get("is_alive", true)
	status_effects = data.get("status_effects", {})
