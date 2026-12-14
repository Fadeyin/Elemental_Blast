extends Control

@onready var play_button: TextureButton = $TabContent/MainTab/PlayButton
@onready var version_label = $VersionLabel

@onready var ranks_level_edit: LineEdit = $TabContent/RanksTab/RanksMargin/RanksVBox/LevelPickRow/LevelNumberEdit
@onready var ranks_minus_btn: Button = $TabContent/RanksTab/RanksMargin/RanksVBox/LevelPickRow/MinusBtn
@onready var ranks_plus_btn: Button = $TabContent/RanksTab/RanksMargin/RanksVBox/LevelPickRow/PlusBtn
@onready var ranks_editor_button: Button = $TabContent/RanksTab/RanksMargin/RanksVBox/RanksEditorButton

@onready var shop_tab = $TabContent/ShopTab
@onready var main_tab = $TabContent/MainTab
@onready var ranks_tab = $TabContent/RanksTab

@onready var bottom_nav_bg: TextureRect = $BottomNav/NavBackground
@onready var shop_btn: TextureButton = $BottomNav/NavRow/ShopItem/Content/VBox/ShopBtn
@onready var main_btn: TextureButton = $BottomNav/NavRow/MainItem/Content/VBox/MainBtn
@onready var ranks_btn: TextureButton = $BottomNav/NavRow/RanksItem/Content/VBox/RanksBtn
@onready var shop_label: Label = $BottomNav/NavRow/ShopItem/Content/VBox/ShopLabel
@onready var main_label: Label = $BottomNav/NavRow/MainItem/Content/VBox/MainLabel
@onready var ranks_label: Label = $BottomNav/NavRow/RanksItem/Content/VBox/RanksLabel
@onready var shop_active_bg: TextureRect = $BottomNav/NavRow/ShopItem/ActiveBg
@onready var main_active_bg: TextureRect = $BottomNav/NavRow/MainItem/ActiveBg
@onready var ranks_active_bg: TextureRect = $BottomNav/NavRow/RanksItem/ActiveBg

# Путь к игровой сцене
const GAME_BOARD_SCENE_PATH = "res://scenes/game_board.tscn"

# Флаг для предотвращения множественного открытия диалога
var _level_start_dialog_shown: bool = false
var _golden_pass_dialog_open: bool = false
var _golden_pass_fab: Button = null
var _golden_pass_fab_pulse_running: bool = false
var _fab_playback: AnimaPlayback
var _fab_delay: Tween

const MENU_TAB_FLOW_PAGE_SCRIPT := preload("res://scripts/ui_flow/pages/menu_tab_flow_page.gd")
const SIMPLE_MESSAGE_FLOW_PAGE_SCRIPT := preload("res://scripts/ui_flow/pages/simple_message_flow_page.gd")
const SETTINGS_CHEATS_FLOW_PAGE_SCRIPT := preload("res://scripts/ui_flow/pages/settings_cheats_flow_page.gd")
const TEX_UI_TOOLBAR_BG := preload("res://textures/ui_main_menu_toolbar_bg.png")
const TEX_UI_BUY_COINS_BTN := preload("res://textures/ui_buy_coins_button.png")
const TEX_UI_PLAY_BTN := preload("res://textures/ui_main_menu_play_button.png")
const TEX_UI_ROUND_BTN_BG := preload("res://textures/ui_menu_round_button_bg.png")
const TEX_UI_DAILY_REWARDS := preload("res://textures/ui_daily_rewards_icon.png")
const TEX_NAV_LEADERBOARD := preload("res://textures/ui_nav_icon_leaderboard.png")
const TEX_NAV_HOME := preload("res://textures/ui_nav_icon_home.png")
const TEX_NAV_SHOP := preload("res://textures/ui_nav_icon_shop.png")
const TEX_BOTTOM_NAV_BG := preload("res://textures/ui_bottom_nav_bg.png")
const TEX_BOTTOM_NAV_ACTIVE := preload("res://textures/ui_bottom_nav_active_bg.png")
const PLAY_BTN_TEX_SIZE := Vector2(1371.0, 474.0)
const ROUND_MENU_BTN_SIZE := 60.0
const ROUND_MENU_BTN_PRESS_SCALE := Vector2(0.92, 0.92)
const EVENTS_FAB_SIZE := 128.0
const EVENTS_FAB_ICON_SIZE := 84.0
const SETTINGS_BTN_SIZE := 68.0
const SETTINGS_DOTS_FONT_SIZE := 48
const NAV_ICON_SIZE := 44.0
const NAV_LABEL_FONT_SIZE := 22
const NAV_ICON_ACTIVE_MODULATE := Color(1.0, 1.0, 1.0, 1.0)
const NAV_ICON_INACTIVE_MODULATE := Color(0.18, 0.48, 0.62, 1.0)
const NAV_LABEL_ACTIVE_COLOR := Color(1.0, 1.0, 1.0, 1.0)
const NAV_LABEL_INACTIVE_COLOR := Color(0.12, 0.36, 0.5, 1.0)
const TOP_BAR_HEIGHT := 62.0
const TOP_BAR_WIDTH := 268.0
const TOP_BAR_MARGIN_LEFT := 10.0
const TOP_BAR_MARGIN_TOP := 18.0
const BUY_COINS_BTN_SIZE := 46.0
const PLAY_BTN_PRESS_SCALE := Vector2(0.92, 0.92)
const UI_SHADOW_COLOR := Color(0, 0, 0, 0.45)
const UI_SHADOW_SIZE := 8
const UI_SHADOW_OFFSET := Vector2(0, 4)
const UI_SHADOW_SIZE_SOFT := 6
const UI_SHADOW_OFFSET_SOFT := Vector2(0, 3)

