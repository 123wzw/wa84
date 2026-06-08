extends Control

const CELL_SIZE = 72
const BOARD_OFFSET_X = 240
const BOARD_OFFSET_Y = 60

var _cell_buttons: Array = []

@onready var _board_container: Control = $BoardContainer
@onready var _turn_label: Label = $HUD/TurnLabel
@onready var _phase_label: Label = $HUD/PhaseLabel
@onready var _action_log: RichTextLabel = $HUD/ActionLog
@onready var _back_btn: Button = $HUD/BackButton
@onready var _info_label: Label = $HUD/InfoLabel

func _ready():
	GameManager.state_updated.connect(_on_state_updated)
	GameManager.game_over.connect(_on_game_over)
	_back_btn.pressed.connect(_on_back_pressed)
	_info_label.text = "观战模式"
	_create_board_ui()
	NetworkManager.send_action({"type": "request_state"})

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

func _on_state_updated():
	_update_board_visuals()
	_update_hud()
	_update_action_log()

func _update_board_visuals():
	var board = GameManager.get_board()
	if board == null:
		return
	for y in range(Board.GRID_SIZE):
		for x in range(Board.GRID_SIZE):
			var btn = _cell_buttons[y][x]
			var unit = board.get_unit_at(x, y)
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
				btn.add_theme_color_override("font_color", Color.WHITE if unit.team_id == 2 else Color.BLACK)
			else:
				btn.text = ""

func _update_hud():
	var tm = GameManager.get_turn_manager()
	if tm == null:
		return
	var team_text = "红方回合" if tm.get_current_team() == 1 else "蓝方回合"
	_turn_label.text = "第" + str(tm.turn_number) + "回合 - " + team_text + " (观战)"
	var phase_text = ""
	match tm.get_current_phase():
		UnitData.TurnPhase.MOVE:
			phase_text = "移动阶段"
		UnitData.TurnPhase.ATTACK:
			phase_text = "攻击/技能阶段"
		UnitData.TurnPhase.END:
			phase_text = "回合结束"
	_phase_label.text = phase_text

func _update_action_log():
	var log_text = ""
	var actions = GameManager.get_action_log()
	var start = maxi(0, actions.size() - 20)
	for i in range(start, actions.size()):
		log_text += _format_action(actions[i]) + "\n"
	_action_log.text = log_text

func _format_action(action: Dictionary) -> String:
	var type = action.get("type", "")
	match type:
		"move":
			return "移动: " + str(action.get("unit_id", "")) + " -> (" + str(action.get("target_x", 0)) + "," + str(action.get("target_y", 0)) + ")"
		"attack":
			return "攻击: " + str(action.get("unit_id", "")) + " -> (" + str(action.get("target_x", 0)) + "," + str(action.get("target_y", 0)) + ")"
		"skill":
			return "技能: " + str(action.get("unit_id", "")) + " -> (" + str(action.get("target_x", 0)) + "," + str(action.get("target_y", 0)) + ")"
		"damage":
			return "  伤害: " + str(action.get("damage", 0)) + " -> " + str(action.get("target", ""))
		"end_turn":
			return "结束回合"
		_:
			return type

func _on_game_over(winner: int):
	var winner_text = "红方" if winner == 1 else "蓝方"
	_info_label.text = "游戏结束 - " + winner_text + " 获胜！"

func _on_back_pressed():
	NetworkManager.disconnect_peer()
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")
