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
	change_scene_to_file("res://scenes/level_editor.tscn")
	await scene_changed
	var editor = current_scene
	for n in range(1,13):
		var previous: Array = []
		for key in ["first","alternative"]:
			editor._apply_level_switch(3)
			var data = JSON.parse_string(FileAccess.get_file_as_string("res://design/archetypes/%02d.json" % n))
			editor._level_data = data.duplicate(true)
			editor._dirty = true
			editor.get_node("Root/TopActions/TestButton").pressed.emit()
			await scene_changed
			var board = current_scene
			await _frames(48)
			var choice = data.design[key]
			var field: Rect2 = board._get_player_field_rect_viewport()
			for down in [true, false]:
				var click := InputEventMouseButton.new()
				click.position = field.position + field.size * Vector2((choice[0]+0.5) / 8, (choice[1]+0.5) / 6)
				click.global_position = click.position
				click.button_index = MOUSE_BUTTON_LEFT
				click.pressed = down
				click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
				root.push_input(click, true)
				await process_frame
			await _frames(100)
			if board._player_turn_counter != 1:
				push_error("Invalid opening %d %s" % [n, key])
				quit(1)
				return
			var state := [board.enemies, board.obstacles, board._scheduled_spawns, board._boss_registry, board._get_total_remaining_monsters()].duplicate(true)
			if state == previous:
				quit(1)
				return
			previous = state
			if n == 8:
				print("WAVE ", key, board._scheduled_spawns, board.enemies.map(func(row): return row[3]))
			print("PLAY ", n," ",key," ",board._get_total_remaining_monsters()," ",hash(state))
			board._return_to_editor_after_test()
			await scene_changed
			editor = current_scene
	await _frames(25)
	print("ARCHETYPES_PASS 24")
	quit()
