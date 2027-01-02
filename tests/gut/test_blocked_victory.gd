extends GutTest

const SAVE := preload("res://scripts/LevelManager.gd").SAVE_PATH

var _state := {}
var _previous_file: PackedByteArray
var _had_file := false
var _metadata := {}


func before_each() -> void:
	_metadata.clear()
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


func _outcome_board(level: int = 3):
	LevelManager.current_level = level
	var board = load("res://scenes/game_board.tscn").instantiate()
	add_child_autofree(board)
	await wait_process_frames(5)
	board.set_process(false)
	watch_signals(LevelManager)
	return board


func _expect_one_win(board) -> void:
	board._resolve_idle_combat()
	board._resolve_idle_combat()
	assert_true(board._victory_dialog_shown)
	assert_false(board._defeat_dialog_shown)
	assert_false(board._enemy_move_pending)
	assert_signal_emit_count(LevelManager, "level_completed", 1)
	assert_signal_emit_count(LevelManager, "coins_changed", 1)


func test_last_hit_cancels_enemy_response_and_both_queues_gate_victory() -> void:
	var board = await _outcome_board()
	board._init_obstacles_from_config({})
	board._init_enemies_from_config({"start_monsters": [{"x": 0, "y": 9, "hp": 1}]})
	board._player_lives_remaining = 1
	board._player_turn_counter = int(LevelManager.get_level_config(3).moves)
	board._apply_damage_to_enemy_cell(0, 9)
	board._monster_spawn_queue.append(1)
	assert_false(board._check_level_completed())
	board._monster_spawn_queue.clear()
	board._scheduled_spawns.append({"x": 0, "y": 0, "hp": 1, "spawn_after_player_turns": 99})
	assert_false(board._check_level_completed())
	board._scheduled_spawns.clear()
	board._enemy_move_pending = true
	_expect_one_win(board)
	assert_eq(board._player_lives_remaining, 1)


func test_delayed_wave_waits_for_due_turn_and_free_cell_before_last_kill() -> void:
	var board = await _outcome_board()
	board._init_obstacles_from_config({})
	board._init_enemies_from_config({
		"start_monsters": [{"x": 7, "y": 0, "hp": 1}],
		"scheduled_spawns": [{"x": 7, "y": 0, "hp": 2, "spawn_after_player_turns": 2}]
	})
	board._player_turn_counter = 1
	board._resolve_idle_combat()
	assert_eq(board._scheduled_spawns.size(), 1)
	board._player_turn_counter = 2
	board._resolve_idle_combat()
	assert_eq(board._scheduled_spawns.size(), 1)
	board._apply_damage_to_enemy_cell(7, 0)
	board._resolve_idle_combat()
	assert_eq(board._scheduled_spawns.size(), 0)
	assert_eq(board.enemies[0][7], 2)
	assert_eq(board._get_total_remaining_monsters(), 1)
	assert_signal_not_emitted(LevelManager, "level_completed")
	board._apply_damage_to_enemy_cell(7, 0)
	board._apply_damage_to_enemy_cell(7, 0)
	_expect_one_win(board)


func test_l05_boss_occupies_four_cells_but_finishes_once() -> void:
	var board = await _outcome_board(5)
	assert_eq(board._get_total_remaining_monsters(), 1)
	for hit in range(27):
		board._apply_damage_to_enemy_cell(3, 3)
	board._resolve_idle_combat()
	assert_false(board._victory_dialog_shown)
	assert_eq(board.enemies[4][4], 1)
	board._apply_damage_to_enemy_cell(4, 4)
	assert_true(board._boss_registry.is_empty())
	assert_eq(board._get_total_remaining_monsters(), 0)
	_expect_one_win(board)


func test_zero_lives_precedes_empty_targets_and_blocked_defeat_retries_once() -> void:
	var board = await _outcome_board()
	board._level_targets = {1: 0}
	board._scheduled_spawns.clear()
	board._monster_spawn_queue.clear()
	board._player_lives_remaining = 0
	board._booster_purchase_flow_open = true
	board._enemy_move_pending = true
	board._resolve_idle_combat()
	board._resolve_idle_combat()
	assert_false(board._defeat_dialog_shown)
	assert_false(board._check_level_completed())
	assert_false(board._enemy_move_pending)
	board._booster_purchase_flow_open = false
	board._resolve_idle_combat()
	board._resolve_idle_combat()
	assert_true(board._defeat_dialog_shown)
	assert_false(board._victory_dialog_shown)
	assert_eq(UIFlow.stack_depth(), 1)
	assert_signal_not_emitted(LevelManager, "level_completed")
	assert_signal_not_emitted(LevelManager, "coins_changed")


func test_paid_continue_debits_once_and_keeps_live_campaign() -> void:
	LevelManager.player_coins = 1500
	var board = await _outcome_board()
	board._player_lives_remaining = 0
	board._resolve_idle_combat()
	assert_true(board._defeat_dialog_shown)
	board._on_defeat_refill_lives()
	board._on_defeat_refill_lives()
	assert_false(board._defeat_dialog_shown)
	assert_eq(board._player_lives_remaining, 3)
	assert_eq(board._get_defeat_refill_cost(), 600)
	assert_eq(LevelManager.get_coins(), 1200)
	assert_eq(LevelManager.current_level, 3)
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(SAVE), OK)
	assert_eq(cfg.get_value("progress", "player_coins"), 1200)
	assert_signal_emit_count(LevelManager, "coins_changed", 1)
	assert_signal_not_emitted(LevelManager, "level_completed")

func test_two_waves_in_one_cell_wait_until_free():
	var board = await _outcome_board()
	board._init_obstacles_from_config({})
	board._init_enemies_from_config({"scheduled_spawns": [
		{"x": 7, "y": 0, "hp": 1, "spawn_after_player_turns": 1},
		{"x": 7, "y": 0, "hp": 2, "spawn_after_player_turns": 2}
	]})
	board._player_turn_counter = 1
	board._resolve_idle_combat()
	assert_eq(board.enemies[0][7], 1)
	assert_eq(board._scheduled_spawns.size(), 1)
	board._player_turn_counter = 2
	board._resolve_idle_combat()
	assert_eq(board.enemies[0][7], 1)
	assert_eq(board._scheduled_spawns.size(), 1)
	assert_eq(board._get_total_remaining_monsters(), 2)
	board._apply_damage_to_enemy_cell(7, 0)
	board._resolve_idle_combat()
	assert_eq(board.enemies[0][7], 2)
	assert_eq(board._scheduled_spawns.size(), 0)
	assert_eq(board._get_total_remaining_monsters(), 1)
	assert_signal_not_emitted(LevelManager, "level_completed")
	board._apply_damage_to_enemy_cell(7, 0)
	board._apply_damage_to_enemy_cell(7, 0)
	_expect_one_win(board)
