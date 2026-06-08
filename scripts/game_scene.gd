extends Control

const CELL_SIZE = 72
const BOARD_OFFSET_X = 240
const BOARD_OFFSET_Y = 60

var _cell_buttons: Array = []
var _highlighted_cells: Dictionary = {}
var _mode: String = "select"

@onready var _board_container: Control = $BoardContainer
@onready var _turn_label: Label = $HUD/TurnLabel
@onready var _phase_label: Label = $HUD/PhaseLabel
@onready var _info_panel: Panel = $HUD/InfoPanel
@onready var _unit_name_label: Label = $HUD/InfoPanel/UnitNameLabel
@onready var _unit_hp_label: Label = $HUD/InfoPanel/UnitHPLabel
@onready var _unit_stats_label: Label = $HUD/InfoPanel/UnitStatsLabel
@onready var _skill_label: Label = $HUD/InfoPanel/SkillLabel
@onready var _end_turn_btn: Button = $HUD/EndTurnButton
@onready var _cancel_btn: Button = $HUD/CancelButton
@onready var _message_label: Label = $HUD/MessageLabel
@onready var _game_over_panel: Panel = $GameOverPanel
@onready var _game_over_label: Label = $GameOverPanel/GameOverLabel
@onready var _back_btn: Button = $GameOverPanel/BackButton

func _ready():
	GameManager.game_started.connect(_on_game_started)
	GameManager.state_updated.connect(_on_state_updated)
	GameManager.unit_moved.connect(_on_unit_moved)
	GameManager.unit_attacked.connect(_on_unit_attacked)
	GameManager.unit_died.connect(_on_unit_died)
	GameManager.game_over.connect(_on_game_over)
	GameManager.action_rejected.connect(_on_action_rejected)
	GameManager.game_paused.connect(_on_game_paused)
	GameManager.game_resumed.connect(_on_game_resumed)
	_end_turn_btn.pressed.connect(_on_end_turn_pressed)
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	_back_btn.pressed.connect(_on_back_pressed)
	_game_over_panel.visible = false
	_message_label.text = ""
	_create_board_ui()
	_connect_network_signals()
	_setup_game()

func _connect_network_signals():
	if NetworkManager.is_server():
		GameManager.set_my_team(1)
		_update_hud()
	elif NetworkManager.is_client():
		GameManager.set_my_team(2)
		NetworkManager.send_action({"type": "request_state"})
		_update_hud()
	elif NetworkManager.is_spectator():
		GameManager.init_spectate()
		NetworkManager.send_action({"type": "request_state"})
		_update_hud()

func _setup_game():
	if GameManager.is_ai_mode():
		GameManager.init_ai_game(GameManager.get_ai_difficulty())
		_update_board_visuals()
	elif NetworkManager.is_server():
		GameManager.init_game()
		GameManager.set_my_team(1)
	else:
		if GameManager.get_board() != null:
			_update_board_visuals()
	_update_hud()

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
			var bg_color = Color(0.9, 0.85, 0.7) if (x + y) % 2 == 0 else Color(0.5, 0.65, 0.35)
			btn.add_theme_color_override("normal", bg_color)
			btn.add_theme_color_override("hover", Color(1.0, 1.0, 0.7))
			btn.add_theme_color_override("pressed", Color(0.8, 0.8, 0.5))
			btn.pressed.connect(_on_cell_pressed.bind(x, y))
			_board_container.add_child(btn)
			row.append(btn)
		_cell_buttons.append(row)