var _syncing_ranks_level_edit: bool = false
var _play_level_banner: Label = null
var _current_tab_name: String = "main"
var _tab_switch_busy: bool = false

func _ready():
	if LevelManager:
		LevelManager.clear_editor_level_override()
	_create_top_bar()
	_create_top_bar_settings()
	if LevelManager:
		LevelManager.tick_golden_pass_daily_login()
	_create_golden_pass_fab()
	_refresh_golden_pass_fab_attention()
	
	if is_instance_valid(play_button):
		play_button.pressed.connect(_on_play_pressed)
		_style_play_button()
		_setup_play_button_press_feedback()
	if is_instance_valid(ranks_editor_button):
		ranks_editor_button.pressed.connect(_on_editor_pressed)
		_style_secondary_action_button(ranks_editor_button)
	_setup_ranks_level_controls()
	_apply_bottom_nav_visuals()
	_setup_navigation()
	_update_level_label()
	_update_version_label()
	_build_shop_tab()
	_setup_uiflow_root()
	_setup_menu_tab_flow()
	_update_nav_highlight("main")
	
	LevelManager.coins_changed.connect(_on_coins_changed)
	LevelManager.boosters_changed.connect(_on_boosters_changed)
	LevelManager.golden_pass_state_changed.connect(_on_golden_pass_state_changed)
	if WebSmokeTestBridge and WebSmokeTestBridge.is_active():
		call_deferred("_run_web_smoke_test_main_menu_flow")

func _setup_uiflow_root() -> void:
	var flow_root := Control.new()
	flow_root.name = "UIFlowRoot"
	flow_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flow_root.z_index = 200
	flow_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flow_root)
	UIFlow.clear_stack()
	UIFlow.set_ui_root(flow_root)
	if not UIFlow.page_closed.is_connected(_on_uiflow_page_closed):
		UIFlow.page_closed.connect(_on_uiflow_page_closed)
	if not UIFlow.page_opened.is_connected(_on_uiflow_page_opened):
		UIFlow.page_opened.connect(_on_uiflow_page_opened)


func _on_uiflow_page_opened(page_class: GDScript) -> void:
	if page_class == MENU_TAB_FLOW_PAGE_SCRIPT:
		_tab_switch_busy = false


func _on_uiflow_page_closed(_page_class: GDScript) -> void:
	_level_start_dialog_shown = false
	_golden_pass_dialog_open = false


func _exit_tree() -> void:
	_stop_golden_pass_fab_pulse()

func _on_boosters_changed():
	_build_shop_tab()

func _on_coins_changed(new_amount: int):
	var coins_label = find_child("TopBarCoinsCount", true, false)
	if coins_label:
		coins_label.text = str(new_amount)
		GlobalTweens.color_flash(coins_label, Color(1.0, 0.92, 0.45), 0.18)
	_refresh_golden_pass_buy_button_if_visible()

func _on_golden_pass_state_changed():
	_refresh_golden_pass_buy_button_if_visible()
	_refresh_golden_pass_fab_attention()

func _refresh_golden_pass_buy_button_if_visible():
	if _golden_pass_dialog_open:
		var dlg = find_child("GoldenPassOverlay", true, false)
		if dlg and dlg.has_method("refresh_from_state"):
			dlg.refresh_from_state()

func _apply_round_button_press_feedback(btn: BaseButton) -> void:
	btn.button_down.connect(func():
		if not is_instance_valid(btn):
			return
		UiDialogAnima.play_button_press(btn, ROUND_MENU_BTN_PRESS_SCALE)
	)
	btn.button_up.connect(func():
		if not is_instance_valid(btn):
			return
		UiDialogAnima.play_button_release(btn)
	)

func _make_round_menu_button(size: float) -> Button:
	var btn := Button.new()
	btn.text = ""
	btn.custom_minimum_size = Vector2(size, size)
	btn.focus_mode = Control.FOCUS_NONE
	var empty_style := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty_style)
	btn.add_theme_stylebox_override("hover", empty_style)
	btn.add_theme_stylebox_override("pressed", empty_style)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var bg := TextureRect.new()
	bg.name = "RoundBtnBackground"
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.texture = TEX_UI_ROUND_BTN_BG
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(bg)
	var content := Control.new()
	content.name = "RoundBtnContent"
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(content)
	_apply_round_button_press_feedback(btn)
	return btn

func _create_golden_pass_fab() -> void:
	var fab := _make_round_menu_button(EVENTS_FAB_SIZE)
	_golden_pass_fab = fab
	fab.name = "GoldenPassFab"
	fab.anchor_left = 1.0
	fab.anchor_top = 0.0
	fab.anchor_right = 1.0
	fab.anchor_bottom = 0.0
	fab.offset_left = -200.0
	fab.offset_top = 88.0
	fab.offset_right = -72.0
	fab.offset_bottom = 216.0
	fab.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	fab.grow_vertical = Control.GROW_DIRECTION_END
	fab.z_index = 5
	fab.tooltip_text = "Ежедневные награды"
	var content := fab.get_node("RoundBtnContent") as Control
	var icon_wrap := CenterContainer.new()
	icon_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = TEX_UI_DAILY_REWARDS
	icon.custom_minimum_size = Vector2(EVENTS_FAB_ICON_SIZE, EVENTS_FAB_ICON_SIZE)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_wrap.add_child(icon)
	content.add_child(icon_wrap)
	fab.pressed.connect(_show_golden_pass_dialog)
	add_child(fab)

