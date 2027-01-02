extends GutTest

const Schedule = preload("res://scripts/wave_schedule.gd")


func test_schedule_sorts_without_touching_input():
	var data := {
		"obstacles": [{"x": 0, "y": 3, "type": "wall"}],
		"start_monsters": [{"x": 1, "y": 3}],
		"boss_units": [{"anchor_x": 2, "anchor_y": 2, "width": 2, "height": 2}],
		"scheduled_spawns": [
			{"x": 0, "y": 3, "spawn_after_player_turns": 7},
			{"x": 1, "y": 3, "spawn_after_player_turns": 2},
			{"x": 3, "y": 3, "spawn_after_player_turns": 2},
			{"x": 0, "y": 4, "count": 2},
			{"x": 0, "y": 5},
		]
	}
	var before := data.duplicate(true)
	var rows := Schedule.events(data)
	assert_eq_deep(data, before)
	assert_eq(rows[0].turn, 0)
	assert_eq(rows[0].warning, "Очередь в одном ходу")
	assert_eq(rows[1].warning, "")
	assert_eq(rows[2].warning, "Враг на старте")
	assert_eq(rows[3].warning, "Босс на старте")
	assert_eq(rows[4].warning, "Стена")
	assert_eq(rows[4].index, 0)


func test_editor_keeps_different_turns_and_selects_original_event():
	var editor = add_child_autofree(preload("res://scenes/level_editor.tscn").instantiate())
	editor._level_data = editor._new_level_template()
	editor._brush_mode = editor.BrushMode.SCHEDULED_MONSTER
	for turn in [5, 2, 5]:
		editor._spawn_delay_spin.value = turn
		editor._on_cell_pressed(7, 0)
	var rows := Schedule.events(editor._level_data)
	assert_eq(rows.size(), 2)
	assert_eq(rows[0].turn, 2)
	assert_eq(rows[1].warning, "Повтор после хода 2")
	editor._mode_option.item_selected.emit(editor._mode_option.item_count - 3)
	var dialog = editor.get_child(-1)
	dialog._select_event(rows[0].index)
	assert_eq(editor._selected_cell, Vector2i(7, 0))
	assert_eq(editor._selected_spawn_delay, 2)
	assert_true(editor._entities_list.is_selected(1))
	editor._on_delete_selected_entity()
	assert_eq(editor._level_data.scheduled_spawns.size(), 1)
	assert_eq(editor._level_data.scheduled_spawns[0].spawn_after_player_turns, 5)
