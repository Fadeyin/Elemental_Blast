extends Node

const SAVE_PATH := "user://progress.cfg"
const INITIAL_COINS := 500
const INITIAL_BOOSTERS := 4
const INGAME_BOOSTER_PACK_COST := 150
const UI_GOLD_COIN_TEXTURE := preload("res://textures/ui_gold_coin.png")

enum BoosterType { HAMMER = 1, ROW_BLAST = 2, SHUFFLE = 3, FREEZE = 4 }

var current_level: int = 1
var max_unlocked_level: int = 1
var is_campaign_started: bool = false
var player_coins: int = INITIAL_COINS
var booster_counts := {
	BoosterType.HAMMER: INITIAL_BOOSTERS,
	BoosterType.ROW_BLAST: INITIAL_BOOSTERS,
	BoosterType.SHUFFLE: INITIAL_BOOSTERS,
	BoosterType.FREEZE: INITIAL_BOOSTERS
}
var starter_pack_purchased: bool = false

# Шлем Морта (win streak система)
# GDD 4.0: фича открывается ПОСЛЕ победы на 10 уровне.
# До открытия — плашка Шлема не отображается. После открытия —
# плашка видна всегда, на стадии 0 бонусы не выдаются.
const MORT_HELMET_UNLOCK_LEVEL := 10
const MORT_HELMET_MAX_STAGE := 3

# Внутриуровневые бустеры: доступ с номера уровня кампании (LevelManager.current_level на старте уровня).
const INGAME_BOOSTER_HAMMER_UNLOCK_LEVEL := 6
const INGAME_BOOSTER_ROW_BLAST_UNLOCK_LEVEL := 7
const INGAME_BOOSTER_SHUFFLE_UNLOCK_LEVEL := 13
const INGAME_BOOSTER_FREEZE_UNLOCK_LEVEL := 14
# Разовая выдача при первом достижении уровня открытия каждого типа (не суммируется с INITIAL_BOOSTERS — добавляется к счётчику).
const FREE_INGAME_BOOSTERS_ON_UNLOCK := 3

var mort_helmet_unlocked: bool = false
var mort_helmet_tutorial_shown: bool = false
var hammer_booster_tutorial_shown: bool = false
var row_blast_booster_tutorial_shown: bool = false
var shuffle_booster_tutorial_shown: bool = false
var freeze_booster_tutorial_shown: bool = false
# Разовые бесплатные заряды за «открытие» типа (уровень ≥ порога открытия, один раз на тип).
var ingame_booster_unlock_bonus_claimed := {
	BoosterType.HAMMER: false,
	BoosterType.ROW_BLAST: false,
	BoosterType.SHUFFLE: false,
	BoosterType.FREEZE: false
}
var mort_helmet_level: int = 0 # 0, 1, 2, 3
var win_streak: int = 0 # Количество побед подряд (после открытия фичи)

# Предуровневые усиления (Pre-level Boosters)
var prelevel_boosts := {
	"bomb": 3,      # Бомба
	"arrow": 3,     # Стрела (ракета)
	"rainbow": 3    # Шар (радужная фишка)
}

# Выбранные предуровневые усиления для текущего уровня (передается из main_menu в game_board)
var selected_prelevel_boosts := {
	"bomb": false,
	"arrow": false,
	"rainbow": false
}

const PRELEVEL_BOOST_PACK_COUNT := 3

# Золотой пропуск: лента наград по календарным дням входа
const GOLDEN_PASS_TIER_COUNT := 30
const GOLDEN_PASS_PREMIUM_PRICE_COINS := 499

var golden_pass_purchased: bool = false
var golden_pass_last_calendar_date: String = ""
var golden_pass_unlocked_tiers: int = 1
var golden_pass_free_claimed: Array = []
var golden_pass_premium_claimed: Array = []
var _editor_level_override_path: String = ""
var _editor_test_mode: bool = false
var _editor_original := {}
var _editor_draft := {}
var _editor_number := 0
var _editor_seed := 0
var _editor_return_scene: String = "res://scenes/level_editor.tscn"
# Текст ошибки последней попытки загрузить level JSON (битый файл, не объект и т.д.)
var level_config_load_error: String = ""

func get_level_config_load_error() -> String:
	return level_config_load_error

func clear_level_config_load_error() -> void:
	level_config_load_error = ""

func get_prelevel_boost_pack_cost(boost_type: String) -> int:
	match boost_type:
		"rainbow": return 200
		"bomb": return 100
		"arrow": return 150
		_: return 999999

signal level_started(level: int)
signal level_completed(level: int)
signal coins_changed(new_amount: int)
signal boosters_changed()
signal golden_pass_state_changed()
# Шлем Морта: open_event=="unlocked"|"stage_up"|"reset", stage_before/stage_after — стадии до/после
signal mort_helmet_event(open_event: String, stage_before: int, stage_after: int)

func _ready():
	_load_progress()
	_ensure_golden_pass_arrays()
	print("LevelManager инициализирован: уровень=%d, монеты=%d" % [current_level, player_coins])

func start_new_game():
	is_campaign_started = true
	current_level = 1
	_emit_start()

func start_next_level():
	if is_campaign_started:
		current_level += 1
	else:
		is_campaign_started = true
		current_level = 1
	_emit_start()

func restart_current_level():
	if not is_campaign_started:
		is_campaign_started = true
		current_level = 1
	_emit_start()

