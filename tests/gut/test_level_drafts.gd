extends GutTest


func test_campaign_paths_are_read_only():
	var editor = autofree(preload("res://scenes/level_editor.tscn").instantiate())
	assert_true(editor._is_campaign_path("res://levels/level_001.json"))
	assert_true(editor._is_campaign_path(ProjectSettings.globalize_path("res://levels/level_001.json")))
	assert_true(editor._is_campaign_path("res://drafts/../levels/level_010.json"))
	assert_false(editor._is_campaign_path("res://levels_backup/test.json"))
	assert_false(editor._is_campaign_path("user://editor_levels/level_001.json"))
	assert_false(editor._export_uses_link("user://new-export.json"))
	assert_false(editor._save_to_path("res://levels/level_001.json"))


func test_save_and_reopen_a_draft():
	var editor = add_child_autofree(preload("res://scenes/level_editor.tscn").instantiate())
	var number := 987654
	var path: String = editor._user_path_for_level(number)
	assert_eq(path, "user://editor_levels/level_987654.json")
	if path != "user://editor_levels/level_987654.json" or FileAccess.file_exists(path):
		fail_test("Cannot safely allocate test draft")
		return
	editor._current_level_number = number
	editor._level_data["seed"] = 7721
	editor._on_save_pressed()
	assert_eq(editor._current_file_path, path)
	assert_true(FileAccess.file_exists(path))
	editor._level_data["seed"] = 0
	editor._load_level_by_number(number)
	assert_eq(int(editor._level_data.get("seed", 0)), 7721)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