func _refresh_golden_pass_fab_attention() -> void:
	if not is_instance_valid(_golden_pass_fab):
		return
	var pending: int = LevelManager.get_golden_pass_pending_claim_count() if LevelManager else 0
	if pending > 0 and _current_tab_name == "main" and _golden_pass_fab.visible:
		if not _golden_pass_fab_pulse_running:
			_golden_pass_fab_pulse_running = true
			_run_golden_pass_fab_pulse_loop()
	else:
		_stop_golden_pass_fab_pulse()

func _run_golden_pass_fab_pulse_loop() -> void:
	if not _golden_pass_fab_pulse_running or not is_instance_valid(_golden_pass_fab):
		return
	if not _golden_pass_fab.visible or _current_tab_name != "main" or LevelManager.get_golden_pass_pending_claim_count() <= 0:
		_stop_golden_pass_fab_pulse()
		return
	_fab_playback = UiDialogAnima.play_attention_pulse(_golden_pass_fab, 0.0)
	_fab_playback.finished.connect(_on_fab_pulse_finished, CONNECT_ONE_SHOT)


func _on_fab_pulse_finished(success: bool) -> void:
	_fab_playback = null
	if success and _golden_pass_fab_pulse_running and is_inside_tree():
		_fab_delay = create_tween()
		_fab_delay.tween_interval(2.2)
		_fab_delay.tween_callback(_run_golden_pass_fab_pulse_loop)
	else:
		_golden_pass_fab_pulse_running = false


func _stop_golden_pass_fab_pulse() -> void:
	_golden_pass_fab_pulse_running = false
	if _fab_delay != null:
		_fab_delay.kill()
		_fab_delay = null
	if _fab_playback != null:
		_fab_playback.cancel()
		_fab_playback = null
	if is_instance_valid(_golden_pass_fab):
		_golden_pass_fab.scale = Vector2.ONE

func _show_golden_pass_dialog() -> void:
	if _golden_pass_dialog_open or _is_modal_uiflow_open():
		return
	_golden_pass_dialog_open = true
	var page := GoldenPassFlowPage.new()
	UIFlow.push_instance(page)

func _create_top_bar() -> void:
	var top_bar := Control.new()
	top_bar.name = "TopBar"
	top_bar.anchor_left = 0.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_right = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_left = TOP_BAR_MARGIN_LEFT
	top_bar.offset_top = TOP_BAR_MARGIN_TOP
	top_bar.offset_right = TOP_BAR_MARGIN_LEFT + TOP_BAR_WIDTH
	top_bar.offset_bottom = TOP_BAR_MARGIN_TOP + TOP_BAR_HEIGHT
	top_bar.z_index = 10
	add_child(top_bar)
	move_child(top_bar, 1)
	var top_shadow := _make_shadow_panel(14, Color(0.1, 0.14, 0.18, 0.82), UI_SHADOW_SIZE_SOFT, UI_SHADOW_OFFSET_SOFT)
	top_shadow.name = "TopBarShadow"
	top_shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top_bar.add_child(top_shadow)
	var bg := TextureRect.new()
	bg.name = "TopBarBackground"
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.texture = TEX_UI_TOOLBAR_BG
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(bg)
	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 6.0
	hbox.offset_right = -6.0
	hbox.add_theme_constant_override("separation", 6)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	top_bar.add_child(hbox)
	hbox.add_child(_create_spacer(2))
	hbox.add_child(_create_coins_display())
	hbox.add_child(_create_buy_coins_button())

func _create_top_bar_settings() -> void:
	var settings_btn := _create_settings_button()
	settings_btn.name = "TopBarSettings"
	settings_btn.anchor_left = 1.0
	settings_btn.anchor_top = 0.0
	settings_btn.anchor_right = 1.0
	settings_btn.anchor_bottom = 0.0
	settings_btn.offset_left = -80.0
	settings_btn.offset_top = TOP_BAR_MARGIN_TOP
	settings_btn.offset_right = -10.0
	settings_btn.offset_bottom = TOP_BAR_MARGIN_TOP + SETTINGS_BTN_SIZE
	settings_btn.z_index = 10
	add_child(settings_btn)

func _create_spacer(width: float) -> Control:
	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(width, 0)
	return spacer

func _create_flexible_spacer() -> Control:
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return spacer

func _apply_menu_shadow(style: StyleBoxFlat, shadow_size: int = UI_SHADOW_SIZE, shadow_offset: Vector2 = UI_SHADOW_OFFSET) -> void:
	style.shadow_color = UI_SHADOW_COLOR
	style.shadow_size = shadow_size
	style.shadow_offset = shadow_offset


func _make_shadow_panel(corner_radius: int, bg_color: Color, shadow_size: int = UI_SHADOW_SIZE, shadow_offset: Vector2 = UI_SHADOW_OFFSET) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = bg_color
	style.set_corner_radius_all(corner_radius)
	_apply_menu_shadow(style, shadow_size, shadow_offset)
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _create_coins_display() -> Control:
	var container = HBoxContainer.new()
	container.add_theme_constant_override("separation", 8)
	var coin_slot := CenterContainer.new()
	coin_slot.custom_minimum_size = Vector2(46, 46)
	var coin_icon := TextureRect.new()
	coin_icon.texture = LevelManager.UI_GOLD_COIN_TEXTURE
	coin_icon.custom_minimum_size = Vector2(42, 42)
	coin_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin_slot.add_child(coin_icon)
	container.add_child(coin_slot)
	
	var coins_label = Label.new()
	coins_label.name = "TopBarCoinsCount"
	var coins = LevelManager.get_coins() if LevelManager else 0
	coins_label.text = str(coins)
	coins_label.add_theme_font_size_override("font_size", 28)
	coins_label.add_theme_color_override("font_color", Color(0.34, 0.20, 0.0, 1.0))
	GameFonts.apply_rubik_font(coins_label, false)
	GameFonts.apply_outline(coins_label, GameFonts.OutlineMode.NONE)
	coins_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	container.add_child(coins_label)
	
	return container

