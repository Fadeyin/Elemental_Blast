extends Control

class_name LevelEditor

const StartChips = preload("res://scripts/start_chips.gd")
const COLS := 8
const ENEMY_ROWS := 10
const ROWS := 16
const LEVEL_PATH_TEMPLATE := "res://levels/level_%03d.json"
const USER_LEVEL_DIR := "user://editor_levels"
const USER_LEVEL_PATH_TEMPLATE := USER_LEVEL_DIR + "/level_%03d.json"
const BOSS_TEXTURE_TIER := 100
const MONSTER_TEXTURES := {
	1: preload("res://textures/Monster_1_lvl.png"),
	2: preload("res://textures/Monster_2_lvl.png"),
	3: preload("res://textures/Monster_3_lvl.png"),
	4: preload("res://textures/Monster_4_lvl.png"),
	5: preload("res://textures/Monster_5_lvl.png"),
	BOSS_TEXTURE_TIER: preload("res://textures/Monster_Boss.png")
}
const OBSTACLE_COLOR := Color(0.4, 0.35, 0.3, 1.0)
const WALL_COLOR := Color(0.36, 0.38, 0.45, 1.0)
const GRID_CELL_MIN_SIZE := 46
const GRID_CELL_MAX_SIZE := 82
const BOSS_CELL_COLOR := Color(0.52, 0.22, 0.62, 1.0)
const TEX_UI_PORTAL := preload("res://textures/ui_portal_spawn.png")
const TEX_WALL := preload("res://textures/obstacle_wall.png")

enum BrushMode { START_MONSTER, SCHEDULED_MONSTER, OBSTACLE, BOSS, ERASE }

var _level_data := {}
var _current_file_path := ""
var _current_level_number: int = 1
var _dirty: bool = false
var _brush_mode: int = BrushMode.START_MONSTER
var _selected_hp: int = 1
var _selected_obstacle_hp: int = 2
var _selected_spawn_delay: int = 1
var _selected_spawn_count: int = 1
var _selected_cell := Vector2i(0, 0)
var _entity_refs := []
var _pending_level_switch: int = -1
var _last_grid_cell_size: int = 0
var _status_message: String = ""
var _json_export_popup: PopupMenu

@onready var _level_spin: SpinBox = $Root/TopActions/LevelSpin
@onready var _mode_option: OptionButton = $Root/ToolsScroll/Tools/ModeOption
@onready var _monster_hp_spin: SpinBox = $Root/ToolsScroll/Tools/MonsterHpSpin
@onready var _obstacle_hp_spin: SpinBox = $Root/ToolsScroll/Tools/ObstacleHpSpin
@onready var _spawn_delay_spin: SpinBox = $Root/ToolsScroll/Tools/SpawnDelaySpin
@onready var _spawn_count_spin: SpinBox = $Root/ToolsScroll/Tools/SpawnCountSpin
@onready var _moves_spin: SpinBox = $Root/ToolsScroll/Tools/MovesSpin
@onready var _obstacle_type_option: OptionButton = $Root/ToolsScroll/Tools/ObstacleTypeOption
@onready var _spawn_on_break_check: CheckBox = $Root/ToolsScroll/Tools/SpawnOnBreakCheck
@onready var _spawn_on_break_hp_spin: SpinBox = $Root/ToolsScroll/Tools/SpawnOnBreakHpSpin
@onready var _spawn_on_break_count_spin: SpinBox = $Root/ToolsScroll/Tools/SpawnOnBreakCountSpin
@onready var _boss_hp_spin: SpinBox = $Root/ToolsScroll/Tools/BossHpSpin
@onready var _boss_width_spin: SpinBox = $Root/ToolsScroll/Tools/BossWidthSpin
@onready var _boss_height_spin: SpinBox = $Root/ToolsScroll/Tools/BossHeightSpin
@onready var _boss_sprite_spin: SpinBox = $Root/ToolsScroll/Tools/BossSpriteSpin
@onready var _grid: GridContainer = $Root/CenterPanel/CenterWrap/GridWrap/Grid
@onready var _status_label: Label = $Root/BottomPanel/StatusLabel
@onready var _counts_label: Label = $Root/BottomPanel/CountsLabel
@onready var _only_selected_check: CheckBox = $Root/BottomPanel/OnlySelectedCheck
@onready var _selected_cell_label: Label = $Root/BottomPanel/SelectedCellLabel
@onready var _entities_list: ItemList = $Root/BottomPanel/EntitiesList
@onready var _confirm_switch: ConfirmationDialog = $ConfirmSwitchDialog

func _ready() -> void:
	_level_data = _new_level_template()
	_init_controls()
	_build_grid()
	_connect_buttons()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_size_changed)
	if LevelManager.is_editor_test_mode():
		var draft := LevelManager.finish_editor_test()
		if not draft.is_empty():
			_current_level_number = draft.number
			_current_file_path = draft.path
			_level_data = draft.data
			_prepare_level_data()
			_dirty = draft.dirty
			_status_message = "Возврат из теста"
			_refresh_ui()
			return
	_autoload_current_level()

func _new_level_template() -> Dictionary:
	return {
		"cols": COLS,
		"rows": ROWS,
		"enemy_rows": ENEMY_ROWS,
		"moves": 20,
		"start_monsters": [],
		"scheduled_spawns": [],
		"boss_units": [],
		"obstacles": [],
		"seed": int(Time.get_unix_time_from_system())
	}