func mark_level_completed(reward: int = 0):
	var stage_before: int = mort_helmet_level
	var was_unlocked: bool = mort_helmet_unlocked
	max_unlocked_level = max(max_unlocked_level, current_level)
	
	# Логика Шлема Морта: фича открывается после победы на 10 уровне и сразу ставит стадию 1.
	# До открытия победы не увеличивают серию.
	if not was_unlocked:
		if current_level >= MORT_HELMET_UNLOCK_LEVEL:
			mort_helmet_unlocked = true
			win_streak = 1
			_update_mort_helmet_level()
			_log_analytics_event("mort_helmet_unlocked", {"level": current_level})
			emit_signal("mort_helmet_event", "unlocked", stage_before, mort_helmet_level)
	else:
		var stage_was: int = mort_helmet_level
		win_streak = min(win_streak + 1, MORT_HELMET_MAX_STAGE)
		_update_mort_helmet_level()
		if mort_helmet_level != stage_was:
			_log_analytics_event("mort_helmet_stage_up", {"stage_before": stage_was, "stage_after": mort_helmet_level})
			emit_signal("mort_helmet_event", "stage_up", stage_was, mort_helmet_level)
	
	# Сбрасываем выбранные усиления для следующего уровня
	selected_prelevel_boosts = {"bomb": false, "arrow": false, "rainbow": false}
	
	# Commit the next level and the reward together, before synchronous listeners.
	var completed_level := current_level
	current_level += 1
	max_unlocked_level = maxi(max_unlocked_level, mini(current_level, get_max_level_number()))
	if reward > 0:
		player_coins += reward
	_save_progress()
	if reward > 0:
		coins_changed.emit(player_coins)
	level_completed.emit(completed_level)

func mark_level_failed():
	# При поражении обнуляем win streak и шлем Морта (стадия → 0).
	# Флаг открытия фичи НЕ сбрасывается: плашка остаётся видимой.
	_reset_mort_helmet_streak("defeat")
	# Сбрасываем выбранные усиления
	selected_prelevel_boosts = {"bomb": false, "arrow": false, "rainbow": false}
	_save_progress()

func mark_level_exited_after_valid_move():
	# Игрок вручную вышел из уровня, успев совершить валидный ход — серия сбрасывается.
	# Прогресс по выбранным усилениям не возвращается, как и при поражении.
	_reset_mort_helmet_streak("exit_after_move")
	selected_prelevel_boosts = {"bomb": false, "arrow": false, "rainbow": false}
	_save_progress()

func mark_level_exited_without_move():
	# Выход без валидного хода — серия сохраняется.
	if mort_helmet_unlocked:
		_log_analytics_event("mort_helmet_exit_without_loss", {"stage": mort_helmet_level})

func _reset_mort_helmet_streak(reason: String) -> void:
	if not mort_helmet_unlocked:
		win_streak = 0
		mort_helmet_level = 0
		return
	var stage_before: int = mort_helmet_level
	if win_streak == 0 and mort_helmet_level == 0:
		return
	win_streak = 0
	mort_helmet_level = 0
	_log_analytics_event("mort_helmet_progress_lost", {"reason": reason, "stage_before": stage_before})
	emit_signal("mort_helmet_event", "reset", stage_before, mort_helmet_level)

func _update_mort_helmet_level():
	# Обновляем уровень шлема Морта на основе win streak.
	# Стадия 0 возможна только до начала серии или после её сброса.
	if win_streak >= MORT_HELMET_MAX_STAGE:
		mort_helmet_level = MORT_HELMET_MAX_STAGE
	elif win_streak >= 2:
		mort_helmet_level = 2
	elif win_streak >= 1:
		mort_helmet_level = 1
	else:
		mort_helmet_level = 0

func is_mort_helmet_unlocked() -> bool:
	return mort_helmet_unlocked and current_level > MORT_HELMET_UNLOCK_LEVEL

func is_mort_helmet_tutorial_shown() -> bool:
	return mort_helmet_tutorial_shown

func mark_mort_helmet_tutorial_shown() -> void:
	if mort_helmet_tutorial_shown:
		return
	mort_helmet_tutorial_shown = true
	_log_analytics_event("mort_helmet_tutorial_shown", {})
	_save_progress()

func get_ingame_booster_unlock_level(lm_type: int) -> int:
	match lm_type:
		BoosterType.HAMMER:
			return INGAME_BOOSTER_HAMMER_UNLOCK_LEVEL
		BoosterType.ROW_BLAST:
			return INGAME_BOOSTER_ROW_BLAST_UNLOCK_LEVEL
		BoosterType.SHUFFLE:
			return INGAME_BOOSTER_SHUFFLE_UNLOCK_LEVEL
		BoosterType.FREEZE:
			return INGAME_BOOSTER_FREEZE_UNLOCK_LEVEL
		_:
			return 99999

func is_ingame_booster_unlocked_for_level(lm_type: int, level: int) -> bool:
	return level >= get_ingame_booster_unlock_level(lm_type)

func is_ingame_booster_unlocked_at_current_level(lm_type: int) -> bool:
	if is_editor_test_mode():
		return true
	return is_ingame_booster_unlocked_for_level(lm_type, current_level)

func ensure_ingame_booster_unlock_bonus_rewards() -> void:
	# В тесте редактора все типы считаются «открытыми» — награды за открытие не выдаём, чтобы не засорять сохранение.
	if is_editor_test_mode():
		return
	var changed_counts := false
	for bt in [BoosterType.HAMMER, BoosterType.ROW_BLAST, BoosterType.SHUFFLE, BoosterType.FREEZE]:
		if bool(ingame_booster_unlock_bonus_claimed.get(bt, false)):
			continue
		if not is_ingame_booster_unlocked_for_level(bt, current_level):
			continue
		booster_counts[bt] = booster_counts.get(bt, 0) + FREE_INGAME_BOOSTERS_ON_UNLOCK
		ingame_booster_unlock_bonus_claimed[bt] = true
		changed_counts = true
		_log_analytics_event("ingame_booster_unlock_bonus", {"booster_type": bt, "amount": FREE_INGAME_BOOSTERS_ON_UNLOCK, "level": current_level})
	if not changed_counts:
		return
	_save_progress()
	emit_signal("boosters_changed")

func is_hammer_booster_tutorial_shown() -> bool:
	return hammer_booster_tutorial_shown