func _update_board_visuals():
	var board = GameManager.get_board()
	if board == null:
		return
	_clear_highlights()
	for y in range(Board.GRID_SIZE):
		for x in range(Board.GRID_SIZE):
			var btn = _cell_buttons[y][x]
			var unit = board.get_unit_at(x, y)
			var bg_color = Color(0.9, 0.85, 0.7) if (x + y) % 2 == 0 else Color(0.5, 0.65, 0.35)
			btn.add_theme_color_override("normal", bg_color)
			if unit != null and unit.is_alive:
				var stats = UnitData.get_stats(unit.unit_type)
				var unit_color = stats["color"]
				if unit.team_id == 1:
					btn.text = stats["name"][0] + "\n" + str(unit.current_hp)
				else:
					btn.text = stats["name"][0] + "\n" + str(unit.current_hp)
				btn.add_theme_color_override("normal", _blend_color(bg_color, unit_color, 0.5))
				btn.add_theme_color_override("font_color", Color.WHITE if unit.team_id == 2 else Color.BLACK)
			else:
				btn.text = ""
	_show_selection_highlights()

func _blend_color(c1: Color, c2: Color, t: float) -> Color:
	return Color(
		lerpf(c1.r, c2.r, t),
		lerpf(c1.g, c2.g, t),
		lerpf(c1.b, c2.b, t)
	)

func _on_cell_pressed(x: int, y: int):
	if GameManager.is_game_paused():
		_show_message("游戏暂停中，等待对手重连")
		return
	if not GameManager.is_my_turn():
		_show_message("不是你的回合！")
		return
	var board = GameManager.get_board()
	if board == null:
		return
	var unit = board.get_unit_at(x, y)
	match _mode:
		"select":
			_handle_select(x, y, unit)
		"move":
			_handle_move(x, y)
		"attack":
			_handle_attack(x, y)
		"skill":
			_handle_skill(x, y)

func _handle_select(x: int, y: int, unit):
	var board = GameManager.get_board()
	if unit != null and unit.team_id == GameManager.get_my_team() and unit.is_alive:
		GameManager.select_unit(unit.unit_id)
		_update_info_panel(unit)
		_show_selection_highlights()
	else:
		GameManager.deselect_unit()
		_clear_highlights()
		_update_board_visuals()

func _handle_move(x: int, y: int):
	var selected = GameManager.get_selected_unit()
	if selected == null:
		_mode = "select"
		return
	GameManager.request_move(selected.unit_id, x, y)
	_mode = "select"
	GameManager.deselect_unit()

func _handle_attack(x: int, y: int):
	var selected = GameManager.get_selected_unit()
	if selected == null:
		_mode = "select"
		return
	GameManager.request_attack(selected.unit_id, x, y)
	_mode = "select"
	GameManager.deselect_unit()

func _handle_skill(x: int, y: int):
	var selected = GameManager.get_selected_unit()
	if selected == null:
		_mode = "select"
		return
	GameManager.request_skill(selected.unit_id, x, y)
	_mode = "select"
	GameManager.deselect_unit()

func _show_selection_highlights():
	_clear_highlights()
	var selected = GameManager.get_selected_unit()
	if selected == null:
		return
	var board = GameManager.get_board()
	var movable = board.get_movable_cells(selected)
	for cell in movable:
		if cell.x >= 0 and cell.x < Board.GRID_SIZE and cell.y >= 0 and cell.y < Board.GRID_SIZE:
			_cell_buttons[cell.y][cell.x].add_theme_color_override("normal", Color(0.4, 0.7, 1.0, 0.7))
			_highlighted_cells[cell] = "move"
	var attackable = board.get_attackable_cells(selected)
	for cell in attackable:
		if cell.x >= 0 and cell.x < Board.GRID_SIZE and cell.y >= 0 and cell.y < Board.GRID_SIZE:
			_cell_buttons[cell.y][cell.x].add_theme_color_override("normal", Color(1.0, 0.4, 0.4, 0.7))
			_highlighted_cells[cell] = "attack"

func _clear_highlights():
	_highlighted_cells.clear()

func _update_info_panel(unit: Unit):
	if unit == null:
		_unit_name_label.text = ""
		_unit_hp_label.text = ""
		_unit_stats_label.text = ""
		_skill_label.text = ""
		return
	var stats = UnitData.get_stats(unit.unit_type)
	_unit_name_label.text = stats["name"] + " (" + ("红方" if unit.team_id == 1 else "蓝方") + ")"
	_unit_hp_label.text = "HP: " + str(unit.current_hp) + "/" + str(unit.max_hp)
	_unit_stats_label.text = "攻击:" + str(unit.attack) + " 防御:" + str(unit.defense) + " 移动:" + str(unit.move_range) + " 射程:" + str(unit.attack_range)
	var cd_text = "就绪" if unit.skill_cooldown <= 0 else str(unit.skill_cooldown) + "回合"
	_skill_label.text = stats["skill_name"] + " (CD:" + cd_text + ")"

