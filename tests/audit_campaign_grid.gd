extends SceneTree
## Exercises actual level initialization and input coordinates without playing 50 levels.

const BOARD := "res://scenes/game_board.tscn"

func _initialize() -> void:
	run.call_deferred()

func verify_config(board, cfg: Dictionary) -> String:
	# Godot loads start entries before bosses, skipping occupied obstacle cells.
	board._init_obstacles_from_config(cfg)
	board._init_enemies_from_config(cfg)
	if board.enemies.size() != 10 or board.chips.size() != 16:
		return "wrong grid height"
	for row in board.chips + board.enemies:
		if row.size() != 8:
			return "wrong grid width"
	for x in range(8):
		for y in range(16):
			var top: float = y * board.ENEMY_CELL_HEIGHT if y < 10 else (
				10 * board.ENEMY_CELL_HEIGHT + board._field_gap_total + (y - 10) * board.CELL_SIZE)
			var height: float = board.ENEMY_CELL_HEIGHT if y < 10 else board.CELL_SIZE
			var point: Vector2 = board._board_local_to_viewport(Vector2((x + 0.5) * board.CELL_SIZE, top + height / 2))
			if board._point_to_cell(point) != Vector2i(x, y):
				return "input grid mismatch at %s,%s" % [x, y]
	for enemy in cfg.start_monsters:
		var x: int = enemy.x
		var y: int = enemy.y
		var hp: int = int(enemy.hp) if int(board.obstacles[y][x]) == 0 else 0
		if int(board.enemies_initial_hp[y][x]) != hp:
			return "loaded HP differs at %s,%s" % [x, y]
	return ""

func run() -> void:
	if "--battle-clip" in OS.get_cmdline_user_args():
		await record_battle()
		return
	var manager = root.get_node("LevelManager")
	var board = Node2D.new()
	root.add_child(board)
	# Attach after ready to run initializer methods without starting combat.
	board.set_script(load("res://scripts/game_board.gd"))
	board._match3_anims = Match3AnimController.new()
	board._field_gap_total = board.FIELD_GAP_BASE + board.HEART_STRIP_HEIGHT
	board._init_chips()
	var failed := false
	for level in range(1, 51):
		var cfg: Dictionary = manager.get_level_config(level)
		var error := verify_config(board, cfg)
		if not error.is_empty():
			push_error("L%02d: %s" % [level, error])
			failed = true
			continue
		var runtime_targets: Dictionary = board._level_targets.duplicate(true)
		var targets := runtime_targets.duplicate(true)
		if level % 3 == 0 and level <= 48:
			var old_cfg: Dictionary = cfg.duplicate(true)
			old_cfg.cols = 7
			old_cfg.rows = 12
			# Reconstruct the migration-only state before comparing both grid declarations.
			if level in [12, 24, 36, 48]:
				for enemy in old_cfg.start_monsters:
					if enemy.x == 7 and enemy.y == 5:
						enemy.x = 6
						targets[enemy.hp] -= 1
						if targets[enemy.hp] == 0:
							targets.erase(enemy.hp)
			var migrated_cfg: Dictionary = old_cfg.duplicate(true)
			migrated_cfg.cols = 8
			migrated_cfg.rows = 16
			for version in [old_cfg, migrated_cfg]:
				if not verify_config(board, version).is_empty() or board._level_targets != targets:
					push_error("L%02d: grid migration altered runtime targets" % level)
					failed = true
		print("L%02d grid OK, edges x=0,x=7 OK, init targets %s" % [level, runtime_targets])
	board.free()
	print("CAMPAIGN_AUDIT ", "FAILED" if failed else "PASS 50/50")
	quit(1 if failed else 0)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func record_battle() -> void:
	var manager = root.get_node("LevelManager")
	manager.current_level = 12
	change_scene_to_file(BOARD)
	await scene_changed
	var board = current_scene
	board.set_gameplay_seed(2012)
	await frames(85)
	if int(board.enemies[5][7]) != 3 or int(board.obstacles[5][6]) <= 0:
		push_error("L12 repaired enemy and original obstacle missing")
		quit(1)
		return
	var initial_targets: int = board._get_total_remaining_monsters()
	var field: Rect2 = board._get_player_field_rect_viewport()
	var best := Vector2i(-1, -1)
	var score := -1
	for y in range(10, 16):
		for x in range(8):
			var cluster: Array = board._get_cluster_at(x, y)
			if cluster.size() >= 2:
				var right_column := 0
				for cell in cluster:
					if cell.x == 7:
						right_column += 1
				var value := right_column * 100 + cluster.size()
				if value > score:
					score = value
					best = Vector2i(x, y)
	if score < 100:
		push_error("No playable group attacks the restored right lane")
		quit(1)
		return
	var pos := field.position + field.size * Vector2((best.x + 0.5) / 8.0, (best.y - 9.5) / 6.0)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pos
		event.global_position = pos
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event, true)
		await process_frame
	await frames(135)
	if board._player_turn_counter != 1:
		push_error("L12 battle click was not accepted")
		quit(1)
		return
	print("BATTLE_CLIP L12 action=%s initial_targets=%s remaining=%s" % [
		best, initial_targets, board._get_total_remaining_monsters()])
	quit(0)