func _create_buy_coins_button() -> TextureButton:
	var btn := TextureButton.new()
	btn.texture_normal = TEX_UI_BUY_COINS_BTN
	btn.texture_pressed = TEX_UI_BUY_COINS_BTN
	btn.texture_hover = TEX_UI_BUY_COINS_BTN
	btn.ignore_texture_size = true
	btn.custom_minimum_size = Vector2(BUY_COINS_BTN_SIZE, BUY_COINS_BTN_SIZE)
	btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(_on_buy_coins_pressed)
	return btn

func _create_settings_button() -> Button:
	var btn := _make_round_menu_button(SETTINGS_BTN_SIZE)
	var content := btn.get_node("RoundBtnContent") as Control
	var dots := Label.new()
	dots.text = "•••"
	dots.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dots.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dots.offset_top = -2.0
	dots.add_theme_font_size_override("font_size", SETTINGS_DOTS_FONT_SIZE)
	dots.add_theme_color_override("font_color", Color(0.22, 0.12, 0.04, 1.0))
	dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(dots)
	btn.pressed.connect(_on_settings_pressed)
	return btn

func _on_buy_coins_pressed():
	_show_buy_coins_dialog()

func _push_simple_message_flow(title: String, body: String, ok_text: String = "Закрыть") -> void:
	if UIFlow.has_page(SIMPLE_MESSAGE_FLOW_PAGE_SCRIPT):
		return
	var page: SimpleMessageFlowPage = SIMPLE_MESSAGE_FLOW_PAGE_SCRIPT.new()
	UIFlow.push_instance(page, {
		"title": title,
		"body": body,
		"ok_text": ok_text,
	})


func _on_settings_pressed() -> void:
	if UIFlow.has_page(SETTINGS_CHEATS_FLOW_PAGE_SCRIPT):
		return
	var page: SettingsCheatsFlowPage = SETTINGS_CHEATS_FLOW_PAGE_SCRIPT.new()
	UIFlow.push_instance(page, {})


func _show_buy_coins_dialog() -> void:
	_push_simple_message_flow(
		"Купить монеты",
		"Выберите пакет монет:\n\n100 монет - 50₽\n500 монет - 200₽\n1000 монет - 350₽\n\n(Покупка временно недоступна)",
		"Закрыть"
	)

func _ensure_bottom_nav_shadow() -> void:
	if not is_instance_valid(bottom_nav_bg):
		return
	var bottom_nav: Control = bottom_nav_bg.get_parent() as Control
	if bottom_nav == null:
		return
	var existing := bottom_nav.get_node_or_null("NavShadow")
	if existing != null:
		return
	var nav_shadow := _make_shadow_panel(24, Color(0.08, 0.1, 0.12, 0.9), UI_SHADOW_SIZE, UI_SHADOW_OFFSET)
	nav_shadow.name = "NavShadow"
	nav_shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bottom_nav.add_child(nav_shadow)
	bottom_nav.move_child(nav_shadow, 0)


func _apply_bottom_nav_visuals() -> void:
	_ensure_bottom_nav_shadow()
	if is_instance_valid(bottom_nav_bg):
		bottom_nav_bg.texture = TEX_BOTTOM_NAV_BG
		bottom_nav_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bottom_nav_bg.stretch_mode = TextureRect.STRETCH_SCALE
	for active_bg in [shop_active_bg, main_active_bg, ranks_active_bg]:
		if is_instance_valid(active_bg):
			active_bg.texture = TEX_BOTTOM_NAV_ACTIVE
			active_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			active_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_style_nav_texture_button(shop_btn, TEX_NAV_SHOP)
	_style_nav_texture_button(main_btn, TEX_NAV_HOME)
	_style_nav_texture_button(ranks_btn, TEX_NAV_LEADERBOARD)
	for nav_label in [shop_label, main_label, ranks_label]:
		if is_instance_valid(nav_label):
			nav_label.add_theme_font_size_override("font_size", NAV_LABEL_FONT_SIZE)
			nav_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35))
			nav_label.add_theme_constant_override("outline_size", 1)
			nav_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			nav_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _style_nav_texture_button(btn: TextureButton, tex: Texture2D) -> void:
	if not is_instance_valid(btn):
		return
	btn.texture_normal = tex
	btn.texture_pressed = tex
	btn.texture_hover = tex
	btn.ignore_texture_size = true
	btn.custom_minimum_size = Vector2(NAV_ICON_SIZE, NAV_ICON_SIZE)
	btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn.focus_mode = Control.FOCUS_NONE

func _setup_navigation():
	shop_btn.pressed.connect(func(): _switch_tab("shop"))
	main_btn.pressed.connect(func(): _switch_tab("main"))
	ranks_btn.pressed.connect(func(): _switch_tab("ranks"))


func _setup_menu_tab_flow() -> void:
	shop_tab.visible = false
	ranks_tab.visible = false
	main_tab.visible = false
	call_deferred("_push_menu_tab_page", "main", true)


func _push_menu_tab_page(tab_id: String, instant: bool = false) -> void:
	if UIFlow.has_page(MENU_TAB_FLOW_PAGE_SCRIPT):
		UIFlow.close(MENU_TAB_FLOW_PAGE_SCRIPT)
	var page: MenuTabFlowPage = MENU_TAB_FLOW_PAGE_SCRIPT.new()
	var pushed := UIFlow.push_instance(page, _make_tab_flow_data(tab_id, instant))
	if pushed == null:
		push_warning("main_menu: не удалось открыть таб UIFlow '%s'" % tab_id)