func _init_controls() -> void:
	$Root/TopActions.columns = 4
	$Root/TopActions/NewButton.text = "Новый"
	$Root/TopActions/ClearAllButton.text = "Очистить всё"
	$Root/TopActions/PrevLevelButton.text = "-"
	$Root/TopActions/GoToLevelButton.text = "Откр."
	$Root/TopActions/NextLevelButton.text = "+"
	$Root/TopActions/LoadButton.text = "Импорт"
	$Root/TopActions/SaveButton.text = "Сохр."
	$Root/TopActions/ExportJsonButton.text = "JSON"
	$Root/TopActions/TestButton.text = "Тест"
	$Root/TopActions/BackButton.text = "Меню"
	$Root/TopActions/ExportZipButton.visible = false
	$Root/TopActions/CopyJsonButton.visible = false

	_mode_option.clear()
	_mode_option.add_item("Монстр на поле")
	_mode_option.add_item("Портал / спавн")
	_mode_option.add_item("Препятствие")
	_mode_option.add_item("Босс")
	_mode_option.add_item("Ластик")
	_mode_option.add_item("Шкала волн")
	_mode_option.add_item("Блок поля")
	_mode_option.add_item("Стартовые фишки")
	_mode_option.item_selected.connect(func(i: int):
		if i == _mode_option.item_count - 3:
			_mode_option.select(_brush_mode)
			var schedule = preload("res://scripts/wave_schedule.gd").new()
			add_child(schedule)
			schedule.event_selected.connect(_select_wave)
			schedule.show_schedule(_level_data)
			return
		if i == _mode_option.item_count - 2:
			_mode_option.select(_brush_mode)
			var block = preload("res://scripts/level_block_dialog.gd").new()
			add_child(block)
			block.applied.connect(_apply_block)
			block.open_level(_level_data)
			return
		if i == _mode_option.item_count - 1:
			_mode_option.select(_brush_mode)
			var dialog = preload("res://scripts/start_chips_dialog.gd").new()
			add_child(dialog)
			dialog.applied.connect(_apply_start_chips)
			dialog.open_mask(_level_data.get("start_chips", StartChips.EMPTY))
			return
		_brush_mode = i
		_refresh_ui()
	)

	_obstacle_type_option.clear()
	_obstacle_type_option.add_item("Разрушаемое")
	_obstacle_type_option.add_item("Неразрушаемое")
	_obstacle_type_option.item_selected.connect(func(_i: int): _refresh_ui())
	_spawn_on_break_check.toggled.connect(func(_v: bool): _refresh_ui())

	_monster_hp_spin.value_changed.connect(func(v: float): _selected_hp = max(1, int(v)))
	_obstacle_hp_spin.value_changed.connect(func(v: float): _selected_obstacle_hp = max(1, int(v)))
	_spawn_delay_spin.value_changed.connect(func(v: float): _selected_spawn_delay = max(0, int(v)))
	_spawn_count_spin.value_changed.connect(func(v: float): _selected_spawn_count = max(1, int(v)))
	_spawn_on_break_hp_spin.value_changed.connect(func(_v: float): pass)
	_spawn_on_break_count_spin.value_changed.connect(func(_v: float): pass)
	_boss_hp_spin.value_changed.connect(func(_v: float): pass)
	_boss_width_spin.value_changed.connect(func(_v: float): pass)
	_boss_height_spin.value_changed.connect(func(_v: float): pass)
	_boss_sprite_spin.value_changed.connect(func(_v: float): pass)
	_moves_spin.value_changed.connect(func(v: float):
		_level_data["moves"] = max(1, int(v))
		_dirty = true
	)
	_only_selected_check.toggled.connect(func(_v: bool): _refresh_entity_list())

	_level_spin.min_value = 1
	_level_spin.max_value = 999
	_level_spin.custom_minimum_size.x = 100
	_mode_option.custom_minimum_size.x = 150
	_monster_hp_spin.custom_minimum_size.x = 104
	_obstacle_hp_spin.custom_minimum_size.x = 104
	_spawn_delay_spin.prefix = "Ход"
	_spawn_delay_spin.custom_minimum_size.x = 124
	_spawn_count_spin.custom_minimum_size.x = 112
	_moves_spin.custom_minimum_size.x = 108
	_obstacle_type_option.custom_minimum_size.x = 142
	_spawn_on_break_hp_spin.custom_minimum_size.x = 96
	_spawn_on_break_count_spin.custom_minimum_size.x = 112
	_boss_hp_spin.custom_minimum_size.x = 96
	_boss_width_spin.custom_minimum_size.x = 72
	_boss_height_spin.custom_minimum_size.x = 72
	_boss_sprite_spin.custom_minimum_size.x = 88

	for s in [_level_spin, _monster_hp_spin, _obstacle_hp_spin, _spawn_delay_spin, _spawn_count_spin, _moves_spin, _spawn_on_break_hp_spin, _spawn_on_break_count_spin, _boss_hp_spin, _boss_width_spin, _boss_height_spin, _boss_sprite_spin]:
		s.editable = true

	_boss_hp_spin.min_value = 1
	_boss_hp_spin.max_value = 200
	_boss_hp_spin.value = 28
	_boss_width_spin.min_value = 1
	_boss_width_spin.max_value = mini(4, COLS)
	_boss_width_spin.value = 2
	_boss_height_spin.min_value = 1
	_boss_height_spin.max_value = mini(4, ENEMY_ROWS)
	_boss_height_spin.value = 2
	_boss_sprite_spin.min_value = 1
	_boss_sprite_spin.max_value = 5
	_boss_sprite_spin.value = 1

	$Root/TopActions/NewButton.tooltip_text = "Очистить текущий номер уровня и начать заново"
	$Root/TopActions/ClearAllButton.tooltip_text = "Удалить монстров, очереди спавна, препятствия и боссов (ходы и номер уровня сохраняются)"
	$Root/TopActions/PrevLevelButton.tooltip_text = "Предыдущий уровень"
	$Root/TopActions/GoToLevelButton.tooltip_text = "Открыть уровень с указанным номером"
	$Root/TopActions/NextLevelButton.tooltip_text = "Следующий уровень"
	$Root/TopActions/LoadButton.tooltip_text = "Загрузить JSON-файл уровня"
	$Root/TopActions/SaveButton.tooltip_text = "Сохранить черновик в user://editor_levels"
	$Root/TopActions/ExportJsonButton.tooltip_text = "Копировать JSON, сохранить в экспорт или выбрать файл на устройстве"
	$Root/TopActions/ExportZipButton.tooltip_text = "Собрать ZIP из встроенных уровней"
	$Root/TopActions/CopyJsonButton.tooltip_text = "Скопировать JSON текущего уровня"
	$Root/TopActions/TestButton.tooltip_text = "Запустить текущий уровень без выхода из редактора"

	for c in [
		$Root/TopActions/NewButton,
		$Root/TopActions/ClearAllButton,
		$Root/TopActions/PrevLevelButton,
		$Root/TopActions/GoToLevelButton,
		$Root/TopActions/NextLevelButton,
		$Root/TopActions/LoadButton,
		$Root/TopActions/SaveButton,
		$Root/TopActions/ExportJsonButton,
		$Root/TopActions/ExportZipButton,
		$Root/TopActions/CopyJsonButton,
		$Root/TopActions/TestButton,
		$Root/TopActions/BackButton,
		_mode_option,
		_monster_hp_spin,
		_obstacle_hp_spin,
		_spawn_delay_spin,
		_spawn_count_spin,
		_moves_spin,
		_obstacle_type_option,
		_spawn_on_break_check,
		_spawn_on_break_hp_spin,
		_spawn_on_break_count_spin,
		_boss_hp_spin,
		_boss_width_spin,
		_boss_height_spin,
		_boss_sprite_spin
	]:
		if c is Control:
			c.add_theme_font_size_override("font_size", 13)
			if c is BaseButton:
				c.custom_minimum_size.y = 32

	_confirm_switch.dialog_text = "Сохранить текущий уровень перед переходом?"
	_confirm_switch.get_ok_button().text = "Сохранить и перейти"
	var discard_btn = _confirm_switch.add_button("Перейти без сохранения", false, "discard")
	discard_btn.pressed.connect(_on_switch_discard_pressed)
	_confirm_switch.confirmed.connect(_on_switch_save_pressed)
	_json_export_popup = PopupMenu.new()
	_json_export_popup.name = "JsonExportPopup"
	add_child(_json_export_popup)
	_json_export_popup.add_item("Копировать в буфер", 0)
	_json_export_popup.add_item("Сохранить в user://exports", 1)
	_json_export_popup.add_item("Сохранить файлом на устройство...", 2)
	_json_export_popup.id_pressed.connect(_on_json_export_popup_id_pressed)

