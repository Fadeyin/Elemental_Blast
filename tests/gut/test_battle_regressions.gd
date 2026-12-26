extends GutTest


func test_web_phase_formats_and_escapes_both_fields() -> void:
	var detail := "quoted \"error\"\nnext line %s"
	var js := WebSmokeTestBridge._phase_script("game_board_ready", detail)
	assert_string_contains(js, 'window.__EB_SMOKE__.phase = "game_board_ready";')
	assert_string_contains(js, "window.__EB_SMOKE__.detail = " + JSON.stringify(detail) + ";")


func test_life_attack_draws_with_positionless_shake() -> void:
	var previous_level := LevelManager.current_level
	LevelManager.current_level = 3
	var board = load("res://scenes/game_board.tscn").instantiate()
	add_child_autofree(board)
	await wait_process_frames(5)
	var lives: int = board._player_lives_remaining
	board._apply_enemy_moves_from_plan([{
		"fx": 0, "fy": 9, "tx": 0, "ty": 9, "hp": 1, "init": 1,
		"outcome": "attack_player_life",
	}])
	assert_eq(board._player_lives_remaining, lives - 1)
	assert_true(board._match3_anims.board_vfx.any(func(v): return v.type == "shake"))
	board.queue_redraw()
	await wait_process_frames(3)
	LevelManager.current_level = previous_level
	UIFlow.clear_stack()
	await wait_process_frames(2)