func _make_tab_flow_data(tab_id: String, instant: bool = false) -> Dictionary:
	return {
		"tab_id": tab_id,
		"tab_root": _get_menu_tab_root(tab_id),
		"all_tabs": [shop_tab, main_tab, ranks_tab],
		"instant": instant,
	}


func _get_menu_tab_root(tab_id: String) -> Control:
	match tab_id:
		"shop":
			return shop_tab
		"ranks":
			return ranks_tab
		_:
			return main_tab


func _is_modal_uiflow_open() -> bool:
	return UIFlow.stack_depth() > 1


func _switch_tab(tab_name: String) -> void:
	if tab_name == _current_tab_name:
		return
	if _tab_switch_busy or _is_modal_uiflow_open():
		return
	_tab_switch_busy = true
	_current_tab_name = tab_name
	_push_menu_tab_page(tab_name)
	if is_instance_valid(_golden_pass_fab):
		_golden_pass_fab.visible = (tab_name == "main")
	_refresh_golden_pass_fab_attention()
	if tab_name == "ranks":
		_sync_ranks_level_field_from_manager()
	_update_nav_highlight(tab_name)

func _update_nav_highlight(tab_name: String) -> void:
	var entries := {
		"shop": {"btn": shop_btn, "bg": shop_active_bg, "label": shop_label},
		"main": {"btn": main_btn, "bg": main_active_bg, "label": main_label},
		"ranks": {"btn": ranks_btn, "bg": ranks_active_bg, "label": ranks_label},
	}
	for key in entries.keys():
		var entry: Dictionary = entries[key]
		var btn: TextureButton = entry["btn"]
		var active_bg: TextureRect = entry["bg"]
		var nav_label: Label = entry["label"]
		if not is_instance_valid(btn) or not is_instance_valid(active_bg):
			continue
		var is_active: bool = str(key) == tab_name
		active_bg.visible = is_active
		if is_active:
			UiDialogAnima.play_nav_select(btn)
		else:
			btn.scale = Vector2.ONE
		btn.modulate = NAV_ICON_ACTIVE_MODULATE if is_active else NAV_ICON_INACTIVE_MODULATE
		if is_instance_valid(nav_label):
			nav_label.add_theme_color_override("font_color", NAV_LABEL_ACTIVE_COLOR if is_active else NAV_LABEL_INACTIVE_COLOR)

func _run_web_smoke_test_main_menu_flow() -> void:
	WebSmokeTestBridge.report_phase("main_menu_ready")
	await get_tree().create_timer(1.0).timeout
	if not is_inside_tree():
		return
	_on_play_pressed()

func _on_play_pressed():
	LevelManager.set_current_level(LevelManager.current_level)
	_show_level_start_dialog(LevelManager.current_level)

func _on_editor_pressed():
	get_tree().change_scene_to_file("res://scenes/level_editor.tscn")



func _style_ranks_control_button(btn: Button) -> void:
	if not is_instance_valid(btn):
		return
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.22, 0.38, 0.52, 1.0)
	normal.set_corner_radius_all(16)
	normal.border_width_left = 2
	normal.border_width_top = 2
	normal.border_width_right = 2
	normal.border_width_bottom = 2
	normal.border_color = Color(0.45, 0.62, 0.85, 1.0)
	_apply_menu_shadow(normal)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.32, 0.48, 0.62, 1.0)
	var pressed := normal.duplicate()
	pressed.bg_color = Color(0.16, 0.3, 0.45, 1.0)
	_apply_menu_shadow(hover)
	_apply_menu_shadow(pressed)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_font_size_override("font_size", 32)


func _style_ranks_level_edit() -> void:
	if not is_instance_valid(ranks_level_edit):
		return
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.12, 0.16, 0.2, 0.95)
	normal.set_corner_radius_all(14)
	normal.border_width_left = 2
	normal.border_width_top = 2
	normal.border_width_right = 2
	normal.border_width_bottom = 2
	normal.border_color = Color(0.4, 0.55, 0.7, 1.0)
	_apply_menu_shadow(normal, UI_SHADOW_SIZE_SOFT, UI_SHADOW_OFFSET_SOFT)
	var focus := normal.duplicate()
	focus.border_color = Color(0.55, 0.75, 0.95, 1.0)
	ranks_level_edit.add_theme_stylebox_override("normal", normal)
	ranks_level_edit.add_theme_stylebox_override("focus", focus)
	ranks_level_edit.add_theme_font_size_override("font_size", 28)

func _setup_ranks_level_controls() -> void:
	if is_instance_valid(ranks_minus_btn):
		ranks_minus_btn.pressed.connect(_on_ranks_level_step.bind(-1))
	if is_instance_valid(ranks_plus_btn):
		ranks_plus_btn.pressed.connect(_on_ranks_level_step.bind(1))
	if is_instance_valid(ranks_level_edit):
		ranks_level_edit.text_submitted.connect(_on_ranks_level_submitted)
		ranks_level_edit.focus_exited.connect(_on_ranks_level_focus_exited)
	_style_ranks_control_button(ranks_minus_btn)
	_style_ranks_control_button(ranks_plus_btn)
	_style_ranks_level_edit()
	_sync_ranks_level_field_from_manager()

func _get_max_selectable_level() -> int:
	if LevelManager:
		return LevelManager.get_max_level_number()
	return 1

func _clamp_level_choice(value: int) -> int:
	return clampi(value, 1, _get_max_selectable_level())

