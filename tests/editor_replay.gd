extends SceneTree

# Exercise the actual editor and reload path only in a disposable studio profile.
func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var profile := OS.get_environment("EB_TEST_PROFILE")
	if profile.is_empty() or not OS.get_user_data_dir().replace("\\", "/").begins_with(profile + "/"):
		quit(1)
		return
	var manager = root.get_node("LevelManager")
	manager.current_level = 12
	manager.max_unlocked_level = 17
	manager.win_streak = 4
	manager.player_coins = 753
	manager.booster_counts[1] = 6
	manager._save_progress()
	var baseline := FileAccess.get_file_as_bytes(manager.SAVE_PATH)
	if baseline.is_empty():
		quit(1)
		return
	change_scene_to_file("res://scenes/level_editor.tscn")
	await scene_changed
	var editor = current_scene
	editor._apply_level_switch(3)
	editor._level_data.seed = 0
	editor._level_data.moves = 37
	editor._dirty = true
	editor.get_node("Root/TopActions/TestButton").pressed.emit()
	await scene_changed
	var initial := []
	for attempt in 3:
		await _frames(14)
		var board = current_scene
		if not manager.is_editor_test_mode() or board.gameplay_seed != 0 or manager.current_level != 3:
			push_error("Incorrect draft or seed")
			quit(1)
			return
		if attempt == 0:
			initial = board.chips.duplicate(true)
		if initial != board.chips or manager.player_coins != 753 or manager.booster_counts[1] != 6 or manager.win_streak != 4:
			push_error("Retry changed board or inventory")
			quit(1)
			return
		if not manager.spend_coins(100) or not manager.use_booster(1):
			quit(1)
			return
		manager.win_streak = 0
		manager._save_progress()
		if FileAccess.get_file_as_bytes(manager.SAVE_PATH) != baseline:
			push_error("Preview changed campaign save")
			quit(1)
			return
		if attempt == 0:
			board.get_node("CanvasUI/UIRoot/EditorReplay").pressed.emit()
		elif attempt == 1:
			board._player_lives_remaining = 0
			board._resolve_idle_combat()
			board.get_node("EditorResult").get_ok_button().pressed.emit()
		else:
			board._level_targets = {1: 0}
			board._resolve_idle_combat()
			board.get_node("EditorResult").get_cancel_button().pressed.emit()
		await scene_changed
	await _frames(5)
	if manager.is_editor_test_mode() or manager.current_level != 12 or manager.max_unlocked_level != 17 or manager.player_coins != 753 or manager.win_streak != 4 or manager.booster_counts[1] != 6:
		push_error("Campaign state was not restored")
		quit(1)
		return
	if current_scene._current_level_number != 3 or not current_scene._dirty or current_scene._level_data.moves != 37 or FileAccess.get_file_as_bytes(manager.SAVE_PATH) != baseline:
		push_error("Lost draft or changed save")
		quit(1)
		return
	print("EDITOR_REPLAY_PASS seed=0 attempts=3 campaign=12 draft=3 coins=753 streak=4")
	quit()
