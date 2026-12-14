extends SceneTree

const MENU := "res://scenes/main_menu.tscn"
const LEVEL_SEED := 2001
const BOARD := "res://scenes/game_board.tscn"
var completed: Array[int] = []
var moves: Array = []
var marker: Line2D
var manager
var stage := "menu"

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _click(pos: Vector2) -> void:
	print("CLICK ", stage, " ", pos)
	marker.position = pos
	marker.visible = true
	await _frames(6)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pos
		event.global_position = pos
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event, true)
		await process_frame
	await _frames(4)
	marker.hide()

func _fail(reason: String) -> void:
	push_error("Level 1 / %s: %s" % [stage, reason])
	quit(1)

func _choose(board) -> Vector2i:
	# Prefer groups covering distinct occupied columns. Never mutate board state.
	var best := Vector2i(-1, -1)
	var score := -1
	for y in range(board.ENEMY_ROWS, board.ROWS):
		for x in board.COLS:
			var group: Array = board._get_cluster_at(x, y)
			if group.size() < 2:
				continue
			var columns := {}
			for cell in group:
				for row in board.enemies:
					if row[cell.x] > 0:
						columns[cell.x] = true
						break
			var value := columns.size() * 100 + group.size()
			if value > score:
				score = value
				best = Vector2i(x, y)
	return best

func _run() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 900
	root.add_child(layer)
	marker = Line2D.new()
	marker.width = 5
	marker.default_color = Color(1, 0.91, 0.1)
	for i in 33:
		marker.add_point(Vector2.RIGHT.rotated(TAU * i / 32) * 29)
	marker.hide()
	layer.add_child(marker)
	if not OS.has_environment("EB_TEST_PROFILE") or not OS.get_user_data_dir().replace("\\", "/").begins_with(OS.get_environment("EB_TEST_PROFILE") + "/"):
		return _fail("test requires an isolated profile")
	manager = root.get_node("LevelManager")
	var coins_before: int = manager.player_coins
	if manager.current_level != 1:
		return _fail("expected fresh profile")
	manager.level_completed.connect(func(level): completed.append(level))
	change_scene_to_file(MENU)
	await scene_changed
	await _frames(65)
	await _click(current_scene.play_button.get_global_rect().get_center())
	await _frames(34)
	stage = "start"
	var panel = root.find_child("LevelStartPanel", true, false)
	if not panel:
		return _fail("missing start panel")
	var play = panel.find_child("PlayButton", true, false)
	if not play or not play.is_visible_in_tree():
		return _fail("missing play button")
	await _click(play.get_global_rect().get_center())
	await scene_changed
	var board = current_scene
	if board.scene_file_path != BOARD:
		return _fail("wrong scene")
	# _ready randomizes the global RNG, then waits one frame to fill the board.
	seed(LEVEL_SEED)
	await _frames(48)
	stage = "intro"
	print("targets ", board._get_total_remaining_monsters(), " phase ", board._level1_tutorial_phase)
	if board._get_total_remaining_monsters() != 6 or board._level1_tutorial_phase != 1:
		return _fail("unexpected level")
	await _click(root.get_visible_rect().get_center())
	await _frames(30)
	if board._level1_tutorial_phase != 2:
		return _fail("chips hint not shown")
	for step in 10:
		stage = "move %d" % (step + 1)
		var cell := _choose(board)
		if cell.x < 0:
			return _fail("no legal group")
		var field: Rect2 = board._get_player_field_rect_viewport()
		var pos := field.position + field.size * Vector2((cell.x + 0.5) / board.COLS, (cell.y - board.ENEMY_ROWS + 0.5) / board.PLAYER_ROWS)
		if board._point_to_cell(pos) != cell:
			return _fail("coordinate mismatch")
		var turns_before: int = board._player_turn_counter
		await _click(pos)
		await _frames(60)
		var left: int = board._get_total_remaining_monsters()
		print("remaining ", left, " turns ", board._player_turn_counter, " phase ", board._level1_tutorial_phase)
		if step == 0 and board._level1_tutorial_phase != 4:
			return _fail("goals hint not shown")
		if step > 0 and board._player_turn_counter != turns_before + 1:
			return _fail("move not accepted")
		moves.append({"x": cell.x, "y": cell.y, "remaining": left})
		if board._level1_tutorial_phase == 4:
			stage = "goals"
			await _click(root.get_visible_rect().get_center())
			await _frames(24)
		if board._defeat_dialog_shown:
			return _fail("defeat")
		if board._victory_dialog_shown:
			break
	stage = "victory"
	await _frames(48)
	var end = root.find_child("LevelEndPanel", true, false)
	if not end or not board._victory_dialog_shown or board._get_total_remaining_monsters() != 0 or completed != [1]:
		return _fail("victory not confirmed")
	var title = end.find_child("TitleLabel", true, false)
	if not title or not title.is_visible_in_tree() or title.text != "ПОБЕДА!":
		return _fail("missing victory title")
	var reward: int = manager.player_coins - coins_before
	var body = end.find_child("VictoryReward", true, false)
	if reward < 50 or not body or not body.is_visible_in_tree() or body.size.y < body.get_line_height() * 7 or not body.text.contains("Всего: %d монет" % reward):
		return _fail("reward mismatch")
	var victory_frame := Engine.get_process_frames()
	for label in end.find_children("*", "Label", true, false):
		if label.text == "В МЕНЮ":
			await _click(label.get_global_rect().get_center())
			break
	await scene_changed
	await _frames(42)
	var cfg := ConfigFile.new()
	if current_scene.scene_file_path != MENU or manager.current_level != 2 or cfg.load(manager.SAVE_PATH) != OK or cfg.get_value("progress", "current_level") != 2:
		return _fail("expected saved level 2")
	if cfg.get_value("progress", "player_coins") != coins_before + reward:
		return _fail("reward not saved")
	print("LEVEL_PASS ", JSON.stringify({
		"seed": LEVEL_SEED, "level": completed[0], "moves": moves, "reward": reward,
		"saved_level": manager.current_level, "victory_frame": victory_frame
	}))
	quit(0)