func _build_grid() -> void:
	for c in _grid.get_children():
		c.queue_free()
	_grid.columns = COLS
	for y in range(ENEMY_ROWS):
		for x in range(COLS):
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(GRID_CELL_MIN_SIZE, GRID_CELL_MIN_SIZE)
			btn.focus_mode = Control.FOCUS_NONE
			btn.flat = false
			btn.clip_contents = true
			btn.pressed.connect(_on_cell_pressed.bind(x, y))
			var icon := TextureRect.new()
			icon.name = "MonsterIcon"
			icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			icon.offset_left = 6
			icon.offset_top = 4
			icon.offset_right = -6
			icon.offset_bottom = -16
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(icon)

			var hp_bg := ColorRect.new()
			hp_bg.name = "HpBg"
			hp_bg.anchor_left = 0.15
			hp_bg.anchor_top = 1.0
			hp_bg.anchor_right = 0.85
			hp_bg.anchor_bottom = 1.0
			hp_bg.offset_top = -12
			hp_bg.offset_bottom = -6
			hp_bg.color = Color(0.1, 0.1, 0.1, 0.6)
			hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(hp_bg)

			var hp_fg := ColorRect.new()
			hp_fg.name = "HpFg"
			hp_fg.anchor_left = 0.15
			hp_fg.anchor_top = 1.0
			hp_fg.anchor_right = 0.85
			hp_fg.anchor_bottom = 1.0
			hp_fg.offset_top = -12
			hp_fg.offset_bottom = -6
			hp_fg.color = Color(0.25, 0.8, 0.3, 0.95)
			hp_fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(hp_fg)

			var top_label := Label.new()
			top_label.name = "TopLabel"
			top_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			top_label.offset_left = 4
			top_label.offset_top = 2
			top_label.add_theme_font_size_override("font_size", 12)
			top_label.add_theme_color_override("font_color", Color.WHITE)
			top_label.add_theme_color_override("font_outline_color", Color.BLACK)
			top_label.add_theme_constant_override("outline_size", 2)
			top_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(top_label)
			_grid.add_child(btn)
	call_deferred("_resize_grid_cells")

func _connect_buttons() -> void:
	$Root/TopActions/NewButton.pressed.connect(_on_new_pressed)
	$Root/TopActions/ClearAllButton.pressed.connect(_on_clear_all_pressed)
	$Root/TopActions/LoadButton.pressed.connect(_on_load_pressed)
	$Root/TopActions/SaveButton.pressed.connect(_on_save_pressed)
	$Root/TopActions/ExportJsonButton.pressed.connect(_on_export_json_pressed)
	$Root/TopActions/ExportZipButton.pressed.connect(_on_export_zip_pressed)
	$Root/TopActions/CopyJsonButton.pressed.connect(_on_copy_json_pressed)
	$Root/TopActions/TestButton.pressed.connect(_on_test_pressed)
	$Root/TopActions/BackButton.pressed.connect(func(): SceneTransition.change_scene_to("res://scenes/main_menu.tscn"))
	$Root/TopActions/PrevLevelButton.pressed.connect(func(): _request_level_switch(_current_level_number - 1))
	$Root/TopActions/NextLevelButton.pressed.connect(func(): _request_level_switch(_current_level_number + 1))
	$Root/BottomPanel/DeleteSelectedEntityButton.pressed.connect(_on_delete_selected_entity)
	$Root/TopActions/GoToLevelButton.pressed.connect(func(): _request_level_switch(int(_level_spin.value)))
	for b in [
		$Root/TopActions/NewButton,
		$Root/TopActions/ClearAllButton,
		$Root/TopActions/PrevLevelButton,
		$Root/TopActions/GoToLevelButton,
		$Root/TopActions/NextLevelButton,
		$Root/TopActions/LoadButton,
		$Root/TopActions/SaveButton,
		$Root/TopActions/ExportJsonButton,
		$Root/TopActions/ExportZipButton,
		$Root/TopActions/CopyJsonButton,
		$Root/TopActions/TestButton,
		$Root/TopActions/BackButton
	]:
		b.custom_minimum_size = Vector2(0, 38)

func _autoload_current_level() -> void:
	_current_level_number = max(1, int(LevelManager.current_level))
	_level_spin.value = _current_level_number
	_load_level_by_number(_current_level_number)

