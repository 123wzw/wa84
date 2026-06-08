extends Node

enum UnitType { INFANTRY, ARCHER, CAVALRY, MAGE, HEALER }

enum TurnPhase { MOVE, ATTACK, END }

enum SkillType { SHIELD_WALL, SCATTER_SHOT, CHARGE, FIREBALL, HEAL }

var _unit_stats: Dictionary = {}

func _ready():
	_init_unit_stats()

func _init_unit_stats():
	_unit_stats[UnitType.INFANTRY] = {
		"name": "步兵",
		"max_hp": 100,
		"attack": 20,
		"defense": 10,
		"move_range": 3,
		"attack_range": 1,
		"skill_type": SkillType.SHIELD_WALL,
		"skill_name": "盾墙",
		"skill_cooldown": 3,
		"color": Color(0.2, 0.6, 0.2)
	}
	_unit_stats[UnitType.ARCHER] = {
		"name": "弓箭手",
		"max_hp": 70,
		"attack": 25,
		"defense": 5,
		"move_range": 2,
		"attack_range": 3,
		"skill_type": SkillType.SCATTER_SHOT,
		"skill_name": "散射",
		"skill_cooldown": 2,
		"color": Color(0.6, 0.4, 0.1)
	}
	_unit_stats[UnitType.CAVALRY] = {
		"name": "骑兵",
		"max_hp": 90,
		"attack": 25,
		"defense": 8,
		"move_range": 5,
		"attack_range": 1,
		"skill_type": SkillType.CHARGE,
		"skill_name": "冲锋",
		"skill_cooldown": 3,
		"color": Color(0.8, 0.2, 0.2)
	}
	_unit_stats[UnitType.MAGE] = {
		"name": "法师",
		"max_hp": 60,
		"attack": 30,
		"defense": 3,
		"move_range": 2,
		"attack_range": 3,
		"skill_type": SkillType.FIREBALL,
		"skill_name": "火球术",
		"skill_cooldown": 3,
		"color": Color(0.4, 0.2, 0.8)
	}
	_unit_stats[UnitType.HEALER] = {
		"name": "治疗师",
		"max_hp": 60,
		"attack": 5,
		"defense": 5,
		"move_range": 2,
		"attack_range": 2,
		"skill_type": SkillType.HEAL,
		"skill_name": "治疗",
		"skill_cooldown": 2,
		"color": Color(0.2, 0.8, 0.8)
	}

func get_stats(unit_type: int) -> Dictionary:
	if _unit_stats.has(unit_type):
		return _unit_stats[unit_type].duplicate()
	push_error("Unknown unit type: " + str(unit_type))
	return {}

func get_unit_name(unit_type: int) -> String:
	var stats = get_stats(unit_type)
	return stats.get("name", "Unknown")

func get_skill_name(unit_type: int) -> String:
	var stats = get_stats(unit_type)
	return stats.get("skill_name", "None")

func get_all_types() -> Array:
	return [UnitType.INFANTRY, UnitType.ARCHER, UnitType.CAVALRY, UnitType.MAGE, UnitType.HEALER]
