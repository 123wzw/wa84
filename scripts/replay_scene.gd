extends Control

var _replay_actions: Array = []
var _replay_index: int = 0
var _is_playing: bool = false
var _board: Board = null
var _units: Dictionary = {}
var _cell_buttons: Array = []

const CELL_SIZE = 72
const BOARD_OFFSET_X = 240
const BOARD_OFFSET_Y = 60

@onready var _back_btn: Button = $VBox/BackButton
@onready var _match_list: ItemList = $VBox/MatchList
@onready var _play_btn: Button = $VBox/PlayControls/PlayButton
@onready var _step_btn: Button = $VBox/PlayControls/StepButton
@onready var _reset_btn: Button = $VBox/PlayControls/ResetButton
@onready var _speed_slider: HSlider = $VBox/PlayControls/SpeedSlider
@onready var _step_label: Label = $VBox/PlayControls/StepLabel
@onready var _board_container: Control = $BoardContainer

func _ready():
	_back_btn.pressed.connect(_on_back_pressed)
	_play_btn.pressed.connect(_on_play_pressed)
	_step_btn.pressed.connect(_on_step_pressed)
	_reset_btn.pressed.connect(_on_reset_pressed)
	_match_list.item_selected.connect(_on_match_selected)
	_refresh_list()
	_init_board()

func _init_board():
	_board = Board.new()
	_create_board_ui()

func _create_board_ui():
	for child in _board_container.get_children():
		child.queue_free()
	_cell_buttons.clear()
	for y in range(Board.GRID_SIZE):
		var row: Array = []
		for x in range(Board.GRID_SIZE):
			var btn = Button.new()
			btn.position = Vector2(BOARD_OFFSET_X + x * CELL_SIZE, BOARD_OFFSET_Y + y * CELL_SIZE)
			btn.size = Vector2(CELL_SIZE - 2, CELL_SIZE - 2)
			btn.add_theme_font_size_override("font_size", 10)
			btn.disabled = true
			var bg_color = Color(0.9, 0.85, 0.7) if (x + y) % 2 == 0 else Color(0.5, 0.65, 0.35)
			btn.add_theme_color_override("normal", bg_color)
			btn.add_theme_color_override("disabled", bg_color)
			_board_container.add_child(btn)
			row.append(btn)
		_cell_buttons.append(row)

func _refresh_list():
	_match_list.clear()
	var matches = DbManager.get_match_history()
	for m in matches:
		var winner_text = "红方胜" if m.get("winner", 0) == 1 else "蓝方胜"
		_match_list.add_item(m.get("timestamp", "N/A") + " - " + winner_text)

func _on_match_selected(index: int):
	var matches = DbManager.get_match_history()
	if index < 0 or index >= matches.size():
		return
	var m = matches[index]
	_replay_actions = m.get("actions", [])
	_replay_index = 0
	_reset_replay_state()
	_update_board_visuals()
	_step_label.text = "0 / " + str(_replay_actions.size())

func _reset_replay_state():
	_board = Board.new()
	_units.clear()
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

func _on_play_pressed():
	if _replay_actions.is_empty():
		return
	_is_playing = not _is_playing
	_play_btn.text = "暂停" if _is_playing else "播放"
	if _is_playing:
		_play_step()

func _play_step():
	if not _is_playing or _replay_index >= _replay_actions.size():
		_is_playing = false
		_play_btn.text = "播放"
		return
	_apply_action(_replay_actions[_replay_index])
	_replay_index += 1
	_step_label.text = str(_replay_index) + " / " + str(_replay_actions.size())
	_update_board_visuals()
	if _is_playing and _replay_index < _replay_actions.size():
		var speed = _speed_slider.value
		await get_tree().create_timer(1.0 / speed).timeout
		_play_step()

func _on_step_pressed():
	if _replay_index >= _replay_actions.size():
		return
	_apply_action(_replay_actions[_replay_index])
	_replay_index += 1
	_step_label.text = str(_replay_index) + " / " + str(_replay_actions.size())
	_update_board_visuals()

