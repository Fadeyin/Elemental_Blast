extends GutTest

const Mask = preload("res://scripts/start_chips.gd")
const ROWS := ["000000..", "........", ".1111111", "........", "22222222", "........"]


func test_rejects_impossible_or_malformed_masks():
	assert_eq(Mask.validate(["00"]), "Для стартовых фишек нужно 6 рядов.")
	assert_ne(Mask.validate(["...x....", "........", "........", "........", "........", "........"]), "")
	assert_ne(Mask.validate([".0......", "1.2.....", ".3......", "........", "........", "........"]), "")
	assert_ne(Mask.validate(["00000000", "00000000", "00000000", "00000000", "00000000", "00000000"]), "")
	assert_eq(Mask.validate(ROWS), "")


func test_group_sizes_across_seeds():
	var board = autofree(preload("res://scenes/game_board.tscn").instantiate())
	for trial in 64:
		board.set_gameplay_seed(trial)
		board._init_chips()
		Mask.apply(ROWS, board.chips, 10, board._chip_rng)
		assert_eq(board._get_cluster_at(0, 10).size(), 6)
		assert_eq(board._get_cluster_at(7, 12).size(), 7)
		assert_eq(board._get_cluster_at(0, 14).size(), 8)


func test_bent_group_larger_than_eight():
	var board = autofree(preload("res://scenes/game_board.tscn").instantiate())
	board._init_chips()
	var mask := ["33333...", "3.......", "333.....", "........", "........", "........"]
	Mask.apply(mask, board.chips, 10, board._chip_rng)
	assert_eq(board._get_cluster_at(0, 10).size(), 9)


func test_editor_to_battle_with_boosters():
	var editor = add_child_autofree(preload("res://scenes/level_editor.tscn").instantiate())
	var previous = LevelManager.current_level
	var boosts = LevelManager.selected_prelevel_boosts
	var number := 987655
	var path: String = editor._user_path_for_level(number)
	if FileAccess.file_exists(path):
		fail_test("Draft occupied")
		return
	editor._current_level_number = number
	editor._mode_option.item_selected.emit(editor._mode_option.item_count - 1)
	var dialog = editor.get_child(-1)
	for y in 6:
		for x in 8:
			if ROWS[y][x] != ".":
				dialog.brush = int(ROWS[y][x])
				dialog.paint(x, y)
	dialog.confirmed.emit()
	dialog.hide()
	editor._on_save_pressed()
	editor._level_data.clear()
	editor._load_level_by_number(number)
	assert_eq(editor._level_data.get("start_chips"), ROWS)
	LevelManager.selected_prelevel_boosts = {"arrow": true, "bomb": true, "rainbow": true}
	LevelManager.begin_editor_test(path, 3)
	var board = add_child_autofree(preload("res://scenes/game_board.tscn").instantiate())
	board.set_gameplay_seed(9102)
	await wait_process_frames(8)
	assert_eq(board._get_cluster_at(0, 10).size(), 6)
	assert_eq(board._get_cluster_at(7, 12).size(), 7)
	assert_eq(board._get_cluster_at(0, 14).size(), 8)
	assert_true(board._count_bonus_chips_on_player_field() >= 3)
	LevelManager.finish_editor_test()
	LevelManager.current_level = previous
	LevelManager.selected_prelevel_boosts = boosts
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