func _request_level_switch(next_level: int) -> void:
	next_level = max(1, next_level)
	if next_level == _current_level_number:
		return
	if _dirty:
		_pending_level_switch = next_level
		_confirm_switch.popup_centered(Vector2(520, 180))
		return
	_apply_level_switch(next_level)

func _on_switch_save_pressed() -> void:
	if not _save_to_path(_user_path_for_level(_current_level_number)):
		return
	if _pending_level_switch > 0:
		_apply_level_switch(_pending_level_switch)
	_pending_level_switch = -1

func _on_switch_discard_pressed() -> void:
	if _pending_level_switch > 0:
		_apply_level_switch(_pending_level_switch)
	_pending_level_switch = -1
	_confirm_switch.hide()

func _apply_level_switch(level_num: int) -> void:
	_current_level_number = level_num
	_level_spin.value = level_num
	_load_level_by_number(level_num)

func _path_for_level(level_num: int) -> String:
	return LEVEL_PATH_TEMPLATE % level_num

func _user_path_for_level(level_num: int) -> String:
	return USER_LEVEL_PATH_TEMPLATE % level_num

func _load_level_by_number(level_num: int) -> void:
	var path = _user_path_for_level(level_num)
	if not FileAccess.file_exists(path):
		path = _path_for_level(level_num)
	if FileAccess.file_exists(path):
		var f = FileAccess.open(path, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if typeof(parsed) == TYPE_DICTIONARY:
				_level_data = parsed
				_current_file_path = path
				_status_message = "Открыт уровень %d" % level_num
			else:
				_level_data = _new_level_template()
				_current_file_path = _user_path_for_level(level_num)
				_status_message = "JSON поврежден, создан пустой уровень"
		else:
			_level_data = _new_level_template()
			_current_file_path = _user_path_for_level(level_num)
			_status_message = "Не удалось открыть файл, создан пустой уровень"
	else:
		_level_data = _new_level_template()
		_current_file_path = _user_path_for_level(level_num)
		_status_message = "Создан новый пустой уровень"
	_prepare_level_data()
	_dirty = false
	_refresh_ui()

func _prepare_level_data() -> void:
	_level_data["start_monsters"] = _level_data.get("start_monsters", [])
	_level_data["scheduled_spawns"] = _level_data.get("scheduled_spawns", [])
	_level_data["boss_units"] = _level_data.get("boss_units", [])
	_level_data["obstacles"] = _level_data.get("obstacles", [])
	_level_data["moves"] = int(_level_data.get("moves", 20))
	_moves_spin.value = _level_data["moves"]

func _on_new_pressed() -> void:
	_level_data = _new_level_template()
	_current_file_path = _user_path_for_level(_current_level_number)
	_status_message = "Пустой уровень готов к редактированию"
	_dirty = true
	_refresh_ui()

func _on_clear_all_pressed() -> void:
	_prepare_level_data()
	_level_data["start_monsters"] = []
	_level_data["scheduled_spawns"] = []
	_level_data["obstacles"] = []
	_level_data["boss_units"] = []
	if _level_data.has("strong_monsters"):
		_level_data["strong_monsters"] = 0
	_status_message = "Поле очищено: монстры, очереди, препятствия и боссы удалены"
	_dirty = true
	_refresh_ui()

func _on_load_pressed() -> void:
	var dlg := FileDialog.new()
	dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dlg.add_filter("*.json", "JSON level")
	dlg.file_selected.connect(func(path: String):
		var f = FileAccess.open(path, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if typeof(parsed) == TYPE_DICTIONARY:
				_level_data = parsed
				_current_file_path = path
				_prepare_level_data()
				_status_message = "JSON загружен"
				_dirty = false
				_refresh_ui()
		dlg.queue_free()
	)
	add_child(dlg)
	dlg.popup_centered_ratio(0.85)

func _apply_block(level: Dictionary) -> void:
	_level_data = level
	_dirty = true
	_status_message = "Блок обновлён"
	_refresh_ui()

func _apply_start_chips(rows: Array) -> void:
	if rows == StartChips.EMPTY:
		_level_data.erase("start_chips")
	else:
		_level_data["start_chips"] = rows
	_dirty = true
	_status_message = "Стартовые фишки обновлены"
	_refresh_ui()

func _on_save_pressed() -> void:
	_save_to_path(_user_path_for_level(_current_level_number))

func _save_to_path(path: String) -> bool:
	var error := StartChips.validate(_level_data.get("start_chips", StartChips.EMPTY))
	if not error.is_empty():
		_status_message = error
		_refresh_ui()
		return false
	if path != _user_path_for_level(_current_level_number) and path != "user://editor_preview_level.json":
		return false
	DirAccess.make_dir_recursive_absolute(USER_LEVEL_DIR)
	_prepare_level_data()
	_level_data["cols"] = COLS
	_level_data["rows"] = ROWS
	_level_data["enemy_rows"] = ENEMY_ROWS
	var f = FileAccess.open(path, FileAccess.WRITE)
	if not f:
		_status_message = "Не удалось сохранить черновик (%s)" % str(FileAccess.get_open_error())
		_refresh_ui()
		return false
	f.store_string(JSON.stringify(_level_data, "\t"))
	f.flush()
	var saved := f.get_error() == OK
	f.close()
	if not saved:
		_status_message = "Ошибка записи черновика"
		_refresh_ui()
		return false
	if path != "user://editor_preview_level.json":
		_current_file_path = path
		_status_message = "Сохранено: %s" % path
		_dirty = false
		_refresh_ui()
	return true

func _on_test_pressed() -> void:
	if LevelManager.is_editor_test_mode():
		return
	var error := preload("res://scripts/wall_routes.gd").validate(_level_data, COLS, ENEMY_ROWS)
	if not error.is_empty():
		_status_message = error
		_refresh_ui()
		return
	var temp_path = "user://editor_preview_level.json"
	if not _save_to_path(temp_path):
		return
	LevelManager.begin_editor_test(temp_path, _current_level_number, {
		"data": _level_data, "number": _current_level_number,
		"path": _current_file_path, "dirty": _dirty
	})
	if get_tree().change_scene_to_file("res://scenes/game_board.tscn") != OK:
		LevelManager.finish_editor_test()
		_status_message = "Не удалось запустить тест"
		_refresh_ui()

func _on_export_json_pressed() -> void:
	var btn: Button = $Root/TopActions/ExportJsonButton
	var r: Rect2 = btn.get_global_rect()
	_json_export_popup.position = Vector2i(int(r.position.x), int(r.position.y + r.size.y))
	_json_export_popup.reset_size()
	_json_export_popup.popup()

func _on_json_export_popup_id_pressed(menu_id: int) -> void:
	match menu_id:
		0:
			_execute_json_copy_to_clipboard()
		1:
			_execute_json_export_to_user_exports()
		2:
			_execute_json_save_file_dialog()

func _execute_json_copy_to_clipboard() -> void:
	_prepare_level_data()
	DisplayServer.clipboard_set(JSON.stringify(_level_data, "\t"))
	_status_label.text = "JSON скопирован в буфер обмена"
	_status_message = "JSON скопирован в буфер обмена"
	_refresh_ui()

func _execute_json_export_to_user_exports() -> void:
	var export_dir = "user://exports"
	DirAccess.make_dir_recursive_absolute(export_dir)
	var path = "%s/level_%03d.json" % [export_dir, _current_level_number]
	var f = FileAccess.open(path, FileAccess.WRITE)
	if not f:
		_status_label.text = "Экспорт JSON не удался"
		return
	_prepare_level_data()
	f.store_string(JSON.stringify(_level_data, "\t"))
	f.close()
	_status_label.text = "JSON сохранен: %s" % path
	_status_message = "JSON сохранен: %s" % path
	_refresh_ui()

func _is_campaign_path(path: String) -> bool:
	var folder := ProjectSettings.globalize_path("res://levels/").simplify_path().to_lower().trim_suffix("/")
	var target := ProjectSettings.globalize_path(path).simplify_path().to_lower()
	return target.begins_with(folder + "/")

# Check the chosen file and its ancestors, including directory junctions.
func _export_uses_link(path: String) -> bool:
	var target := ProjectSettings.globalize_path(path).simplify_path()
	var directory := DirAccess.open(target.get_base_dir())
	if directory == null:
		return true
	while target != target.get_base_dir():
		if directory.is_link(target):
			return true
		target = target.get_base_dir()
	return false

func _execute_json_save_file_dialog() -> void:
	var dlg := FileDialog.new()
	dlg.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.title = "Сохранить JSON уровня"
	dlg.add_filter("*.json", "JSON уровня")
	dlg.current_file = "level_%03d.json" % _current_level_number
	dlg.file_selected.connect(func(path: String):
		if _is_campaign_path(path) or _export_uses_link(path):
			_status_message = "Выберите папку вне кампании без символических ссылок."
			_refresh_ui()
			dlg.queue_free()
			return
		_prepare_level_data()
		var file = FileAccess.open(path, FileAccess.WRITE)
		if not file:
			_status_label.text = "Не удалось записать файл: %s" % str(FileAccess.get_open_error())
			_refresh_ui()
			dlg.queue_free()
			return
		file.store_string(JSON.stringify(_level_data, "\t"))
		file.close()
		_status_label.text = "JSON сохранен: %s" % path
		_status_message = "JSON сохранен: %s" % path
		_refresh_ui()
		dlg.queue_free()
	)
	add_child(dlg)
	dlg.popup_centered_ratio(0.55)
func _on_export_zip_pressed() -> void:
	var export_dir = "user://exports"
	DirAccess.make_dir_recursive_absolute(export_dir)
	var zip_path = "%s/levels_pack.zip" % export_dir
	var zipper := ZIPPacker.new()
	if zipper.open(zip_path) != OK:
		_status_label.text = "Не удалось создать ZIP"
		return
	var levels = LevelManager.get_available_level_numbers()
	for n in levels:
		var src_path = LEVEL_PATH_TEMPLATE % int(n)
		if not FileAccess.file_exists(src_path):
			continue
		var f = FileAccess.open(src_path, FileAccess.READ)
		if not f:
			continue
		var content = f.get_as_text()
		f.close()
		var inner_path = "levels/level_%03d.json" % int(n)
		if zipper.start_file(inner_path) == OK:
			zipper.write_file(content.to_utf8_buffer())
			zipper.close_file()
	zipper.close()
	_status_label.text = "ZIP сохранен: %s" % zip_path

func _on_copy_json_pressed() -> void:
	DisplayServer.clipboard_set(JSON.stringify(_level_data, "\t"))
	_status_label.text = "JSON скопирован в буфер обмена"

func _on_cell_pressed(x: int, y: int) -> void:
	_selected_cell = Vector2i(x, y)
	match _brush_mode:
		BrushMode.START_MONSTER:
			_erase_cell_full(x, y)
			_level_data["start_monsters"].append({"x": x, "y": y, "hp": _selected_hp})
			_status_message = "Поставлен монстр hp=%d в (%d, %d)" % [_selected_hp, x, y]
			_dirty = true
		BrushMode.SCHEDULED_MONSTER:
			_set_wave(x, y)
			_dirty = true
		BrushMode.OBSTACLE:
			_erase_cell_full(x, y)
			var obs = {
				"x": x, "y": y,
				"type": ("wall" if _obstacle_type_option.selected == 1 else "breakable"),
				"hp": _selected_obstacle_hp
			}
			if obs.type != "wall" and _spawn_on_break_check.button_pressed:
				obs["spawn_on_destroy"] = {
					"hp": int(_spawn_on_break_hp_spin.value),
					"count": int(_spawn_on_break_count_spin.value)
				}
			_level_data["obstacles"].append(obs)
			_status_message = "Поставлено препятствие в (%d, %d)" % [x, y]
			_dirty = true
		BrushMode.BOSS:
			var bw := clampi(int(_boss_width_spin.value), 1, COLS)
			var bh := clampi(int(_boss_height_spin.value), 1, ENEMY_ROWS)
			var ax := x
			var ay := y
			if ax + bw > COLS or ay + bh > ENEMY_ROWS:
				_status_message = "Босс выходит за сетку (%d×%d от (%d,%d))" % [bw, bh, ax, ay]
				_refresh_ui()
				return
			_remove_bosses_intersecting_rect(ax, ay, bw, bh)
			for cy in range(ay, ay + bh):
				for cx in range(ax, ax + bw):
					_erase_cell_monsters_spawns_obstacles(cx, cy)
			var bhp := maxi(1, int(_boss_hp_spin.value))
			var bspr := clampi(int(_boss_sprite_spin.value), 1, 5)
			_level_data["boss_units"].append({
				"anchor_x": ax,
				"anchor_y": ay,
				"width": bw,
				"height": bh,
				"hp": bhp,
				"sprite": bspr
			})
			_status_message = "Босс %d×%d HP=%d якорь (%d,%d)" % [bw, bh, bhp, ax, ay]
			_dirty = true
		BrushMode.ERASE:
			_erase_cell_full(x, y)
			_status_message = "Ячейка (%d, %d) очищена" % [x, y]
			_dirty = true
	_refresh_ui()

func _erase_obstacle(x: int, y: int) -> void:
	var next := []
	for o in _level_data["obstacles"]:
		if int(o.get("x", -1)) == x and int(o.get("y", -1)) == y:
			continue
		next.append(o)
	_level_data["obstacles"] = next

func _erase_cell_monsters_spawns_obstacles(x: int, y: int) -> void:
	var next_start := []
	for m in _level_data["start_monsters"]:
		if int(m.get("x", -1)) == x and int(m.get("y", -1)) == y:
			continue
		next_start.append(m)
	_level_data["start_monsters"] = next_start
	var next_sched := []
	for s in _level_data["scheduled_spawns"]:
		if int(s.get("x", -1)) == x and int(s.get("y", -1)) == y:
			continue
		next_sched.append(s)
	_level_data["scheduled_spawns"] = next_sched
	_erase_obstacle(x, y)

func _boss_index_at_cell(x: int, y: int) -> int:
	for i in range(_level_data["boss_units"].size()):
		var b: Dictionary = _level_data["boss_units"][i]
		var ax := int(b.get("anchor_x", -999))
		var ay := int(b.get("anchor_y", -999))
		var bw := maxi(1, int(b.get("width", 1)))
		var bh := maxi(1, int(b.get("height", 1)))
		if x >= ax and x < ax + bw and y >= ay and y < ay + bh:
			return i
	return -1

func _rects_overlap(ax1: int, ay1: int, w1: int, h1: int, ax2: int, ay2: int, w2: int, h2: int) -> bool:
	var endx1 := ax1 + w1 - 1
	var endy1 := ay1 + h1 - 1
	var endx2 := ax2 + w2 - 1
	var endy2 := ay2 + h2 - 1
	return not (endx1 < ax2 or ax1 > endx2 or endy1 < ay2 or ay1 > endy2)

func _remove_bosses_intersecting_rect(ax: int, ay: int, bw: int, bh: int) -> void:
	var next: Array = []
	for b in _level_data["boss_units"]:
		if typeof(b) != TYPE_DICTIONARY:
			continue
		var bax := int(b.get("anchor_x", 0))
		var bay := int(b.get("anchor_y", 0))
		var bbw := maxi(1, int(b.get("width", 1)))
		var bbh := maxi(1, int(b.get("height", 1)))
		if _rects_overlap(ax, ay, bw, bh, bax, bay, bbw, bbh):
			continue
		next.append(b)
	_level_data["boss_units"] = next

func _erase_cell_full(x: int, y: int) -> void:
	var bi := _boss_index_at_cell(x, y)
	if bi >= 0:
		_level_data["boss_units"].remove_at(bi)
	_erase_cell_monsters_spawns_obstacles(x, y)

func _select_wave(index: int) -> void:
	var event: Dictionary = _level_data.scheduled_spawns[index]
	_selected_cell = Vector2i(int(event.x), int(event.y))
	_brush_mode = BrushMode.SCHEDULED_MONSTER
	_monster_hp_spin.value = event.get("hp", 1)
	_spawn_delay_spin.value = event.get("spawn_after_player_turns", 0)
	_spawn_count_spin.value = event.get("count", 1)
	_refresh_ui()
	_entities_list.select(_entity_refs.find({"kind": "scheduled", "index": index}))
	_entities_list.ensure_current_is_visible()

func _set_wave(x: int, y: int) -> void:
	var waves: Array = _level_data.scheduled_spawns
	var index := waves.size()
	for i in waves.size():
		var spawn: Dictionary = waves[i]
		if int(spawn.x) == x and int(spawn.y) == y and int(spawn.get("spawn_after_player_turns", 0)) == _selected_spawn_delay:
			index = i
			break
	if index == waves.size():
		waves.append({"x": x, "y": y, "spawn_after_player_turns": _selected_spawn_delay})
	waves[index].hp = _selected_hp
	waves[index].count = _selected_spawn_count
	_status_message = "Портал (%d, %d) · ход %d" % [x, y, _selected_spawn_delay]
	for event in preload("res://scripts/wave_schedule.gd").events(_level_data):
		if event.index == index and not event.warning.is_empty():
			_status_message += " · " + event.warning

func _refresh_ui() -> void:
	_mode_option.select(_brush_mode)
	_level_spin.value = _current_level_number
	var dirty_suffix := " *" if _dirty else ""
	var message_suffix := (" | " + _status_message) if _status_message != "" else ""
	_status_label.text = "Уровень %d | Файл: %s%s%s" % [_current_level_number, _display_file_path(), dirty_suffix, message_suffix]
	_selected_cell_label.text = "Выбрана ячейка: (%d, %d)" % [_selected_cell.x, _selected_cell.y]

	var start_total = _level_data["start_monsters"].size()
	var sched_total = _level_data["scheduled_spawns"].size()
	var obstacles_total = _level_data["obstacles"].size()
	var boss_total = _level_data["boss_units"].size()
	_counts_label.text = "Стартовых: %d | Отложенных: %d | Препятствий: %d | Боссов: %d" % [start_total, sched_total, obstacles_total, boss_total]

	_refresh_tool_visibility()
	_refresh_grid_visuals()
	_refresh_entity_list()

func _display_file_path() -> String:
	if _current_file_path == "":
		return "новый"
	if _current_file_path.begins_with("res://levels/") or _current_file_path.begins_with(USER_LEVEL_DIR + "/"):
		return _current_file_path.get_file()
	return _current_file_path

func _refresh_tool_visibility() -> void:
	var is_start := _brush_mode == BrushMode.START_MONSTER
	var is_scheduled := _brush_mode == BrushMode.SCHEDULED_MONSTER
	var is_obstacle := _brush_mode == BrushMode.OBSTACLE
	var is_boss := _brush_mode == BrushMode.BOSS
	var is_breakable_obstacle := is_obstacle and _obstacle_type_option.selected == 0
	_monster_hp_spin.visible = is_start or is_scheduled
	_spawn_delay_spin.visible = is_scheduled
	_spawn_count_spin.visible = is_scheduled
	_obstacle_hp_spin.visible = is_breakable_obstacle
	_obstacle_type_option.visible = is_obstacle
	_spawn_on_break_check.visible = is_breakable_obstacle
	_spawn_on_break_hp_spin.visible = is_breakable_obstacle and _spawn_on_break_check.button_pressed
	_spawn_on_break_count_spin.visible = is_breakable_obstacle and _spawn_on_break_check.button_pressed
	_boss_hp_spin.visible = is_boss
	_boss_width_spin.visible = is_boss
	_boss_height_spin.visible = is_boss
	_boss_sprite_spin.visible = is_boss

func _on_viewport_size_changed() -> void:
	_resize_grid_cells()

func _resize_grid_cells() -> void:
	if _grid == null:
		return
	var panel: Control = $Root/CenterPanel
	if panel == null:
		return
	var avail = panel.size - Vector2(28, 28)
	if avail.x <= 0 or avail.y <= 0:
		return
	var spacing_x = float(_grid.get_theme_constant("h_separation"))
	var spacing_y = float(_grid.get_theme_constant("v_separation"))
	var cell_w = floor((avail.x - spacing_x * float(COLS - 1)) / float(COLS))
	var cell_h = floor((avail.y - spacing_y * float(ENEMY_ROWS - 1)) / float(ENEMY_ROWS))
	var side = clampi(int(min(cell_w, cell_h)), GRID_CELL_MIN_SIZE, GRID_CELL_MAX_SIZE)
	if side == _last_grid_cell_size:
		return
	_last_grid_cell_size = side
	for c in _grid.get_children():
		if c is Button:
			c.custom_minimum_size = Vector2(side, side)

func _refresh_grid_visuals() -> void:
	var start_map := {}
	var sched_map := {}
	var obstacle_map := {}

	for m in _level_data["start_monsters"]:
		var key = "%d:%d" % [int(m.get("x", -1)), int(m.get("y", -1))]
		if not start_map.has(key):
			start_map[key] = []
		start_map[key].append(m)

	for s in _level_data["scheduled_spawns"]:
		var key = "%d:%d" % [int(s.get("x", -1)), int(s.get("y", -1))]
		if not sched_map.has(key):
			sched_map[key] = []
		sched_map[key].append(s)

	for o in _level_data["obstacles"]:
		var key = "%d:%d" % [int(o.get("x", -1)), int(o.get("y", -1))]
		obstacle_map[key] = o

	var boss_cell := {}
	for bi in range(_level_data["boss_units"].size()):
		var b: Dictionary = _level_data["boss_units"][bi]
		if typeof(b) != TYPE_DICTIONARY:
			continue
		var bax := int(b.get("anchor_x", 0))
		var bay := int(b.get("anchor_y", 0))
		var bw := maxi(1, int(b.get("width", 1)))
		var bh := maxi(1, int(b.get("height", 1)))
		var bhp := maxi(1, int(b.get("hp", 1)))
		var bspr := clampi(int(b.get("sprite", 1)), 1, 5)
		for dy in range(bh):
			for dx in range(bw):
				var cx := bax + dx
				var cy := bay + dy
				var ckey := "%d:%d" % [cx, cy]
				boss_cell[ckey] = {
					"is_anchor": dx == 0 and dy == 0,
					"hp": bhp,
					"sprite": bspr,
					"bw": bw,
					"bh": bh,
					"index": bi
				}

	for y in range(ENEMY_ROWS):
		for x in range(COLS):
			var idx = y * COLS + x
			var btn: Button = _grid.get_child(idx)
			btn.text = ""
			btn.modulate = Color(1, 1, 1, 1)
			btn.self_modulate = Color(1, 1, 1, 1)
			btn.clip_contents = true
			btn.tooltip_text = "x=%d y=%d" % [x, y]
			var key = "%d:%d" % [x, y]
			var icon: TextureRect = btn.get_node("MonsterIcon")
			icon.offset_left = 6
			icon.offset_top = 4
			icon.offset_right = -6
			icon.offset_bottom = -16
			icon.z_index = 0
			var hp_bg: ColorRect = btn.get_node("HpBg")
			var hp_fg: ColorRect = btn.get_node("HpFg")
			var top_label: Label = btn.get_node("TopLabel")
			icon.texture = null
			top_label.text = ""
			hp_bg.visible = false
			hp_fg.visible = false

			if obstacle_map.has(key):
				var obs = obstacle_map[key]
				var typ = str(obs.get("type", "breakable"))
				if typ == "wall":
					btn.self_modulate = Color(1, 1, 1, 1)
					icon.texture = TEX_WALL
					top_label.text = "W"
				else:
					btn.self_modulate = Color(1, 1, 1, 1)
					icon.texture = TEX_WALL
					var cell_sz_b := _last_grid_cell_size if _last_grid_cell_size > 0 else GRID_CELL_MIN_SIZE
					btn.clip_contents = false
					icon.z_index = 3
					var overflow_b := float(cell_sz_b) * 0.5
					icon.offset_left = 6.0 - overflow_b
					icon.offset_top = 4.0 - overflow_b
					icon.offset_right = -6.0 - overflow_b
					icon.offset_bottom = -16.0 - overflow_b
					var ohp = int(obs.get("hp", 1))
					top_label.text = "O%d" % ohp
					hp_bg.visible = true
					hp_fg.visible = true
					var hp_ratio = clamp(float(ohp) / 5.0, 0.2, 1.0)
					hp_fg.anchor_right = 0.15 + 0.7 * hp_ratio
			else:
				btn.self_modulate = Color(1, 1, 1, 1)

			if start_map.has(key) and start_map[key].size() > 0:
				var hp = int(start_map[key][0].get("hp", 1))
				icon.texture = MONSTER_TEXTURES.get(hp, null)
				top_label.text = ("M%d" % hp) + ((" " + top_label.text) if top_label.text != "" else "")
				hp_bg.visible = true
				hp_fg.visible = true

			if sched_map.has(key) and sched_map[key].size() > 0:
				if not start_map.has(key):
					var shp = int(sched_map[key][0].get("hp", 1))
					icon.texture = MONSTER_TEXTURES.get(shp, null)
					btn.modulate = Color(1, 1, 1, 0.5)
				top_label.text = (top_label.text + " " if top_label.text != "" else "") + ("q×%d" % sched_map[key].size())

			if boss_cell.has(key):
				var bd: Dictionary = boss_cell[key]
				btn.self_modulate = BOSS_CELL_COLOR
				btn.tooltip_text += " | босс"
				if bool(bd.get("is_anchor", false)):
					icon.texture = MONSTER_TEXTURES.get(BOSS_TEXTURE_TIER, null)
					var bhp_v := int(bd.get("hp", 1))
					var bw_v := int(bd.get("bw", 1))
					var bh_v := int(bd.get("bh", 1))
					var cell_sz := _last_grid_cell_size if _last_grid_cell_size > 0 else GRID_CELL_MIN_SIZE
					var gap_x := float(_grid.get_theme_constant("h_separation"))
					var gap_y := float(_grid.get_theme_constant("v_separation"))
					btn.clip_contents = false
					icon.z_index = 4
					icon.offset_right = -6.0 + float(bw_v - 1) * (float(cell_sz) + gap_x)
					icon.offset_bottom = -16.0 + float(bh_v - 1) * (float(cell_sz) + gap_y)
					top_label.text = ("Б%d×%d %d" % [bw_v, bh_v, bhp_v]) + ((" " + top_label.text) if top_label.text != "" else "")
					hp_bg.visible = true
					hp_fg.visible = true
					var hp_ratio_b := clampf(float(bhp_v) / 120.0, 0.12, 1.0)
					hp_fg.anchor_right = 0.15 + 0.7 * hp_ratio_b
				else:
					icon.texture = null
					top_label.text = ("·") + ((" " + top_label.text) if top_label.text != "" else "")

			if _selected_cell.x == x and _selected_cell.y == y:
				btn.add_theme_color_override("font_color", Color(1, 0.95, 0.6))
				btn.add_theme_color_override("font_hover_color", Color(1, 0.95, 0.6))
			else:
				btn.remove_theme_color_override("font_color")
				btn.remove_theme_color_override("font_hover_color")

func _refresh_entity_list() -> void:
	_entities_list.clear()
	_entity_refs.clear()
	var only_selected = _only_selected_check.button_pressed

	for i in range(_level_data["start_monsters"].size()):
		var m = _level_data["start_monsters"][i]
		var x = int(m.get("x", -1))
		var y = int(m.get("y", -1))
		if only_selected and (_selected_cell.x != x or _selected_cell.y != y):
			continue
		_entities_list.add_item("Старт hp=%d @ (%d,%d)" % [int(m.get("hp", 1)), x, y])
		_entity_refs.append({"kind": "start", "index": i})

	for i in range(_level_data["scheduled_spawns"].size()):
		var s = _level_data["scheduled_spawns"][i]
		var x = int(s.get("x", -1))
		var y = int(s.get("y", -1))
		if only_selected and (_selected_cell.x != x or _selected_cell.y != y):
			continue
		_entities_list.add_item("Очередь hp=%d x%d через %d @ (%d,%d)" % [int(s.get("hp", 1)), int(s.get("count", 1)), int(s.get("spawn_after_player_turns", 0)), x, y])
		_entity_refs.append({"kind": "scheduled", "index": i})

	for i in range(_level_data["boss_units"].size()):
		var b: Dictionary = _level_data["boss_units"][i]
		var bax := int(b.get("anchor_x", -1))
		var bay := int(b.get("anchor_y", -1))
		var bw := maxi(1, int(b.get("width", 1)))
		var bh := maxi(1, int(b.get("height", 1)))
		if only_selected:
			var sx := _selected_cell.x
			var sy := _selected_cell.y
			if sx < bax or sy < bay or sx >= bax + bw or sy >= bay + bh:
				continue
		_entities_list.add_item("Босс %d×%d HP=%d spr=%d @ (%d,%d)" % [bw, bh, int(b.get("hp", 1)), int(b.get("sprite", 1)), bax, bay])
		_entity_refs.append({"kind": "boss", "index": i})

	for i in range(_level_data["obstacles"].size()):
		var o = _level_data["obstacles"][i]
		var x = int(o.get("x", -1))
		var y = int(o.get("y", -1))
		if only_selected and (_selected_cell.x != x or _selected_cell.y != y):
			continue
		var typ = str(o.get("type", "breakable"))
		var txt = "Препятствие %s @ (%d,%d)" % [typ, x, y]
		if typ != "wall":
			txt = "Препятствие hp=%d @ (%d,%d)" % [int(o.get("hp", 1)), x, y]
		_entities_list.add_item(txt)
		_entity_refs.append({"kind": "obstacle", "index": i})

func _on_delete_selected_entity() -> void:
	if _entities_list.get_selected_items().is_empty():
		return
	var pos = int(_entities_list.get_selected_items()[0])
	if pos < 0 or pos >= _entity_refs.size():
		return
	var ref = _entity_refs[pos]
	var idx = int(ref.get("index", -1))
	match String(ref.get("kind", "")):
		"start":
			if idx >= 0 and idx < _level_data["start_monsters"].size():
				_level_data["start_monsters"].remove_at(idx)
		"scheduled":
			if idx >= 0 and idx < _level_data["scheduled_spawns"].size():
				_level_data["scheduled_spawns"].remove_at(idx)
		"boss":
			if idx >= 0 and idx < _level_data["boss_units"].size():
				_level_data["boss_units"].remove_at(idx)
		"obstacle":
			if idx >= 0 and idx < _level_data["obstacles"].size():
				_level_data["obstacles"].remove_at(idx)
	_dirty = true
	_refresh_ui()