func mark_hammer_booster_tutorial_shown() -> void:
	if hammer_booster_tutorial_shown:
		return
	hammer_booster_tutorial_shown = true
	_log_analytics_event("hammer_booster_tutorial_shown", {})
	_save_progress()

func is_row_blast_booster_tutorial_shown() -> bool:
	return row_blast_booster_tutorial_shown

func mark_row_blast_booster_tutorial_shown() -> void:
	if row_blast_booster_tutorial_shown:
		return
	row_blast_booster_tutorial_shown = true
	_log_analytics_event("row_blast_booster_tutorial_shown", {})
	_save_progress()

func is_shuffle_booster_tutorial_shown() -> bool:
	return shuffle_booster_tutorial_shown

func mark_shuffle_booster_tutorial_shown() -> void:
	if shuffle_booster_tutorial_shown:
		return
	shuffle_booster_tutorial_shown = true
	_log_analytics_event("shuffle_booster_tutorial_shown", {})
	_save_progress()

func is_freeze_booster_tutorial_shown() -> bool:
	return freeze_booster_tutorial_shown

func mark_freeze_booster_tutorial_shown() -> void:
	if freeze_booster_tutorial_shown:
		return
	freeze_booster_tutorial_shown = true
	_log_analytics_event("freeze_booster_tutorial_shown", {})
	_save_progress()

func log_mort_helmet_rules_opened() -> void:
	_log_analytics_event("mort_helmet_rules_opened", {"stage": mort_helmet_level})

func log_mort_helmet_bonus_spawned(arrow: int, bomb: int) -> void:
	_log_analytics_event("mort_helmet_bonus_spawned", {"arrow": arrow, "bomb": bomb, "stage": mort_helmet_level})

func log_mort_helmet_bonus_delayed(arrow: int, bomb: int) -> void:
	_log_analytics_event("mort_helmet_bonus_delayed", {"arrow": arrow, "bomb": bomb, "stage": mort_helmet_level})

func get_mort_helmet_bonus_chips() -> Dictionary:
	# Возвращает количество бонусных фишек от Шлема Морта.
	# До открытия фичи бонусы не выдаются никогда.
	if not is_mort_helmet_unlocked():
		return {}
	match mort_helmet_level:
		1: return {"arrow": 1, "bomb": 1}         # 2 усиления: 1 стрела, 1 бомба
		2: return {"arrow": 2, "bomb": 2}         # 4 усиления: 2 стрелы, 2 бомбы
		3: return {"arrow": 3, "bomb": 3}         # 6 усилений: 3 стрелы, 3 бомбы
		_: return {}

func _log_analytics_event(event_name: String, payload: Dictionary) -> void:
	# Лёгкая «аналитика» через лог: реальная отправка делегируется внешним системам.
	# Сохраняем единый формат, чтобы было удобно подцеплять реальный трекер.
	print("[Analytics] %s %s" % [event_name, str(payload)])

func can_purchase_prelevel_boosts(boost_type: String) -> bool:
	if not prelevel_boosts.has(boost_type):
		return false
	return player_coins >= get_prelevel_boost_pack_cost(boost_type)

func purchase_prelevel_boosts(boost_type: String) -> bool:
	if not prelevel_boosts.has(boost_type):
		return false
	var cost := get_prelevel_boost_pack_cost(boost_type)
	if not _debit_coins(cost):
		return false
	prelevel_boosts[boost_type] += PRELEVEL_BOOST_PACK_COUNT
	_commit_balance()
	return true

func use_prelevel_boost(boost_type: String) -> bool:
	if not prelevel_boosts.has(boost_type):
		return false
	if prelevel_boosts[boost_type] <= 0:
		return false
	
	prelevel_boosts[boost_type] -= 1
	_save_progress()
	return true

func get_prelevel_boost_count(boost_type: String) -> int:
	return prelevel_boosts.get(boost_type, 0)

func get_prelevel_boost_texture(boost_type: String) -> Texture2D:
	# Возвращает текстуру для иконки усиления
	match boost_type:
		"bomb": return preload("res://textures/Chip_Bonus_Bomb.png")
		"arrow": return preload("res://textures/Chip_Bonus_Arrows.png")
		"rainbow": return preload("res://textures/Chip_Bonus_Rainbow_Ball.png")
		_: return null

func get_mort_helmet_level() -> int:
	if not is_mort_helmet_unlocked():
		return 0
	return mort_helmet_level

func get_win_streak() -> int:
	return win_streak

func set_editor_level_override(path: String) -> void:
	_editor_level_override_path = path

func clear_editor_level_override() -> void:
	_editor_level_override_path = ""

func begin_editor_test(level_path: String, level_num: int, draft: Dictionary = {}) -> void:
	if _editor_test_mode:
		return
	# Keep original containers untouched. Gameplay receives a fresh deep copy per attempt.
	for field in get_property_list():
		if field.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not field.name.begins_with("_editor_"):
			_editor_original[field.name] = get(field.name)
	_editor_test_mode = true
	_editor_level_override_path = level_path
	_editor_number = max(1, level_num)
	_editor_draft = draft.duplicate(true)
	var data: Dictionary = _editor_draft.get("data", {})
	_editor_seed = int(data.get("seed", _editor_number))
	reset_editor_attempt()

func reset_editor_attempt() -> void:
	if not _editor_test_mode:
		return
	var copy := _editor_original.duplicate(true)
	for key in copy:
		set(key, copy[key])
	current_level = _editor_number

func editor_seed() -> int:
	return _editor_seed

func finish_editor_test() -> Dictionary:
	for key in _editor_original:
		set(key, _editor_original[key])
	_editor_original.clear()
	_editor_test_mode = false
	_editor_level_override_path = ""
	var draft := _editor_draft
	_editor_draft = {}
	return draft

func is_editor_test_mode() -> bool:
	return _editor_test_mode

