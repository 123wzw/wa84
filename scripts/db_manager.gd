extends Node

var _db_path: String = "user://match_history.json"
var _matches: Array = []
var _loaded: bool = false

func _ready():
	_load_data()

func save_match_result(match_id: String, winner: int, action_log: Array):
	var match_data = {
		"match_id": match_id,
		"timestamp": Time.get_datetime_string_from_system(),
		"winner": winner,
		"action_count": action_log.size(),
		"actions": action_log.duplicate()
	}
	_matches.append(match_data)
	_save_data()

func get_match_history() -> Array:
	if not _loaded:
		_load_data()
	return _matches

func get_match_by_id(match_id: String) -> Dictionary:
	for m in _matches:
		if m.get("match_id", "") == match_id:
			return m
	return {}

func get_replay_actions(match_id: String) -> Array:
	var match_data = get_match_by_id(match_id)
	return match_data.get("actions", [])

func delete_match(match_id: String):
	var idx = -1
	for i in range(_matches.size()):
		if _matches[i].get("match_id", "") == match_id:
			idx = i
			break
	if idx >= 0:
		_matches.remove_at(idx)
		_save_data()

func clear_history():
	_matches.clear()
	_save_data()

func _load_data():
	_loaded = true
	if not FileAccess.file_exists(_db_path):
		_matches = []
		return
	var file = FileAccess.open(_db_path, FileAccess.READ)
	if file == null:
		_matches = []
		return
	var json_text = file.get_as_text()
	file.close()
	var json = JSON.new()
	var err = json.parse(json_text)
	if err != OK:
		push_warning("Failed to parse match history: " + json.get_error_message())
		_matches = []
		return
	var data = json.get_data()
	if data is Array:
		_matches = data
	else:
		_matches = []

func _save_data():
	var file = FileAccess.open(_db_path, FileAccess.WRITE)
	if file == null:
		push_error("Failed to save match history")
		return
	var json_text = JSON.stringify(_matches, "\t")
	file.store_string(json_text)
	file.close()

func _init_sqlite_if_available():
	pass
