extends Control

enum GameMode { ONLINE, AI, SPECTATE }

@onready var _host_btn: Button = $VBox/HostButton
@onready var _join_btn: Button = $VBox/JoinButton
@onready var _spectate_btn: Button = $VBox/SpectateButton
@onready var _address_input: LineEdit = $VBox/AddressInput
@onready var _port_input: LineEdit = $VBox/PortInput
@onready var _status_label: Label = $VBox/StatusLabel
@onready var _history_btn: Button = $VBox/HistoryButton
@onready var _replay_btn: Button = $VBox/ReplayButton
@onready var _title_label: Label = $VBox/TitleLabel
@onready var _mode_option: OptionButton = $VBox/ModeOption
@onready var _difficulty_option: OptionButton = $VBox/DifficultyOption
@onready var _difficulty_label: Label = $VBox/DifficultyLabel
@onready var _address_label: Label = $VBox/AddressLabel
@onready var _port_label: Label = $VBox/PortLabel

var _current_mode: int = GameMode.ONLINE

func _ready():
	_host_btn.pressed.connect(_on_host_pressed)
	_join_btn.pressed.connect(_on_join_pressed)
	_spectate_btn.pressed.connect(_on_spectate_pressed)
	_history_btn.pressed.connect(_on_history_pressed)
	_replay_btn.pressed.connect(_on_replay_pressed)
	_mode_option.item_selected.connect(_on_mode_selected)
	NetworkManager.connection_succeeded.connect(_on_connection_succeeded)
	NetworkManager.connection_failed.connect(_on_connection_failed)
	NetworkManager.client_connected.connect(_on_client_connected)
	_status_label.text = "就绪"
	_address_input.text = "127.0.0.1"
	_port_input.text = "7777"
	_mode_option.add_item("在线对战", GameMode.ONLINE)
	_mode_option.add_item("AI对战", GameMode.AI)
	_mode_option.add_item("观战模式", GameMode.SPECTATE)
	_difficulty_option.add_item("简单", 0)
	_difficulty_option.add_item("普通", 1)
	_difficulty_option.add_item("困难", 2)
	_difficulty_option.select(1)
	_update_mode_ui()

func _on_mode_selected(index: int):
	_current_mode = _mode_option.get_item_id(index)
	_update_mode_ui()

func _update_mode_ui():
	var is_online = _current_mode == GameMode.ONLINE
	var is_ai = _current_mode == GameMode.AI
	var is_spectate = _current_mode == GameMode.SPECTATE
	_host_btn.visible = is_online
	_join_btn.visible = is_online
	_spectate_btn.visible = is_spectate
	_address_input.visible = is_online or is_spectate
	_address_label.visible = is_online or is_spectate
	_port_input.visible = is_online or is_spectate
	_port_label.visible = is_online or is_spectate
	_difficulty_option.visible = is_ai
	_difficulty_label.visible = is_ai
	if is_ai:
		_host_btn.visible = true
		_host_btn.text = "开始AI对战"
		_join_btn.visible = false
		_status_label.text = "选择AI难度后点击开始"
	elif is_spectate:
		_status_label.text = "输入服务器地址加入观战"
	else:
		_host_btn.text = "创建房间 (Host)"
		_join_btn.text = "加入房间 (Join)"
		_status_label.text = "就绪"

func _on_host_pressed():
	if _current_mode == GameMode.AI:
		_start_ai_game()
		return
	var port = int(_port_input.text)
	_status_label.text = "正在创建房间..."
	if NetworkManager.start_server(port):
		_status_label.text = "房间已创建，等待对手加入..."
		_host_btn.disabled = true
		_join_btn.disabled = true
	else:
		_status_label.text = "创建房间失败！"

func _on_join_pressed():
	var address = _address_input.text.strip_edges()
	var port = int(_port_input.text) if _port_input.text.is_valid_int() else 7777
	_status_label.text = "正在连接..."
	if NetworkManager.join_server(address, port):
		_host_btn.disabled = true
		_join_btn.disabled = true
	else:
		_status_label.text = "连接失败！"

func _on_spectate_pressed():
	var address = _address_input.text.strip_edges()
	var port = int(_port_input.text) if _port_input.text.is_valid_int() else 7777
	_status_label.text = "正在加入观战..."
	if NetworkManager.join_as_spectator(address, port):
		_spectate_btn.disabled = true
		_host_btn.disabled = true
		_join_btn.disabled = true
	else:
		_status_label.text = "连接失败！"

func _start_ai_game():
	var difficulty = _difficulty_option.selected
	GameManager._ai_difficulty = difficulty
	_status_label.text = "正在启动AI对战..."
	await get_tree().create_timer(0.3).timeout
	get_tree().change_scene_to_file("res://scenes/game.tscn")

func _on_connection_succeeded():
	if NetworkManager.is_spectator():
		_status_label.text = "已连接！正在进入观战..."
		await get_tree().create_timer(0.5).timeout
		get_tree().change_scene_to_file("res://scenes/spectator.tscn")
	else:
		_status_label.text = "连接成功！正在进入游戏..."
		await get_tree().create_timer(0.5).timeout
		get_tree().change_scene_to_file("res://scenes/game.tscn")

func _on_connection_failed():
	_status_label.text = "连接失败！"
	_host_btn.disabled = false
	_join_btn.disabled = false
	_spectate_btn.disabled = false

func _on_client_connected(peer_id: int):
	if NetworkManager.is_server():
		_status_label.text = "对手已加入！开始游戏..."
		await get_tree().create_timer(0.5).timeout
		get_tree().change_scene_to_file("res://scenes/game.tscn")

func _on_history_pressed():
	get_tree().change_scene_to_file("res://scenes/history.tscn")

func _on_replay_pressed():
	get_tree().change_scene_to_file("res://scenes/replay.tscn")