func _on_reset_pressed():
	_is_playing = false
	_play_btn.text = "播放"
	_replay_index = 0
	_reset_replay_state()
	_update_board_visuals()
	_step_label.text = "0 / " + str(_replay_actions.size())

func _apply_action(action: Dictionary):
	var type = action.get("type", "")
	match type:
		"move":
			var uid = action.get("unit_id", "")
			var unit = _units.get(uid)
			if unit:
				var from = _board.find_unit_pos(unit)
				var to_x = int(action.get("target_x", -1))
				var to_y = int(action.get("target_y", -1))
				if from.x >= 0:
					_board.move_unit(from.x, from.y, to_x, to_y)
				unit.has_moved = true
		"attack":
			var uid = action.get("unit_id", "")
			var unit = _units.get(uid)
			if unit:
				var to_x = int(action.get("target_x", -1))
				var to_y = int(action.get("target_y", -1))
				var target = _board.get_unit_at(to_x, to_y)
				if target:
					target.take_damage(unit.attack)
					if not target.is_alive:
						_board.remove_unit(target)
				unit.has_acted = true
		"skill":
			var uid = action.get("unit_id", "")
			var unit = _units.get(uid)
			if unit:
				var to_x = int(action.get("target_x", -1))
				var to_y = int(action.get("target_y", -1))
				_apply_replay_skill(unit, to_x, to_y)
				unit.has_acted = true
				unit.use_skill()
		"damage":
			pass
		"end_turn":
			for uid in _units:
				_units[uid].reset_turn()

func _apply_replay_skill(caster: Unit, tx: int, ty: int):
	match caster.skill_type:
		UnitData.SkillType.FIREBALL:
			var offsets = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
			for offset in offsets:
				var nx = tx + offset.x
				var ny = ty + offset.y
				var target = _board.get_unit_at(nx, ny)
				if target and target.team_id != caster.team_id:
					target.take_damage(caster.attack + 10)
					if not target.is_alive:
						_board.remove_unit(target)
		UnitData.SkillType.HEAL:
			var target = _board.get_unit_at(tx, ty)
			if target and target.team_id == caster.team_id:
				target.heal(30)
		UnitData.SkillType.SHIELD_WALL:
			caster.apply_status("shield_wall", 2)
		UnitData.SkillType.SCATTER_SHOT:
			var caster_pos = _board.find_unit_pos(caster)
			if caster_pos.x >= 0:
				for y in range(Board.GRID_SIZE):
					for x in range(Board.GRID_SIZE):
						var d = absi(x - caster_pos.x) + absi(y - caster_pos.y)
						if d >= 1 and d <= caster.attack_range:
							var target = _board.get_unit_at(x, y)
							if target and target.team_id != caster.team_id and target.is_alive:
								target.take_damage(caster.attack)
								if not target.is_alive:
									_board.remove_unit(target)
		UnitData.SkillType.CHARGE:
			var target = _board.get_unit_at(tx, ty)
			if target and target.team_id != caster.team_id:
				target.take_damage(caster.attack + 10)
				if not target.is_alive:
					_board.remove_unit(target)

func _update_board_visuals():
	if _board == null:
		return
	for y in range(Board.GRID_SIZE):
		for x in range(Board.GRID_SIZE):
			var btn = _cell_buttons[y][x]
			var unit = _board.get_unit_at(x, y)
			var bg_color = Color(0.9, 0.85, 0.7) if (x + y) % 2 == 0 else Color(0.5, 0.65, 0.35)
			btn.add_theme_color_override("disabled", bg_color)
			if unit != null and unit.is_alive:
				var stats = UnitData.get_stats(unit.unit_type)
				var unit_color = stats["color"]
				btn.text = stats["name"][0] + "\n" + str(unit.current_hp)
				btn.add_theme_color_override("disabled", Color(
					lerpf(bg_color.r, unit_color.r, 0.5),
					lerpf(bg_color.g, unit_color.g, 0.5),
					lerpf(bg_color.b, unit_color.b, 0.5)
				))
			else:
				btn.text = ""

func _on_back_pressed():
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")