func _update_hud():
	var tm = GameManager.get_turn_manager()
	if tm == null:
		return
	if GameManager.is_game_paused():
		var disc_team = GameManager.get_disconnected_team()
		var team_name = "红方" if disc_team == 1 else "蓝方"
		_turn_label.text = "游戏暂停 - " + team_name + "断线中..."
		_phase_label.text = "等待重连 (30秒超时)"
		_end_turn_btn.visible = false
		_cancel_btn.visible = false
		return
	var team_text = "红方回合" if tm.get_current_team() == 1 else "蓝方回合"
	if GameManager.is_ai_mode() and tm.get_current_team() == 2:
		team_text += " (AI思考中...)"
	elif not GameManager.is_my_turn():
		team_text += " (等待对手...)"
	_turn_label.text = "第" + str(tm.turn_number) + "回合 - " + team_text
	var phase_text = ""
	match tm.get_current_phase():
		UnitData.TurnPhase.MOVE:
			phase_text = "移动阶段"
		UnitData.TurnPhase.ATTACK:
			phase_text = "攻击/技能阶段"
		UnitData.TurnPhase.END:
			phase_text = "回合结束"
	_phase_label.text = phase_text
	_end_turn_btn.visible = GameManager.is_my_turn()
	_cancel_btn.visible = _mode != "select"

func _show_message(msg: String):
	_message_label.text = msg
	get_tree().create_timer(2.0).timeout.connect(func(): _message_label.text = "")

func _on_end_turn_pressed():
	GameManager.request_end_turn()

func _on_cancel_pressed():
	_mode = "select"
	GameManager.deselect_unit()
	_update_board_visuals()
	_update_hud()

func _on_game_started():
	_update_board_visuals()
	_update_hud()

func _on_state_updated():
	_update_board_visuals()
	_update_hud()

func _on_unit_moved(_unit_id: String, _from: Vector2i, _to: Vector2i):
	_update_board_visuals()

func _on_unit_attacked(_attacker_id: String, _target_id: String, _damage: int):
	_update_board_visuals()

func _on_unit_died(_unit_id: String):
	_update_board_visuals()

func _on_game_over(winner: int):
	_game_over_panel.visible = true
	var winner_text = "红方" if winner == 1 else "蓝方"
	_game_over_label.text = winner_text + " 获胜！"

func _on_game_paused(disconnected_team: int):
	var team_name = "红方" if disconnected_team == 1 else "蓝方"
	_message_label.text = team_name + " 玩家断线，等待重连中... (30秒)"
	_update_hud()

func _on_game_resumed():
	_message_label.text = "对手已重连，游戏继续！"
	_update_board_visuals()
	_update_hud()
	get_tree().create_timer(2.0).timeout.connect(func(): _message_label.text = "")

func _on_action_rejected(reason: String):
	_show_message("操作无效: " + reason)

func _on_back_pressed():
	if NetworkManager.is_network_active():
		NetworkManager.disconnect_peer()
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")

func _input(event: InputEvent):
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_M:
				if GameManager.is_my_turn() and GameManager.get_selected_unit() != null:
					_mode = "move"
					_show_message("选择移动目标")
			KEY_A:
				if GameManager.is_my_turn() and GameManager.get_selected_unit() != null:
					_mode = "attack"
					_show_message("选择攻击目标")
			KEY_S:
				if GameManager.is_my_turn() and GameManager.get_selected_unit() != null:
					_mode = "skill"
					_show_message("选择技能目标")
			KEY_ESCAPE:
				_mode = "select"
				GameManager.deselect_unit()
				_update_board_visuals()
