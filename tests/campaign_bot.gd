extends SceneTree
## One isolated profile per process. A lost battle is a balance observation, not a broken test.

func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _click(pos: Vector2) -> void:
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
	await _frames(94)


func _run() -> void:
	var profile := OS.get_environment("EB_TEST_PROFILE")
	var args := OS.get_cmdline_user_args()
	if profile.is_empty() or not OS.get_user_data_dir().replace("\\", "/").begins_with(profile + "/") or args.size() not in [2, 3]:
		push_error("Campaign bot requires an isolated profile, level and seed")
		quit(1)
		return
	var level := int(args[0])
	var first := int(args[1])
	var count := int(args[2]) if args.size() == 3 else 1
	var manager = root.get_node("LevelManager")
	# Only the bot's temporary profile is accessed. Restore its pristine state
	# between trials so that rewards and unlocks cannot affect the next seed.
	manager._save_progress()
	var baseline := FileAccess.get_file_as_bytes(manager.SAVE_PATH)
	if baseline.is_empty() or count < 1:
		push_error("Missing isolated profile or seed count")
		quit(1)
		return
	for offset in count:
		if offset > 0:
			var file := FileAccess.open(manager.SAVE_PATH, FileAccess.WRITE)
			file.store_buffer(baseline)
			file.close()
			manager._load_progress()
			manager.selected_prelevel_boosts = {"bomb": false, "arrow": false, "rainbow": false}
			for key in ["mort_helmet_stage_before", "mort_helmet_unlocked_now"]:
				if manager.has_meta(key):
					manager.remove_meta(key)
		if not (await _battle(manager, level, first + offset)):
			quit(1)
			return
	quit()


func _battle(manager, level: int, trial_seed: int) -> bool:
	var started := Time.get_ticks_usec()
	print("BOT_START ", level, " ", trial_seed)
	manager.current_level = level
	manager.shuffle_booster_tutorial_shown = true
	manager.freeze_booster_tutorial_shown = true
	manager.mort_helmet_tutorial_shown = true
	manager.hammer_booster_tutorial_shown = true
	manager.row_blast_booster_tutorial_shown = true
	var limit := int(manager.get_level_config(level).moves)
	change_scene_to_file("res://scenes/game_board.tscn")
	await scene_changed
	var board = current_scene
	board.set_gameplay_seed(trial_seed)
	var replay_path := OS.get_environment("EB_REPLAY")
	var inputs := []
	if not replay_path.is_empty():
		var record = JSON.parse_string(FileAccess.get_file_as_string(replay_path))
		if not record is Dictionary or int(record.level) != level or int(record.seed) != trial_seed:
			return false
		inputs = record.moves
		board.chip_vfx_enabled = false
	await _frames(40)
	var targets: int = board._get_total_remaining_monsters()
	var start_hash := hash(board.chips)
	var trace := [board.chips.slice(10, 16, 1, true)]
	if level == 1:
		await _click(root.get_visible_rect().get_center())
	var moves := []
	var initial_coins: int = manager.player_coins
	var outcome := "budget"
	for step in limit:
		var cell: Vector2i
		if replay_path.is_empty():
			cell = _plan(board)
		else:
			if step >= inputs.size():
				return false
			cell = Vector2i(int(inputs[step][0]), int(inputs[step][1]))
		if cell.x < 0:
			outcome = "no_group"
			break
		var field: Rect2 = board._get_player_field_rect_viewport()
		var pos := field.position + field.size * Vector2((cell.x + 0.5) / 8.0, (cell.y - 9.5) / 6.0)
		var before: int = board._player_turn_counter
		var chip: int = board.chips[cell.y][cell.x]
		await _click(pos)
		var intro: bool = level == 1 and step == 0 and board._level1_tutorial_phase == 4
		if intro:
			await _click(root.get_visible_rect().get_center())
		var left: int = board._get_total_remaining_monsters()
		if (not intro and board._player_turn_counter != before + 1) or (board._victory_dialog_shown and (left != 0 or board._defeat_dialog_shown)):
			push_error("Invalid battle state at step %s" % step)
			return false
		trace.append(board.chips.slice(10, 16, 1, true))
		moves.append([cell.x, cell.y, left, board._player_lives_remaining, chip])
		if board._victory_dialog_shown or board._defeat_dialog_shown:
			outcome = "win" if board._victory_dialog_shown else "loss"
			break
	if outcome == "win":
		var cfg := ConfigFile.new()
		if cfg.load(manager.SAVE_PATH) != OK or cfg.get_value("progress", "player_coins") != manager.player_coins or manager.player_coins <= initial_coins or cfg.get_value("progress", "current_level") != level + 1:
			push_error("Victory progress was not saved")
			return false
	print("BOT_RESULT ", JSON.stringify({"level":level, "seed":board.gameplay_seed, "targets":targets, "boards":trace, "chip_vfx":board.chip_vfx_enabled,
		"seconds":(Time.get_ticks_usec()-started)/1000000.0, "start":start_hash, "memory":OS.get_static_memory_peak_usage(), "budget":limit, "moves":moves, "outcome":outcome}))
	# Drain transient end-of-level UI before the engine destroys its autoloads.
	print("TEARDOWN tweens=", get_processed_tweens().size())
	board.set_process(false)
	root.get_node("UIFlow").clear_stack()
	for tween in get_processed_tweens():
		tween.kill()
	board.queue_free()
	await _frames(4)
	print("TEARDOWN_DONE")
	return true


func _plan(b) -> Vector2i:
	var best:=Vector2i(-1,-1)
	var score := -1
	for y in range(10,16):
		for x in 8:
			var t:int=b.chips[y][x]
			var value:=0
			if t < -1:
				# Prefer board bonuses, especially adjacent combinations.
				value=180 if t==-2 else 120
				for offset in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
					var q=Vector2i(x,y)+offset
					if q.x>=0 and q.x<8 and q.y>=10 and q.y<16 and b.chips[q.y][q.x]<-1:
						value+=190
			else:
				var g:Array=b._get_cluster_at(x,y)
				if g.size()<2: continue
				var shots={}
				for c in g: shots[c.x]=shots.get(c.x,0)+1
				value=g.size()
				if g.size()>=6: value+=75+10*(g.size()-6)
				# Estimate effective hits from the front, accounting for obstacles.
				for col in shots:
					var left:int=shots[col]
					for r in range(9,-1,-1):
						var hp:int=b.enemies[r][col]
						if b.obstacles[r][col]>0:
							left=maxi(0,left-b.obstacles[r][col])
						elif hp>0:
							value+=mini(hp,left)*8+r+(27 if r==9 else 0)+(5 if hp<=left else 0)
							left-=hp
						if left<=0: break
			if value>score:
				score=value
				best=Vector2i(x,y)
	return best
