extends GutTest

const SAVE := preload("res://scripts/LevelManager.gd").SAVE_PATH

var _state := {}
var _previous_file: PackedByteArray
var _had_file := false
var _metadata := {}


func before_each() -> void:
	_had_file = FileAccess.file_exists(SAVE)
	if _had_file:
		_previous_file = FileAccess.get_file_as_bytes(SAVE)
	for key in ["current_level", "max_unlocked_level", "player_coins", "mort_helmet_unlocked",
			"mort_helmet_level", "win_streak", "selected_prelevel_boosts"]:
		_state[key] = LevelManager.get(key)
	for key in ["mort_helmet_stage_before", "mort_helmet_unlocked_now"]:
		if LevelManager.has_meta(key):
			_metadata[key] = LevelManager.get_meta(key)
	LevelManager.current_level = 3
	LevelManager.mort_helmet_unlocked = false
	LevelManager.selected_prelevel_boosts = {"bomb": false, "arrow": false, "rainbow": false}


func after_each() -> void:
	UIFlow.clear_stack()
	await wait_process_frames(2)
	for key in _state:
		LevelManager.set(key, _state[key])
	for key in ["mort_helmet_stage_before", "mort_helmet_unlocked_now"]:
		if _metadata.has(key):
			LevelManager.set_meta(key, _metadata[key])
		else:
			LevelManager.remove_meta(key)
	if _had_file:
		var file := FileAccess.open(SAVE, FileAccess.WRITE)
		file.store_buffer(_previous_file)
		file.close()
	elif FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func test_blocked_victory_page_retries_without_paying_or_advancing_twice() -> void:
	var board = load("res://scenes/game_board.tscn").instantiate()
	add_child_autofree(board)
	await wait_process_frames(5)
	board.set_process(false)
	board._level_targets = {1: 0}
	board._monster_spawn_queue.clear()
	board._scheduled_spawns.clear()
	assert_true(board._check_level_completed())
	var coins_before := LevelManager.get_coins()
	var payout: int = 50 + board._count_bonus_chips_on_player_field() * board.COINS_PER_REMAINING_BONUS_CHIP
	watch_signals(LevelManager)
	board._booster_purchase_flow_open = true
	for attempt in range(2):
		board._on_level_completed()
		assert_false(board._victory_dialog_shown)
	board._booster_purchase_flow_open = false
	board._on_level_completed()
	assert_true(board._victory_dialog_shown)
	assert_eq(LevelManager.current_level, 4)
	assert_eq(LevelManager.get_coins(), coins_before + payout)
	assert_signal_emit_count(LevelManager, "level_completed", 1)
	assert_signal_emit_count(LevelManager, "coins_changed", 1)