func get_editor_return_scene() -> String:
	return _editor_return_scene

# Функции управления монетами
func get_level_config(level: int) -> Dictionary:
	level_config_load_error = ""
	if _editor_level_override_path != "":
		if not FileAccess.file_exists(_editor_level_override_path):
			level_config_load_error = "Файл уровня редактора не найден: %s" % _editor_level_override_path
			return {}
		var override_data = _load_level_config_from_path(_editor_level_override_path)
		if not override_data.is_empty():
			return _normalize_level_config(override_data, level)
		if level_config_load_error == "":
			level_config_load_error = "Не удалось прочитать файл редактора: %s" % _editor_level_override_path
		return {}

	# Пытаемся загрузить JSON-конфиг уровня из res://levels/
	var candidates := [
		"res://levels/level_%03d.json" % level,
		"res://levels/level_%d.json" % level
	]
	for path in candidates:
		if FileAccess.file_exists(path):
			var data = _load_level_config_from_path(path)
			if not data.is_empty():
				return _normalize_level_config(data, level)
			if level_config_load_error == "":
				level_config_load_error = "Файл уровня повреждён или пуст: %s" % path
			return {}
	var def_cols := 7
	var def_er := 10
	return _normalize_level_config({
		"cols": def_cols,
		"rows": 12,
		"enemy_rows": def_er,
		"strong_monsters": clampi(max(0, (level - 1) * 5), 0, def_cols * def_er),
		"strong_hp": 3
	}, level)