func _sync_ranks_level_field_from_manager() -> void:
	if not is_instance_valid(ranks_level_edit) or not LevelManager:
		return
	var lvl := _clamp_level_choice(LevelManager.current_level)
	_syncing_ranks_level_edit = true
	ranks_level_edit.text = str(lvl)
	_syncing_ranks_level_edit = false

func _on_ranks_level_submitted(_text: String) -> void:
	_apply_ranks_level_from_field(true)

func _on_ranks_level_focus_exited() -> void:
	_apply_ranks_level_from_field(true)

func _apply_ranks_level_from_field(force_valid: bool) -> void:
	if not LevelManager or not is_instance_valid(ranks_level_edit):
		return
	var raw := ranks_level_edit.text.strip_edges()
	if raw.is_empty():
		if force_valid:
			_sync_ranks_level_field_from_manager()
		return
	if not raw.is_valid_int():
		if force_valid:
			_sync_ranks_level_field_from_manager()
		return
	var parsed := int(raw)
	var clamped := _clamp_level_choice(parsed)
	LevelManager.set_current_level(clamped)
	_update_level_label()
	if clamped != parsed or force_valid:
		_sync_ranks_level_field_from_manager()

func _on_ranks_level_step(delta: int) -> void:
	if not LevelManager:
		return
	var max_lvl := _get_max_selectable_level()
	var next := clampi(LevelManager.current_level + delta, 1, max_lvl)
	LevelManager.set_current_level(next)
	_update_level_label()
	_sync_ranks_level_field_from_manager()

func _style_secondary_action_button(btn: Button) -> void:
	var normal_style := StyleBoxFlat.new()
	normal_style.bg_color = Color(0.22, 0.38, 0.52, 1.0)
	normal_style.corner_radius_top_left = 16
	normal_style.corner_radius_top_right = 16
	normal_style.corner_radius_bottom_left = 16
	normal_style.corner_radius_bottom_right = 16
	normal_style.border_width_top = 2
	normal_style.border_width_bottom = 2
	normal_style.border_width_left = 2
	normal_style.border_width_right = 2
	normal_style.border_color = Color(0.45, 0.62, 0.85, 1.0)
	_apply_menu_shadow(normal_style)
	var hover_style := normal_style.duplicate()
	hover_style.bg_color = Color(0.32, 0.48, 0.62, 1.0)
	var pressed_style := normal_style.duplicate()
	pressed_style.bg_color = Color(0.16, 0.3, 0.45, 1.0)
	_apply_menu_shadow(hover_style)
	_apply_menu_shadow(pressed_style)
	btn.add_theme_stylebox_override("normal", normal_style)
	btn.add_theme_stylebox_override("hover", hover_style)
	btn.add_theme_stylebox_override("pressed", pressed_style)
	btn.add_theme_font_size_override("font_size", 28)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	btn.add_theme_constant_override("outline_size", 3)

func _style_play_button() -> void:
	if not is_instance_valid(play_button):
		return
	play_button.texture_normal = TEX_UI_PLAY_BTN
	play_button.texture_pressed = TEX_UI_PLAY_BTN
	play_button.texture_hover = TEX_UI_PLAY_BTN
	play_button.ignore_texture_size = true
	play_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	play_button.focus_mode = Control.FOCUS_NONE
	play_button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	var btn_w := 400.0
	var btn_h := btn_w * PLAY_BTN_TEX_SIZE.y / PLAY_BTN_TEX_SIZE.x
	play_button.custom_minimum_size = Vector2(btn_w, btn_h)
	var bottom_gap := 142.0
	play_button.offset_left = -btn_w * 0.5
	play_button.offset_right = btn_w * 0.5
	play_button.offset_top = -bottom_gap - btn_h
	play_button.offset_bottom = -bottom_gap
	play_button.z_index = 2
	_ensure_play_button_shadow()
	_ensure_play_level_banner()
	call_deferred("_update_play_button_pivot")



func _ensure_play_button_shadow() -> void:
	if not is_instance_valid(play_button):
		return
	var parent: Control = play_button.get_parent() as Control
	if parent == null:
		return
	var shadow: PanelContainer = parent.get_node_or_null("PlayButtonShadow") as PanelContainer
	if shadow == null:
		shadow = _make_shadow_panel(28, Color(0.1, 0.42, 0.18, 0.55), UI_SHADOW_SIZE, UI_SHADOW_OFFSET)
		shadow.name = "PlayButtonShadow"
		parent.add_child(shadow)
		parent.move_child(shadow, play_button.get_index())
	shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shadow.anchor_left = play_button.anchor_left
	shadow.anchor_top = play_button.anchor_top
	shadow.anchor_right = play_button.anchor_right
	shadow.anchor_bottom = play_button.anchor_bottom
	shadow.offset_left = play_button.offset_left
	shadow.offset_top = play_button.offset_top
	shadow.offset_right = play_button.offset_right
	shadow.offset_bottom = play_button.offset_bottom
	shadow.grow_horizontal = play_button.grow_horizontal
	shadow.grow_vertical = play_button.grow_vertical
	shadow.z_index = play_button.z_index - 1
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _apply_play_level_banner_style(label: Label) -> void:
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 54)
	label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.22, 0.1, 0.75))
	label.add_theme_constant_override("outline_size", 2)
	label.set_meta(&"game_fonts_heavy", true)


