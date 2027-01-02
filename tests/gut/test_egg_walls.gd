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


func egg(x: int, count := 1) -> Dictionary:
	return {"x": x, "y": 4, "hp": 1, "spawn_on_destroy": {"count": count, "hp": 1}}


func test_last_monster_cannot_end_level_before_two_eggs() -> void:
	layout([{"x": 2, "y": 1, "hp": 1}], [egg(0), egg(7)])
	assert_eq(board._get_total_remaining_monsters(), 3)
	board._apply_projectile_hit_at_cell(2, 1)
	assert_false(board._check_level_completed())
	for x in [0, 7]:
		board._apply_projectile_hit_at_cell(x, 4)
		board._process_scheduled_spawns()
		board._process_scheduled_spawns()
		assert_eq(board.enemies[4][x], 1)
		assert_eq(board._get_total_remaining_monsters(), 2 if x == 0 else 1)
		board._apply_projectile_hit_at_cell(x, 4)
		assert_eq(board._check_level_completed(), x == 7)


func test_egg_siblings_wait_in_same_cell_without_double_count() -> void:
	layout([], [egg(0, 2)])
	assert_eq(board._get_total_remaining_monsters(), 2)
	board._apply_projectile_hit_at_cell(0, 4)
	for remaining in [2, 1]:
		board._process_scheduled_spawns()
		board._rebuild_level_targets_from_field()
		assert_eq(board._get_total_remaining_monsters(), remaining)
		assert_eq(board._scheduled_spawns.size(), remaining - 1)
		board._apply_projectile_hit_at_cell(0, 4)
	assert_true(board._check_level_completed())


func test_wall_stops_subsequent_shots_and_bursts() -> void:
	layout([{"x": 3, "y": 2, "hp": 1}], [{"x": 3, "y": 4, "type": "wall"}])
	for burst in 2:
		board._enqueue_projectiles(3, 10, 3, 0.0, false)
	assert_eq(board._match3_anims.projectiles.size(), 6)
	for shot in board._match3_anims.projectiles:
		assert_eq(shot.end_y, 4.0)
		board._apply_projectile_hit_at_cell(3, int(shot.end_y))
	assert_eq(board.enemies[2][3], 1)
	assert_eq(board.obstacles[4][3], 1)


const Routes = preload("res://scripts/wall_routes.gd")


func barrier(width: int) -> Array:
	var result := []
	for x in width:
		result.append({"type": "wall", "x": x, "y": 5})
	return result


func test_sealed_wave_and_boss_are_rejected_but_front_is_playable() -> void:
	var cfg := {"obstacles": barrier(8), "scheduled_spawns": [{"x": 7, "y": 1}]}
	assert_false(Routes.validate(cfg, 8, 10).is_empty())
	cfg.scheduled_spawns[0].y = 5
	assert_false(Routes.validate(cfg, 8, 10).is_empty())
	cfg.scheduled_spawns[0].y = 6
	assert_eq(Routes.validate(cfg, 8, 10), "")
	cfg.boss_units = [{"anchor_x": 2, "anchor_y": 2, "width": 2, "height": 2}]
	assert_false(Routes.validate(cfg, 8, 10).is_empty())


func test_immobile_egg_requires_direct_fire_even_with_detour() -> void:
	var cfg := {"obstacles": barrier(1) + [egg(0)]}
	assert_false(Routes.validate(cfg, 8, 10).is_empty())
	cfg.obstacles[0].type = "breakable"
	assert_eq(Routes.validate(cfg, 8, 10), "")
	cfg.obstacles[1].type = "wall"
	assert_false(Routes.validate(cfg, 8, 10).is_empty())


func test_last_enemy_reaches_only_open_lane_and_dies() -> void:
	var units := [{"x": 0, "y": 4, "hp": 1}]
	var walls := barrier(7)
	assert_eq(Routes.validate({"obstacles": walls, "start_monsters": units}, 8, 10), "")
	layout(units, walls)
	for x in 7:
		var plan: Array = board._compute_enemy_move_plan()
		board._apply_enemy_moves_from_plan(plan)
		assert_eq(board.enemies[4][x + 1], 1)
	board._apply_projectile_hit_at_cell(7, 4)
	assert_true(board._check_level_completed())


func test_editor_rejects_sealed_target_and_keeps_draft() -> void:
	var editor = add_child_autofree(preload("res://scenes/level_editor.tscn").instantiate())
	editor._level_data = editor._new_level_template()
	editor._level_data.start_monsters = [{"x": 3, "y": 1, "hp": 1}]
	editor._level_data.obstacles = barrier(8)
	editor._dirty = true
	editor._on_test_pressed()
	assert_false(LevelManager.is_editor_test_mode())
	assert_true(editor._dirty)
	assert_string_contains(editor._status_message, "(3, 1)")


func test_cracked_egg_keeps_one_goal_until_final_hit() -> void:
	var shell := egg(3)
	shell.hp = 2
	shell.spawn_on_destroy.hp = 2
	layout([], [shell])
	board._apply_projectile_hit_at_cell(3, 4)
	assert_true(board._scheduled_spawns.is_empty())
	assert_eq(board._get_total_remaining_monsters(), 1)
	board._apply_projectile_hit_at_cell(3, 4)
	assert_false(board._check_level_completed())
	board._resolve_idle_combat()
	assert_eq(board.enemies[4][3], 2)
	board._apply_projectile_hit_at_cell(3, 4)
	assert_eq(board._get_total_remaining_monsters(), 1)
	board._apply_projectile_hit_at_cell(3, 4)
	assert_true(board._check_level_completed())


func test_refill_cannot_push_units_through_a_wall() -> void:
	layout([{"x": 7, "y": 6, "hp": 2}, {"x": 7, "y": 8, "hp": 1}], barrier(8))
	board._shift_all_enemies_toward_spawn(3)
	assert_eq(board.enemies[6][7], 2)
	assert_eq(board.enemies[7][7], 1)
	assert_eq(board._get_total_remaining_monsters(), 2)


func test_refill_keeps_boss_footprint_and_shifts_free_lane() -> void:
	layout([{"x": 2, "y": 8, "hp": 1}, {"x": 7, "y": 8, "hp": 2}], barrier(1),
			[{"anchor_x": 2, "anchor_y": 6, "width": 2, "height": 2, "hp": 4}])
	board._shift_all_enemies_toward_spawn(3)
	assert_eq(board.enemies[8][2], 1)
	assert_eq(board.enemies[5][7], 2)
	for y in [6, 7]:
		for x in [2, 3]:
			assert_eq(board.enemies[y][x], 4)
			assert_eq(board._boss_anchor_of[y][x], Vector2i(2, 6))