func _load_level_config_from_path(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if not f:
		level_config_load_error = "Не удалось открыть файл: %s (ошибка %s)" % [path, str(FileAccess.get_open_error())]
		return {}
	var txt := f.get_as_text()
	f.close()
	var j := JSON.new()
	if j.parse(txt) != OK:
		level_config_load_error = "JSON %s, строка %d: %s" % [path, j.get_error_line(), j.get_error_message()]
		return {}
	var data = j.get_data()
	if typeof(data) != TYPE_DICTIONARY:
		level_config_load_error = "Корень JSON не объект (Dictionary): %s" % path
		return {}
	return data

func _normalize_level_config(data: Dictionary, level: int) -> Dictionary:
	var out = data.duplicate(true)
	out["cols"] = int(out.get("cols", 7))
	out["rows"] = int(out.get("rows", 12))
	out["enemy_rows"] = int(out.get("enemy_rows", 6))
	out["moves"] = int(out.get("moves", (15 if level == 1 else 20)))

	var normalized_scheduled := []
	if out.has("scheduled_spawns") and typeof(out.scheduled_spawns) == TYPE_ARRAY:
		for item in out.scheduled_spawns:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			normalized_scheduled.append({
				"hp": max(1, int(item.get("hp", 1))),
				"count": max(1, int(item.get("count", 1))),
				"x": int(item.get("x", 0)),
				"y": int(item.get("y", 0)),
				"spawn_after_player_turns": max(0, int(item.get("spawn_after_player_turns", 0)))
			})
	out["scheduled_spawns"] = normalized_scheduled

	var normalized_start := []
	if out.has("start_monsters") and typeof(out.start_monsters) == TYPE_ARRAY:
		for item in out.start_monsters:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			normalized_start.append({
				"hp": max(1, int(item.get("hp", 1))),
				"x": int(item.get("x", 0)),
				"y": int(item.get("y", 0))
			})
	out["start_monsters"] = normalized_start

	var normalized_obstacles := []
	if out.has("obstacles") and typeof(out.obstacles) == TYPE_ARRAY:
		for item in out.obstacles:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var o_type = str(item.get("type", "breakable"))
			var obstacle_data = {
				"x": int(item.get("x", 0)),
				"y": int(item.get("y", 0)),
				"type": ("wall" if o_type == "wall" else "breakable")
			}
			if obstacle_data["type"] == "breakable":
				obstacle_data["hp"] = max(1, int(item.get("hp", 1)))
			if item.has("spawn_on_destroy") and typeof(item.spawn_on_destroy) == TYPE_DICTIONARY:
				var sp = item.spawn_on_destroy
				obstacle_data["spawn_on_destroy"] = {
					"hp": max(1, int(sp.get("hp", 1))),
					"count": max(1, int(sp.get("count", 1)))
				}
			normalized_obstacles.append(obstacle_data)
	out["obstacles"] = normalized_obstacles
	if data.has("boss_units") and typeof(data.boss_units) == TYPE_ARRAY:
		out["boss_units"] = data.boss_units.duplicate(true)
	var cell_cap: int = maxi(1, int(out.get("cols", 7)) * int(out.get("enemy_rows", 6)))
	if out.has("strong_monsters"):
		out["strong_monsters"] = clampi(int(out.get("strong_monsters", 0)), 0, cell_cap)
	return out

func _emit_start():
	_save_progress()
	emit_signal("level_started", current_level)

func set_current_level(level: int):
	var mx: int = get_max_level_number()
	current_level = clampi(level, 1, mx)
	is_campaign_started = true
	_save_progress()

func get_available_level_numbers() -> Array:
	var result: Array = [1]
	var dir := DirAccess.open("res://levels")
	if dir:
		dir.list_dir_begin()
		var name = dir.get_next()
		while name != "":
			if not dir.current_is_dir() and name.ends_with(".json") and name.begins_with("level_"):
				var base = name.get_basename() # e.g., level_002
				var num_str = base.substr(6) # after 'level_'
				if num_str.is_valid_int():
					var n = int(num_str)
					if n >= 1:
						result.append(n)
			name = dir.get_next()
		dir.list_dir_end()
	# Уникализируем и сортируем
	var unique := {}
	for n in result:
		unique[n] = true
	var out: Array = []
	for k in unique.keys():
		out.append(k)
	out.sort()
	return out

func get_max_level_number() -> int:
	var nums := get_available_level_numbers()
	var max_num := 1
	for n in nums:
		max_num = maxi(max_num, int(n))
	return max_num

func add_coins(amount: int):
	if amount < 0:
		return
	player_coins += amount
	_commit_balance()

func set_coins_cheat(amount: int) -> void:
	player_coins = maxi(0, amount)
	_commit_balance()

# Persist the debit and the item together before notifying synchronous listeners.
func _commit_balance() -> void:
	_save_progress()
	emit_signal("coins_changed", player_coins)

func _debit_coins(amount: int) -> bool:
	if amount < 0 or player_coins < amount:
		return false
	player_coins -= amount
	return true

func spend_coins(amount: int) -> bool:
	if not _debit_coins(amount):
		return false
	_commit_balance()
	return true

func get_coins() -> int:
	return player_coins

func _ensure_golden_pass_arrays() -> void:
	while golden_pass_free_claimed.size() < GOLDEN_PASS_TIER_COUNT:
		golden_pass_free_claimed.append(false)
	while golden_pass_premium_claimed.size() < GOLDEN_PASS_TIER_COUNT:
		golden_pass_premium_claimed.append(false)
	if golden_pass_unlocked_tiers < 1:
		golden_pass_unlocked_tiers = 1
	golden_pass_unlocked_tiers = min(golden_pass_unlocked_tiers, GOLDEN_PASS_TIER_COUNT)

func _calendar_date_key_from_unix(unix_sec: int) -> String:
	var d := Time.get_datetime_dict_from_unix_time(unix_sec)
	return "%04d-%02d-%02d" % [int(d.year), int(d.month), int(d.day)]

func tick_golden_pass_daily_login() -> void:
	_ensure_golden_pass_arrays()
	var today := _calendar_date_key_from_unix(int(Time.get_unix_time_from_system()))
	if golden_pass_last_calendar_date == today:
		return
	if golden_pass_last_calendar_date != "":
		golden_pass_unlocked_tiers = min(golden_pass_unlocked_tiers + 1, GOLDEN_PASS_TIER_COUNT)
	golden_pass_last_calendar_date = today
	_save_progress()
	emit_signal("golden_pass_state_changed")

func get_golden_pass_unlocked_tiers() -> int:
	_ensure_golden_pass_arrays()
	return golden_pass_unlocked_tiers

func is_golden_pass_purchased() -> bool:
	return golden_pass_purchased

func is_golden_pass_free_claimed(tier_index: int) -> bool:
	_ensure_golden_pass_arrays()
	if tier_index < 0 or tier_index >= golden_pass_free_claimed.size():
		return false
	return bool(golden_pass_free_claimed[tier_index])

func is_golden_pass_premium_claimed(tier_index: int) -> bool:
	_ensure_golden_pass_arrays()
	if tier_index < 0 or tier_index >= golden_pass_premium_claimed.size():
		return false
	return bool(golden_pass_premium_claimed[tier_index])

func can_claim_golden_pass_free(tier_index: int) -> bool:
	return tier_index >= 0 and tier_index < get_golden_pass_unlocked_tiers() and not is_golden_pass_free_claimed(tier_index)

func can_claim_golden_pass_premium(tier_index: int) -> bool:
	return golden_pass_purchased and tier_index >= 0 and tier_index < get_golden_pass_unlocked_tiers() and not is_golden_pass_premium_claimed(tier_index)

func claim_golden_pass_free(tier_index: int) -> bool:
	if not can_claim_golden_pass_free(tier_index):
		return false
	return _claim_golden_pass_reward(tier_index, "free", golden_pass_free_claimed)

func claim_golden_pass_premium(tier_index: int) -> bool:
	if not can_claim_golden_pass_premium(tier_index):
		return false
	return _claim_golden_pass_reward(tier_index, "premium", golden_pass_premium_claimed)

func _claim_golden_pass_reward(tier_index: int, track: String, claimed: Array) -> bool:
	var reward := get_golden_pass_tier_reward(tier_index)
	if not reward.has(track):
		return false
	var applied := _apply_golden_pass_reward_silent(reward[track])
	if not applied.ok:
		return false
	claimed[tier_index] = true
	_save_progress()
	if applied.emit_coins:
		emit_signal("coins_changed", player_coins)
	if applied.emit_boosters:
		emit_signal("boosters_changed")
	emit_signal("golden_pass_state_changed")
	return true

func get_golden_pass_pending_claim_count() -> int:
	_ensure_golden_pass_arrays()
	var pending := 0
	for tier_index in range(GOLDEN_PASS_TIER_COUNT):
		if can_claim_golden_pass_free(tier_index):
			pending += 1
		if can_claim_golden_pass_premium(tier_index):
			pending += 1
	return pending

func claim_all_golden_pass_rewards() -> int:
	_ensure_golden_pass_arrays()
	var claimed_slots := 0
	var need_coins_signal := false
	var need_boosters_signal := false
	for tier_index in range(GOLDEN_PASS_TIER_COUNT):
		if can_claim_golden_pass_free(tier_index):
			var reward_free: Dictionary = get_golden_pass_tier_reward(tier_index)
			if reward_free.has("free"):
				var applied_free: Dictionary = _apply_golden_pass_reward_silent(reward_free["free"])
				if applied_free.get("ok", false):
					golden_pass_free_claimed[tier_index] = true
					claimed_slots += 1
					if applied_free.get("emit_coins", false):
						need_coins_signal = true
					if applied_free.get("emit_boosters", false):
						need_boosters_signal = true
		if can_claim_golden_pass_premium(tier_index):
			var reward_prem: Dictionary = get_golden_pass_tier_reward(tier_index)
			if reward_prem.has("premium"):
				var applied_prem: Dictionary = _apply_golden_pass_reward_silent(reward_prem["premium"])
				if applied_prem.get("ok", false):
					golden_pass_premium_claimed[tier_index] = true
					claimed_slots += 1
					if applied_prem.get("emit_coins", false):
						need_coins_signal = true
					if applied_prem.get("emit_boosters", false):
						need_boosters_signal = true
	if claimed_slots == 0:
		return 0
	_save_progress()
	if need_coins_signal:
		emit_signal("coins_changed", player_coins)
	if need_boosters_signal:
		emit_signal("boosters_changed")
	emit_signal("golden_pass_state_changed")
	return claimed_slots

func purchase_golden_pass_with_coins() -> bool:
	if golden_pass_purchased:
		return true
	if not _debit_coins(GOLDEN_PASS_PREMIUM_PRICE_COINS):
		return false
	golden_pass_purchased = true
	_commit_balance()
	emit_signal("golden_pass_state_changed")
	return true

func _booster_type_from_pass_id(pass_id: String) -> BoosterType:
	match pass_id:
		"hammer": return BoosterType.HAMMER
		"row_blast": return BoosterType.ROW_BLAST
		"shuffle": return BoosterType.SHUFFLE
		"freeze": return BoosterType.FREEZE
		_: return BoosterType.HAMMER

func _apply_golden_pass_reward_silent(entry: Dictionary) -> Dictionary:
	var out := {"ok": false, "emit_coins": false, "emit_boosters": false}
	var kind: String = str(entry.get("kind", ""))
	match kind:
		"coins":
			var amt: int = int(entry.get("amount", 0))
			if amt <= 0:
				return out
			player_coins += amt
			out.ok = true
			out.emit_coins = true
			return out
		"booster":
			var bid: String = str(entry.get("id", "hammer"))
			var n: int = int(entry.get("amount", 1))
			if n <= 0:
				return out
			var bt := _booster_type_from_pass_id(bid)
			booster_counts[bt] = booster_counts.get(bt, 0) + n
			out.ok = true
			out.emit_boosters = true
			return out
		"bonus_chip":
			var chip: String = str(entry.get("id", "bomb"))
			var c: int = int(entry.get("amount", 1))
			if c <= 0 or not prelevel_boosts.has(chip):
				return out
			prelevel_boosts[chip] += c
			out.ok = true
			return out
		_:
			return out

func get_golden_pass_tier_reward(tier_index: int) -> Dictionary:
	var rows: Array = [
		{"free": {"kind": "coins", "amount": 40}, "premium": {"kind": "coins", "amount": 120}},
		{"free": {"kind": "booster", "id": "hammer", "amount": 1}, "premium": {"kind": "booster", "id": "hammer", "amount": 2}},
		{"free": {"kind": "coins", "amount": 60}, "premium": {"kind": "bonus_chip", "id": "bomb", "amount": 2}},
		{"free": {"kind": "booster", "id": "row_blast", "amount": 1}, "premium": {"kind": "booster", "id": "row_blast", "amount": 2}},
		{"free": {"kind": "bonus_chip", "id": "arrow", "amount": 1}, "premium": {"kind": "coins", "amount": 200}},
		{"free": {"kind": "coins", "amount": 50}, "premium": {"kind": "bonus_chip", "id": "rainbow", "amount": 2}},
		{"free": {"kind": "booster", "id": "shuffle", "amount": 1}, "premium": {"kind": "booster", "id": "shuffle", "amount": 3}},
		{"free": {"kind": "coins", "amount": 70}, "premium": {"kind": "coins", "amount": 180}},
		{"free": {"kind": "bonus_chip", "id": "bomb", "amount": 1}, "premium": {"kind": "bonus_chip", "id": "bomb", "amount": 4}},
		{"free": {"kind": "booster", "id": "freeze", "amount": 1}, "premium": {"kind": "booster", "id": "freeze", "amount": 2}},
		{"free": {"kind": "coins", "amount": 80}, "premium": {"kind": "bonus_chip", "id": "arrow", "amount": 3}},
		{"free": {"kind": "booster", "id": "hammer", "amount": 1}, "premium": {"kind": "coins", "amount": 250}},
		{"free": {"kind": "coins", "amount": 55}, "premium": {"kind": "booster", "id": "row_blast", "amount": 3}},
		{"free": {"kind": "bonus_chip", "id": "rainbow", "amount": 1}, "premium": {"kind": "bonus_chip", "id": "rainbow", "amount": 3}},
		{"free": {"kind": "booster", "id": "shuffle", "amount": 1}, "premium": {"kind": "coins", "amount": 220}},
		{"free": {"kind": "coins", "amount": 90}, "premium": {"kind": "booster", "id": "hammer", "amount": 3}},
		{"free": {"kind": "bonus_chip", "id": "bomb", "amount": 2}, "premium": {"kind": "bonus_chip", "id": "bomb", "amount": 3}},
		{"free": {"kind": "booster", "id": "row_blast", "amount": 1}, "premium": {"kind": "booster", "id": "freeze", "amount": 3}},
		{"free": {"kind": "coins", "amount": 100}, "premium": {"kind": "coins", "amount": 300}},
		{"free": {"kind": "booster", "id": "freeze", "amount": 1}, "premium": {"kind": "bonus_chip", "id": "arrow", "amount": 4}},
		{"free": {"kind": "coins", "amount": 65}, "premium": {"kind": "booster", "id": "shuffle", "amount": 2}},
		{"free": {"kind": "bonus_chip", "id": "arrow", "amount": 2}, "premium": {"kind": "coins", "amount": 280}},
		{"free": {"kind": "booster", "id": "hammer", "amount": 2}, "premium": {"kind": "bonus_chip", "id": "rainbow", "amount": 2}},
		{"free": {"kind": "coins", "amount": 75}, "premium": {"kind": "booster", "id": "row_blast", "amount": 2}},
		{"free": {"kind": "bonus_chip", "id": "bomb", "amount": 1}, "premium": {"kind": "coins", "amount": 350}},
		{"free": {"kind": "booster", "id": "shuffle", "amount": 1}, "premium": {"kind": "booster", "id": "hammer", "amount": 4}},
		{"free": {"kind": "coins", "amount": 95}, "premium": {"kind": "bonus_chip", "id": "bomb", "amount": 5}},
		{"free": {"kind": "booster", "id": "row_blast", "amount": 1}, "premium": {"kind": "coins", "amount": 400}},
		{"free": {"kind": "bonus_chip", "id": "rainbow", "amount": 2}, "premium": {"kind": "booster", "id": "freeze", "amount": 4}},
		{"free": {"kind": "coins", "amount": 150}, "premium": {"kind": "coins", "amount": 500}},
	]
	if tier_index < 0 or tier_index >= rows.size():
		return {}
	return rows[tier_index]

func use_booster(type: BoosterType) -> bool:
	if not is_ingame_booster_unlocked_at_current_level(type):
		return false
	if booster_counts.get(type, 0) > 0:
		booster_counts[type] -= 1
		_save_progress()
		emit_signal("boosters_changed")
		return true
	return false

func get_ingame_booster_pack_quantity(type: BoosterType) -> int:
	if type == BoosterType.HAMMER:
		return 3
	return 1

func buy_booster(type: BoosterType) -> bool:
	if not is_ingame_booster_unlocked_at_current_level(type):
		return false
	var qty := get_ingame_booster_pack_quantity(type)
	if not _debit_coins(INGAME_BOOSTER_PACK_COST):
		return false
	booster_counts[type] = booster_counts.get(type, 0) + qty
	_commit_balance()
	emit_signal("boosters_changed")
	return true

func get_booster_count(type: BoosterType) -> int:
	return booster_counts.get(type, 0)

func get_booster_display_name(type: BoosterType) -> String:
	match type:
		BoosterType.HAMMER:
			return "Водный шар"
		BoosterType.ROW_BLAST:
			return "Огненная стрела"
		BoosterType.SHUFFLE:
			return "Вихрь"
		BoosterType.FREEZE:
			return "Корни"
		_:
			return "Бустер"

func get_booster_icon_path(type: BoosterType) -> String:
	match type:
		BoosterType.HAMMER:
			return "res://textures/Booster_Water_Ball.png"
		BoosterType.ROW_BLAST:
			return "res://textures/Booster_Fire_Arrow.png"
		BoosterType.SHUFFLE:
			return "res://textures/Booster_Whirlwind.png"
		BoosterType.FREEZE:
			return "res://textures/Booster_Roots.png"
		_:
			return ""

func purchase_starter_pack():
	if not starter_pack_purchased:
		player_coins += 1000
		for type in [BoosterType.HAMMER, BoosterType.ROW_BLAST, BoosterType.SHUFFLE, BoosterType.FREEZE]:
			booster_counts[type] = booster_counts.get(type, 0) + 4
		starter_pack_purchased = true
		_save_progress()
		emit_signal("coins_changed", player_coins)
		emit_signal("boosters_changed")

func purchase_medium_pack():
	player_coins += 2500
	for type in [BoosterType.HAMMER, BoosterType.ROW_BLAST, BoosterType.SHUFFLE, BoosterType.FREEZE]:
		booster_counts[type] = booster_counts.get(type, 0) + 5
	_save_progress()
	emit_signal("coins_changed", player_coins)
	emit_signal("boosters_changed")

func purchase_best_pack():
	player_coins += 5000
	for type in [BoosterType.HAMMER, BoosterType.ROW_BLAST, BoosterType.SHUFFLE, BoosterType.FREEZE]:
		booster_counts[type] = booster_counts.get(type, 0) + 10
	_save_progress()
	emit_signal("coins_changed", player_coins)
	emit_signal("boosters_changed")

func is_starter_pack_purchased() -> bool:
	return starter_pack_purchased

func _progress_path() -> String:
	return SAVE_PATH

func _save_progress():
	if _editor_test_mode:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "current_level", current_level)
	cfg.set_value("progress", "max_unlocked_level", max_unlocked_level)
	cfg.set_value("progress", "is_campaign_started", is_campaign_started)
	cfg.set_value("progress", "player_coins", player_coins)
	cfg.set_value("progress", "starter_pack_purchased", starter_pack_purchased)
	
	# Сохранение win streak и шлема Морта
	cfg.set_value("mort_helmet", "level", mort_helmet_level)
	cfg.set_value("mort_helmet", "win_streak", win_streak)
	cfg.set_value("mort_helmet", "unlocked", mort_helmet_unlocked)
	cfg.set_value("mort_helmet", "tutorial_shown", mort_helmet_tutorial_shown)
	
	# Сохранение предуровневых усилений
	cfg.set_value("prelevel_boosts", "bomb", prelevel_boosts["bomb"])
	cfg.set_value("prelevel_boosts", "arrow", prelevel_boosts["arrow"])
	cfg.set_value("prelevel_boosts", "rainbow", prelevel_boosts["rainbow"])
	
	# Сохранение бустеров
	cfg.set_value("boosters", "hammer", booster_counts.get(BoosterType.HAMMER, INITIAL_BOOSTERS))
	cfg.set_value("boosters", "row_blast", booster_counts.get(BoosterType.ROW_BLAST, INITIAL_BOOSTERS))
	cfg.set_value("boosters", "shuffle", booster_counts.get(BoosterType.SHUFFLE, INITIAL_BOOSTERS))
	cfg.set_value("boosters", "freeze", booster_counts.get(BoosterType.FREEZE, INITIAL_BOOSTERS))
	cfg.set_value("boosters", "hammer_tutorial_shown", hammer_booster_tutorial_shown)
	cfg.set_value("boosters", "row_blast_tutorial_shown", row_blast_booster_tutorial_shown)
	cfg.set_value("boosters", "shuffle_tutorial_shown", shuffle_booster_tutorial_shown)
	cfg.set_value("boosters", "freeze_tutorial_shown", freeze_booster_tutorial_shown)
	cfg.set_value("boosters", "unlock_bonus_hammer", bool(ingame_booster_unlock_bonus_claimed.get(BoosterType.HAMMER, false)))
	cfg.set_value("boosters", "unlock_bonus_row_blast", bool(ingame_booster_unlock_bonus_claimed.get(BoosterType.ROW_BLAST, false)))
	cfg.set_value("boosters", "unlock_bonus_shuffle", bool(ingame_booster_unlock_bonus_claimed.get(BoosterType.SHUFFLE, false)))
	cfg.set_value("boosters", "unlock_bonus_freeze", bool(ingame_booster_unlock_bonus_claimed.get(BoosterType.FREEZE, false)))
	
	cfg.set_value("golden_pass", "purchased", golden_pass_purchased)
	cfg.set_value("golden_pass", "last_calendar_date", golden_pass_last_calendar_date)
	cfg.set_value("golden_pass", "unlocked_tiers", golden_pass_unlocked_tiers)
	cfg.set_value("golden_pass", "free_claimed", golden_pass_free_claimed)
	cfg.set_value("golden_pass", "premium_claimed", golden_pass_premium_claimed)
	
	cfg.save(_progress_path())

