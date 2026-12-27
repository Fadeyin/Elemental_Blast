extends GutTest

var board
var previous: int


func before_each() -> void:
	previous = LevelManager.current_level
	LevelManager.current_level = 3
	board = load("res://scenes/game_board.tscn").instantiate()
	add_child_autofree(board)
	await wait_process_frames(5)
	board.set_process(false)


func after_each() -> void:
	LevelManager.current_level = previous
	UIFlow.clear_stack()
	await wait_process_frames(2)


func layout(monsters: Array, obstacles: Array = [], bosses: Array = []) -> void:
	var cfg := {"start_monsters": monsters, "obstacles": obstacles, "boss_units": bosses}
	board._init_obstacles_from_config(cfg)
	board._init_enemies_from_config(cfg)


func test_front_of_column_only_points_into_free_cell() -> void:
	layout([{"x": 2, "y": 2, "hp": 1}, {"x": 2, "y": 3, "hp": 2}])
	assert_eq(board._move_arrows.size(), 1)
	assert_eq(board._move_arrows.get(Vector2i(2, 4)), Vector2i.DOWN)
	assert_false(board._is_arrow_target_free(Vector2i(2, 3)))
	assert_false(board._is_arrow_target_free(Vector2i(8, 3)))
	assert_true(board._has_unit_behind(2, 3))
	assert_false(board._has_unit_behind(2, 2))
	assert_false(board._has_unit_behind(2, 0))


func test_detour_arrows_are_in_destination_cells() -> void:
	layout([{"x": 0, "y": 5, "hp": 2}, {"x": 7, "y": 5, "hp": 2}],
			[{"x": 0, "y": 6}, {"x": 7, "y": 6}])
	assert_eq(board._move_arrows.size(), 2)
	assert_eq(board._move_arrows.get(Vector2i(1, 5)), Vector2i.RIGHT)
	assert_eq(board._move_arrows.get(Vector2i(6, 5)), Vector2i.LEFT)
	assert_false(board._is_arrow_target_free(Vector2i(0, 6)))


func test_trapped_and_attacking_units_have_no_move_arrow() -> void:
	layout([{"x": 0, "y": 3, "hp": 2}, {"x": 5, "y": 9, "hp": 1}],
			[{"x": 0, "y": 4}, {"x": 1, "y": 3}])
	assert_true(board._move_arrows.is_empty())
	assert_eq(board._pending_life_attack_count, 1)
	assert_true(board._danger_attack_columns.has(5))


func test_freeze_hides_preview_until_thaw() -> void:
	layout([{"x": 1, "y": 3, "hp": 3}])
	board._apply_freeze()
	assert_false(board._should_show_enemy_intent_preview())
	assert_true(board._move_arrows.is_empty())
	board._enemy_move_step()
	board._refresh_enemy_intent_preview()
	assert_eq(board.enemies[3][1], 3)
	assert_eq(board._move_arrows.get(Vector2i(1, 4)), Vector2i.DOWN)


func test_projectile_updates_remaining_hits_and_stops_motion() -> void:
	layout([{"x": 1, "y": 3, "hp": 3}])
	assert_eq(board._remaining_hits(3, 3), "")
	for left in [2, 1, 0]:
		board._apply_projectile_hit_at_cell(1, 3)
		assert_eq(board.enemies[3][1], left)
		assert_eq(board._remaining_hits(board.enemies[3][1], 3), str(left) if left else "")
		assert_true(board._move_arrows.is_empty())


func test_boss_uses_next_turn_one_arrow_and_shared_hp() -> void:
	layout([], [], [{"anchor_x": 3, "anchor_y": 3, "width": 2, "height": 2, "hp": 28, "sprite": 1}])
	assert_true(board._move_arrows.is_empty())
	board._player_turn_counter = 1
	board._refresh_enemy_intent_preview()
	assert_eq(board._move_arrows.size(), 1)
	assert_eq(board._move_arrows.values().front(), Vector2i.DOWN)
	assert_eq(board._move_arrows.keys().front().y, 5)
	for i in 3:
		board._apply_projectile_hit_at_cell(4, 4)
	assert_eq(board._remaining_hits(board.enemies[3][3], 28), "25")
	assert_eq(board.enemies[4][4], 25)
