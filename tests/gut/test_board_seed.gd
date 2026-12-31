extends GutTest


func test_seeded_refill_and_shuffle_ignore_global_noise() -> void:
	var saved := LevelManager.current_level
	LevelManager.current_level = 3
	var states := []
	for noise in [0, 101, 77]:
		var board = load("res://scenes/game_board.tscn").instantiate()
		add_child_autofree(board)
		board.set_gameplay_seed(0 if noise != 77 else 1)
		await wait_process_frames(6)
		var initial: Array = board.chips.duplicate(true)
		for i in noise:
			randf()
		board._apply_booster_shuffle()
		var shuffled: Array = board.chips.duplicate(true)
		for x in 8:
			board.chips[10][x] = -1
		board._spawn_new_chips_with_fall()
		states.append([initial, shuffled, board.chips.duplicate(true)])
		board.queue_free()
		await wait_process_frames(3)
	LevelManager.current_level = saved
	assert_eq(states[0], states[1])
	assert_ne(states[0][0], states[2][0])
	assert_ne(states[0][0], states[0][1])
	assert_false(states[0][2][10].has(-1))