func _load_progress():
	if _editor_test_mode:
		return
	var cfg := ConfigFile.new()
	var err = cfg.load(_progress_path())
	if err == OK:
		current_level = int(cfg.get_value("progress", "current_level", 1))
		max_unlocked_level = int(cfg.get_value("progress", "max_unlocked_level", 1))
		is_campaign_started = bool(cfg.get_value("progress", "is_campaign_started", false))
		player_coins = int(cfg.get_value("progress", "player_coins", INITIAL_COINS))
		starter_pack_purchased = bool(cfg.get_value("progress", "starter_pack_purchased", false))
		
		# Загрузка win streak и шлема Морта
		mort_helmet_level = int(cfg.get_value("mort_helmet", "level", 0))
		win_streak = int(cfg.get_value("mort_helmet", "win_streak", 0))
		mort_helmet_unlocked = bool(cfg.get_value("mort_helmet", "unlocked", false))
		mort_helmet_tutorial_shown = bool(cfg.get_value("mort_helmet", "tutorial_shown", false))
		# Защита от рассинхрона: если фича не открыта, но в save оказался win_streak,
		# обнуляем серию, чтобы не выдавать бонусы до 11 уровня.
		if not mort_helmet_unlocked:
			win_streak = 0
			mort_helmet_level = 0
		
		# Загрузка предуровневых усилений
		prelevel_boosts["bomb"] = int(cfg.get_value("prelevel_boosts", "bomb", 3))
		prelevel_boosts["arrow"] = int(cfg.get_value("prelevel_boosts", "arrow", 3))
		prelevel_boosts["rainbow"] = int(cfg.get_value("prelevel_boosts", "rainbow", 3))
		
		# Загрузка бустеров
		booster_counts[BoosterType.HAMMER] = int(cfg.get_value("boosters", "hammer", INITIAL_BOOSTERS))
		booster_counts[BoosterType.ROW_BLAST] = int(cfg.get_value("boosters", "row_blast", INITIAL_BOOSTERS))
		booster_counts[BoosterType.SHUFFLE] = int(cfg.get_value("boosters", "shuffle", INITIAL_BOOSTERS))
		booster_counts[BoosterType.FREEZE] = int(cfg.get_value("boosters", "freeze", INITIAL_BOOSTERS))
		hammer_booster_tutorial_shown = bool(cfg.get_value("boosters", "hammer_tutorial_shown", false))
		row_blast_booster_tutorial_shown = bool(cfg.get_value("boosters", "row_blast_tutorial_shown", false))
		shuffle_booster_tutorial_shown = bool(cfg.get_value("boosters", "shuffle_tutorial_shown", false))
		freeze_booster_tutorial_shown = bool(cfg.get_value("boosters", "freeze_tutorial_shown", false))
		ingame_booster_unlock_bonus_claimed[BoosterType.HAMMER] = bool(cfg.get_value("boosters", "unlock_bonus_hammer", false))
		ingame_booster_unlock_bonus_claimed[BoosterType.ROW_BLAST] = bool(cfg.get_value("boosters", "unlock_bonus_row_blast", false))
		ingame_booster_unlock_bonus_claimed[BoosterType.SHUFFLE] = bool(cfg.get_value("boosters", "unlock_bonus_shuffle", false))
		ingame_booster_unlock_bonus_claimed[BoosterType.FREEZE] = bool(cfg.get_value("boosters", "unlock_bonus_freeze", false))
		
		golden_pass_purchased = bool(cfg.get_value("golden_pass", "purchased", false))
		golden_pass_last_calendar_date = str(cfg.get_value("golden_pass", "last_calendar_date", ""))
		golden_pass_unlocked_tiers = int(cfg.get_value("golden_pass", "unlocked_tiers", 1))
		var fc = cfg.get_value("golden_pass", "free_claimed", [])
		var pc = cfg.get_value("golden_pass", "premium_claimed", [])
		if typeof(fc) == TYPE_ARRAY:
			golden_pass_free_claimed = fc.duplicate()
		else:
			golden_pass_free_claimed = []
		if typeof(pc) == TYPE_ARRAY:
			golden_pass_premium_claimed = pc.duplicate()
		else:
			golden_pass_premium_claimed = []
		_ensure_golden_pass_arrays()
		var max_level_num: int = get_max_level_number()
		current_level = clampi(current_level, 1, max_level_num)
		max_unlocked_level = clampi(max_unlocked_level, 1, max_level_num)
		if current_level > max_unlocked_level:
			max_unlocked_level = current_level
	else:
		_ensure_golden_pass_arrays()