func _ensure_play_level_banner() -> void:
	if not is_instance_valid(play_button):
		return
	var old_on_tab := main_tab.get_node_or_null("PlayLevelBanner") if is_instance_valid(main_tab) else null
	if old_on_tab != null:
		old_on_tab.queue_free()
	var overlay := play_button.get_node_or_null("PlayLevelOverlay") as Control
	if overlay == null:
		overlay = Control.new()
		overlay.name = "PlayLevelOverlay"
		overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		play_button.add_child(overlay)
	var existing := overlay.get_node_or_null("PlayLevelBanner") as Label
	if existing != null:
		_play_level_banner = existing
	else:
		_play_level_banner = Label.new()
		_play_level_banner.name = "PlayLevelBanner"
		_play_level_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.add_child(_play_level_banner)
	_apply_play_level_banner_style(_play_level_banner)
	call_deferred("_refresh_play_level_banner")


func _setup_play_button_press_feedback() -> void:
	if not is_instance_valid(play_button):
		return
	if play_button.button_down.is_connected(_on_play_button_down):
		return
	play_button.button_down.connect(_on_play_button_down)
	play_button.button_up.connect(_on_play_button_up)
	play_button.focus_exited.connect(_on_play_button_up)

func _update_play_button_pivot() -> void:
	if is_instance_valid(play_button):
		play_button.pivot_offset = play_button.size * 0.5

func _on_play_button_down() -> void:
	if not is_instance_valid(play_button):
		return
	_update_play_button_pivot()
	play_button.modulate = Color(0.86, 0.86, 0.86, 1.0)
	UiDialogAnima.play_button_press(play_button, PLAY_BTN_PRESS_SCALE)

func _on_play_button_up() -> void:
	if not is_instance_valid(play_button):
		return
	play_button.modulate = Color(1.0, 1.0, 1.0, 1.0)
	UiDialogAnima.play_button_release(play_button)

func _update_level_label() -> void:
	var lvl := LevelManager.current_level if LevelManager else 1
	_ensure_play_level_banner()
	if _play_level_banner != null and is_instance_valid(_play_level_banner):
		_play_level_banner.text = "Уровень %d" % lvl
		_refresh_play_level_banner()

func _refresh_play_level_banner() -> void:
	if _play_level_banner == null or not is_instance_valid(_play_level_banner):
		return
	_play_level_banner.queue_redraw()


func _update_version_label():
	if is_instance_valid(version_label):
		var ver = VersionManager.get_version() if VersionManager else "0.1"
		version_label.text = "v" + str(ver)
		version_label.add_theme_font_size_override("font_size", 18)
		version_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65, 0.8))
		version_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.4))
		version_label.add_theme_constant_override("outline_size", 2)

func _show_level_start_dialog(level: int):
	if _level_start_dialog_shown or _is_modal_uiflow_open():
		return
	_level_start_dialog_shown = true
	var page := LevelStartFlowPage.new()
	page.start_gameplay.connect(_on_level_start_dialog_completed)
	UIFlow.push_instance(page, level)

func _on_level_start_dialog_completed(selected_boosts: Dictionary, mort_bonuses: Dictionary):
	# Сохраняем выбранные усиления в LevelManager
	LevelManager.selected_prelevel_boosts = selected_boosts
	if WebSmokeTestBridge and WebSmokeTestBridge.is_active():
		WebSmokeTestBridge.report_phase("menu_to_battle_transition")
	# Загружаем игровую сцену с fade-переходом
	SceneTransition.change_scene_with_error_handler(GAME_BOARD_SCENE_PATH, _on_board_load_failed)


func _on_board_load_failed(err: int) -> void:
	if err != OK:
		push_error("Не удалось загрузить сцену игрового поля: код ", err)
		_show_fatal_scene_switch_dialog(GAME_BOARD_SCENE_PATH, err)

func _show_fatal_scene_switch_dialog(scene_path: String, err_code: int) -> void:
	_push_simple_message_flow(
		"Ошибка сцены",
		"Не удалось открыть игру (%s).\nКод ошибки Godot: %s." % [scene_path, str(err_code)],
		"ОК"
	)

func _build_shop_tab():
	if shop_tab == null or not is_instance_valid(shop_tab):
		return
	
	var shop_tab_node = shop_tab
	for child in shop_tab_node.get_children():
		child.queue_free()
	
	var scroll = ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.add_theme_constant_override("margin_left", 20)
	scroll.add_theme_constant_override("margin_right", 20)
	scroll.add_theme_constant_override("margin_top", 36)
	scroll.add_theme_constant_override("margin_bottom", 20)
	shop_tab_node.add_child(scroll)
	
	var vbox = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 20)
	scroll.add_child(vbox)
	
	var title = Label.new()
	title.text = "МАГАЗИН"
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.65))
	title.add_theme_constant_override("outline_size", 2)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	
	vbox.add_child(_create_spacer_v(20))
	
	if not LevelManager.is_starter_pack_purchased():
		var starter = _create_shop_offer(
			"СТАРТОВЫЙ ПАКЕТ",
			"Специальное предложение!",
			["1000 золотых", "4× Водный шар / Огненная стрела / Вихрь / Корни"],
			"1$",
			Color(0.8, 0.3, 0.2, 1.0),
			"starter",
			true
		)
		vbox.add_child(starter)
		vbox.add_child(_create_spacer_v(15))
	
	var medium = _create_shop_offer(
		"СРЕДНИЙ ПАКЕТ",
		"Отличное предложение",
		["2500 золотых", "5× Водный шар / Огненная стрела / Вихрь / Корни"],
		"5$",
		Color(0.2, 0.5, 0.8, 1.0),
		"medium",
		false
	)
	vbox.add_child(medium)
	vbox.add_child(_create_spacer_v(15))
	
	var best = _create_shop_offer(
		"САМЫЙ ВЫГОДНЫЙ",
		"Лучшее предложение!",
		["5000 золотых", "10× Водный шар / Огненная стрела / Вихрь / Корни"],
		"9$",
		Color(0.6, 0.3, 0.8, 1.0),
		"best",
		false
	)
	vbox.add_child(best)

