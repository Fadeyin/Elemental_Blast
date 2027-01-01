extends GutTest

const Block = preload("res://scripts/level_block.gd")
const AREA := Rect2i(0, 0, 4, 5)
const MAP := {
	"start_monsters": [{"x": 0, "y": 0, "hp": 5, "type": "guard"}],
	"obstacles": [{"x": 2, "y": 0, "hp": 3, "type": "breakable",
		"spawn_on_destroy": {"count": 2, "hp": 4}}],
	"scheduled_spawns": [{"x": 1, "y": 1, "spawn_after_player_turns": 7, "count": 3, "hp": 2}],
	"boss_units": [{"anchor_x": 0, "anchor_y": 2, "width": 2, "height": 3, "hp": 28, "sprite": 4}],
	"start_chips": ["000000..", "........", "........", "........", "........", "........"]
}


func test_double_mirror_keeps_all_fields_and_order():
	for axis in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
		var horizontal: bool = axis.x > 0
		var vertical: bool = axis.y > 0
		var one := Block.preview(MAP, AREA, AREA.position, false, horizontal, vertical)
		assert_eq(one.level.boss_units[0].anchor_x, 2 if horizontal else 0)
		assert_eq(one.level.boss_units[0].anchor_y, 0 if vertical else 2)
		assert_eq(one.level.scheduled_spawns[0].x, 2 if horizontal else 1)
		assert_eq(one.level.scheduled_spawns[0].y, 3 if vertical else 1)
		var two := Block.preview(one.level, AREA, AREA.position, false, horizontal, vertical)
		assert_eq_deep(two.level, MAP)


func test_copy_to_last_cell_and_move_without_aliasing():
	var dest := Vector2i(4, 5)
	var copied := Block.preview(MAP, AREA, dest, true, true, true)
	var moved := Block.preview(MAP, AREA, dest, false, true, true)
	for kind in Block.KINDS:
		assert_eq(copied.level[kind].size(), 2)
		assert_eq_deep(copied.level[kind][1], moved.level[kind][0])
	assert_eq_deep(moved.level.start_monsters[0], {"x": 7, "y": 9, "hp": 5, "type": "guard"})
	assert_eq(moved.level.scheduled_spawns[0].spawn_after_player_turns, 7)
	copied.level.obstacles[1].spawn_on_destroy.hp = 8
	assert_eq(copied.level.obstacles[0].spawn_on_destroy.hp, 4)
	assert_eq_deep(copied.level.start_chips, MAP.start_chips)


func test_boundary_conflict_and_partial_boss_are_atomic():
	var data := MAP.duplicate(true)
	for target in [Vector2i(-1, 0), Vector2i(5, 0), Vector2i(4, 6), Vector2i.ZERO]:
		assert_true(Block.preview(data, AREA, target, true, false, false).has("error"))
	assert_true(Block.preview(data, Rect2i(1, 2, 1, 1), Vector2i.ZERO, false, true, false).has("error"))
	assert_eq_deep(data, MAP)


func test_dialog_cancel_then_apply():
	var editor = add_child_autofree(preload("res://scenes/level_editor.tscn").instantiate())
	editor._level_data = MAP.duplicate(true)
	for cancel in [true, false]:
		editor._mode_option.item_selected.emit(editor._mode_option.item_count - 2)
		var dialog = editor.get_child(-1)
		dialog.pick(Vector2i(3, 4))
		dialog.pick(Vector2i.ZERO)
		if cancel:
			dialog.operation.select(1)
			dialog.pick(Vector2i(7, 9))
			assert_true(dialog.get_ok_button().disabled)
			dialog.hide()
			assert_eq_deep(editor._level_data, MAP)
		else:
			dialog.confirmed.emit()
			dialog.hide()
			assert_true(editor._dirty)
			assert_eq(editor._level_data.start_monsters[0].x, 3)
