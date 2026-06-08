extends Control

@onready var _back_btn: Button = $VBox/BackButton
@onready var _match_list: ItemList = $VBox/MatchList
@onready var _detail_label: RichTextLabel = $VBox/DetailLabel

func _ready():
	_back_btn.pressed.connect(_on_back_pressed)
	_match_list.item_selected.connect(_on_match_selected)
	_refresh_list()

func _refresh_list():
	_match_list.clear()
	var matches = DbManager.get_match_history()
	for m in matches:
		var winner_text = "红方胜" if m.get("winner", 0) == 1 else "蓝方胜"
		var text = m.get("timestamp", "N/A") + " - " + winner_text + " - " + str(m.get("action_count", 0)) + "步"
		_match_list.add_item(text)

func _on_match_selected(index: int):
	var matches = DbManager.get_match_history()
	if index < 0 or index >= matches.size():
		return
	var m = matches[index]
	var detail_text = "[b]比赛ID:[/b] " + m.get("match_id", "N/A") + "\n"
	detail_text += "[b]时间:[/b] " + m.get("timestamp", "N/A") + "\n"
	detail_text += "[b]胜者:[/b] " + ("红方" if m.get("winner", 0) == 1 else "蓝方") + "\n"
	detail_text += "[b]操作数:[/b] " + str(m.get("action_count", 0)) + "\n\n"
	var actions = m.get("actions", [])
	var display_count = mini(actions.size(), 50)
	for i in range(display_count):
		var a = actions[i]
		detail_text += _format_action(a) + "\n"
	if actions.size() > 50:
		detail_text += "\n... 还有 " + str(actions.size() - 50) + " 条操作记录"
	_detail_label.text = detail_text

func _format_action(action: Dictionary) -> String:
	var type = action.get("type", "")
	match type:
		"move":
			return "回合" + str(action.get("turn", 0)) + ": 移动至(" + str(action.get("target_x", 0)) + "," + str(action.get("target_y", 0)) + ")"
		"attack":
			return "回合" + str(action.get("turn", 0)) + ": 攻击(" + str(action.get("target_x", 0)) + "," + str(action.get("target_y", 0)) + ")"
		"skill":
			return "回合" + str(action.get("turn", 0)) + ": 技能(" + str(action.get("target_x", 0)) + "," + str(action.get("target_y", 0)) + ")"
		"damage":
			return "  伤害: " + str(action.get("damage", 0)) + " -> " + str(action.get("target", ""))
		"end_turn":
			return "回合" + str(action.get("turn", 0)) + ": 结束回合"
		_:
			return type

func _on_back_pressed():
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")