func _create_spacer_v(height: float) -> Control:
	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	return spacer

func _create_shop_offer(title: String, subtitle: String, items: Array, price: String, color: Color, pack_type: String, is_special: bool) -> Control:
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 180)
	
	var bg_style = StyleBoxFlat.new()
	bg_style.bg_color = Color(0.15, 0.15, 0.15, 0.95)
	bg_style.corner_radius_top_left = 20
	bg_style.corner_radius_top_right = 20
	bg_style.corner_radius_bottom_left = 20
	bg_style.corner_radius_bottom_right = 20
	bg_style.border_width_top = 4
	bg_style.border_width_bottom = 4
	bg_style.border_width_left = 4
	bg_style.border_width_right = 4
	bg_style.border_color = color
	_apply_menu_shadow(bg_style, 10, Vector2(0, 5))
	panel.add_theme_stylebox_override("panel", bg_style)
	
	var hbox = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 20)
	panel.add_child(hbox)
	
	hbox.add_child(_create_spacer(15))
	
	var content_vbox = VBoxContainer.new()
	content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_vbox.add_theme_constant_override("separation", 8)
	hbox.add_child(content_vbox)
	
	var title_label = Label.new()
	title_label.text = title
	title_label.add_theme_font_size_override("font_size", 32)
	title_label.add_theme_color_override("font_color", color)
	title_label.add_theme_color_override("font_outline_color", Color.BLACK)
	title_label.add_theme_constant_override("outline_size", 2)
	content_vbox.add_child(title_label)
	
	var subtitle_label = Label.new()
	subtitle_label.text = subtitle
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subtitle_label.clip_contents = true
	subtitle_label.add_theme_font_size_override("font_size", 18)
	subtitle_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	content_vbox.add_child(subtitle_label)
	
	content_vbox.add_child(_create_spacer_v(5))
	
	for item in items:
		var item_label = Label.new()
		item_label.text = "  - " + item
		item_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_label.clip_contents = true
		item_label.add_theme_font_size_override("font_size", 18)
		item_label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
		content_vbox.add_child(item_label)
	
	var buy_btn = Button.new()
	buy_btn.text = price
	buy_btn.custom_minimum_size = Vector2(150, 80)
	
	var btn_style = StyleBoxFlat.new()
	btn_style.bg_color = color
	btn_style.corner_radius_top_left = 15
	btn_style.corner_radius_top_right = 15
	btn_style.corner_radius_bottom_left = 15
	btn_style.corner_radius_bottom_right = 15
	btn_style.border_width_top = 3
	btn_style.border_width_bottom = 3
	btn_style.border_width_left = 3
	btn_style.border_width_right = 3
	btn_style.border_color = color.lightened(0.3)
	_apply_menu_shadow(btn_style, UI_SHADOW_SIZE_SOFT, UI_SHADOW_OFFSET_SOFT)
	
	var hover_style = btn_style.duplicate()
	hover_style.bg_color = color.lightened(0.2)
	
	var pressed_style = btn_style.duplicate()
	pressed_style.bg_color = color.darkened(0.2)
	_apply_menu_shadow(hover_style, UI_SHADOW_SIZE_SOFT, UI_SHADOW_OFFSET_SOFT)
	_apply_menu_shadow(pressed_style, UI_SHADOW_SIZE_SOFT, UI_SHADOW_OFFSET_SOFT)
	
	buy_btn.add_theme_stylebox_override("normal", btn_style)
	buy_btn.add_theme_stylebox_override("hover", hover_style)
	buy_btn.add_theme_stylebox_override("pressed", pressed_style)
	buy_btn.add_theme_font_size_override("font_size", 40)
	buy_btn.add_theme_color_override("font_color", Color.WHITE)
	buy_btn.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	buy_btn.add_theme_constant_override("outline_size", 2)
	
	buy_btn.pressed.connect(_on_shop_purchase.bind(pack_type))
	hbox.add_child(buy_btn)
	
	hbox.add_child(_create_spacer(15))
	
	if is_special:
		var badge = Label.new()
		badge.text = "ТОЛЬКО 1 РАЗ!"
		badge.add_theme_font_size_override("font_size", 16)
		badge.add_theme_color_override("font_color", Color(1.0, 0.9, 0.2))
		badge.add_theme_color_override("font_outline_color", Color(0.5, 0.2, 0.0))
		badge.add_theme_constant_override("outline_size", 2)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		badge.offset_left = -150
		badge.offset_top = 5
		badge.offset_right = -10
		badge.offset_bottom = 30
		panel.add_child(badge)
	
	return panel

func _on_shop_purchase(pack_type: String) -> void:
	var body := ""
	match pack_type:
		"starter":
			body = "Стартовый пакет:\n\n• 1000 золотых 🪙\n• 4× Водный шар, Огненная стрела, Вихрь, Корни 🎮\n• Цена: 1$\n\n(Покупка через платёжную систему\nвременно недоступна)"
		"medium":
			body = "Средний пакет:\n\n• 2500 золотых 🪙\n• 5× Водный шар, Огненная стрела, Вихрь, Корни 🎮\n• Цена: 5$\n\n(Покупка через платёжную систему\nвременно недоступна)"
		"best":
			body = "Самый выгодный пакет:\n\n• 5000 золотых 🪙\n• 10× Водный шар, Огненная стрела, Вихрь, Корни 🎮\n• Цена: 9$\n\n(Покупка через платёжную систему\nвременно недоступна)"
	_push_simple_message_flow("Покупка", body, "Понятно")
