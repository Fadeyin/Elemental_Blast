extends GutTest

const INGAME_BOOSTER_TUTORIAL_FLOW_PAGE := preload("res://scripts/ui_flow/pages/ingame_booster_tutorial_flow_page.gd")
const LEVEL_END_FLOW_PAGE := preload("res://scripts/ui_flow/pages/level_end_flow_page.gd")
const MENU_TAB_FLOW_PAGE := preload("res://scripts/ui_flow/pages/menu_tab_flow_page.gd")
const BOOSTER_PURCHASE_FLOW_PAGE := preload("res://scripts/ui_flow/pages/booster_purchase_flow_page.gd")
const SIMPLE_MESSAGE_FLOW_PAGE := preload("res://scripts/ui_flow/pages/simple_message_flow_page.gd")
const MORT_HELMET_RULES_FLOW_PAGE := preload("res://scripts/ui_flow/pages/mort_helmet_rules_flow_page.gd")
const MORT_HELMET_TUTORIAL_FLOW_PAGE := preload("res://scripts/ui_flow/pages/mort_helmet_tutorial_flow_page.gd")
const LEVEL1_TUTORIAL_FLOW_PAGE := preload("res://scripts/ui_flow/pages/level1_tutorial_flow_page.gd")
const SETTINGS_CHEATS_FLOW_PAGE := preload("res://scripts/ui_flow/pages/settings_cheats_flow_page.gd")


func after_each() -> void:
	if UIFlow:
		UIFlow.clear_stack()
		# Allow deferred queue_free calls to finish before GUT checks orphans.
		await wait_process_frames(2)


func test_uiflow_autoloads_ready() -> void:
	assert_not_null(UIFlow, "UIFlow должен быть autoload")
	assert_not_null(UIFlowUI, "UIFlowUI должен быть autoload")
	assert_not_null(UIFlowUI.Toast, "UIFlowUI.Toast должен быть доступен")
	assert_true(UIFlow.has_method("push_instance"))


func test_level_start_flow_page_can_be_created() -> void:
	var page := LevelStartFlowPage.new()
	add_child_autofree(page)
	assert_true(page is UIFlowPage)
	assert_true(page.is_modal)


func test_level_end_flow_page_can_be_created() -> void:
	var page = LEVEL_END_FLOW_PAGE.new()
	add_child_autofree(page)
	assert_true(page is UIFlowPage)
	assert_true(page.is_modal)


func test_menu_tab_flow_page_can_be_created() -> void:
	var page = MENU_TAB_FLOW_PAGE.new()
	add_child_autofree(page)
	assert_true(page is UIFlowPage)
	assert_false(page.is_modal)


func test_booster_purchase_flow_page_can_be_created() -> void:
	var page = BOOSTER_PURCHASE_FLOW_PAGE.new()
	add_child_autofree(page)
	assert_true(page is UIFlowPage)
	assert_true(page.is_modal)


func test_booster_purchase_flow_page_setup() -> void:
	var page = BOOSTER_PURCHASE_FLOW_PAGE.new()
	add_child_autofree(page)
	page._on_opened({
		"display_name": "Молот",
		"icon_tex": null,
		"cost": 200,
		"pack_qty": 3,
		"player_coins": 500,
		"can_afford": true,
		"header_title": "БУСТЕР ЗАКОНЧИЛСЯ",
	})
	await wait_process_frames(3)
	assert_not_null(page.find_child("BoosterPurchaseDialogHost", true, false))
	assert_not_null(page.find_child("BoosterShopPanel", true, false))


func test_simple_message_flow_page_setup() -> void:
	var page = SIMPLE_MESSAGE_FLOW_PAGE.new()
	add_child_autofree(page)
	page._on_opened({
		"title": "Настройки",
		"body": "Тестовое сообщение",
		"ok_text": "Закрыть",
	})
	await wait_process_frames(3)
	assert_not_null(page.find_child("SimpleMessageDialogHost", true, false))
	assert_not_null(page.find_child("SimpleMessagePanel", true, false))


func test_simple_message_flow_page_scene_to_menu_action() -> void:
	var page = SIMPLE_MESSAGE_FLOW_PAGE.new()
	add_child_autofree(page)
	page._on_opened({
		"title": "Ошибка",
		"body": "Тест",
		"ok_text": "В меню",
		"ok_action": "scene_to_menu",
	})
	await wait_process_frames(2)
	assert_not_null(page.find_child("SimpleMessageDialogHost", true, false))


func test_mort_helmet_rules_flow_page_setup() -> void:
	var page = MORT_HELMET_RULES_FLOW_PAGE.new()
	add_child_autofree(page)
	page._on_opened({})
	await wait_process_frames(3)
	assert_not_null(page.find_child("MortHelmetRulesDialogHost", true, false))
	assert_not_null(page.find_child("MortHelmetRulesPanel", true, false))


func test_mort_helmet_tutorial_flow_page_setup() -> void:
	var page = MORT_HELMET_TUTORIAL_FLOW_PAGE.new()
	add_child_autofree(page)
	page._on_opened({
		"section_rect": Rect2(40, 200, 560, 120),
		"info_rect": Rect2(520, 210, 40, 40),
	})
	await wait_process_frames(3)
	assert_not_null(page.find_child("MortHelmetTutorialDialogHost", true, false))


func test_level1_tutorial_flow_page_setup() -> void:
	var page = LEVEL1_TUTORIAL_FLOW_PAGE.new()
	add_child_autofree(page)
	page._on_opened({"board": null})
	await wait_process_frames(3)
	assert_not_null(page.find_child("Level1TutorialOverlayHost", true, false))
	assert_not_null(page.get_overlay())


func test_ingame_booster_tutorial_flow_page_setup() -> void:
	var page = INGAME_BOOSTER_TUTORIAL_FLOW_PAGE.new()
	add_child_autofree(page)
	page._on_opened({
		"highlight_rect": Rect2(40, 900, 112, 112),
		"hint_text": "Тестовая подсказка бустера",
		"tutorial_key": "hammer",
	})
	await wait_process_frames(5)
	assert_not_null(page.find_child("IngameBoosterTutorialDialogHost", true, false))


func test_level_end_flow_page_victory_setup() -> void:
	var page = LEVEL_END_FLOW_PAGE.new()
	add_child_autofree(page)
	page._on_opened({
		"mode": "victory",
		"total": 100,
		"base_reward": 50,
		"chips_bonus": 50,
		"bonus_chips_count": 2,
		"coins_per_bonus_chip": 25,
	})
	await wait_process_frames(3)
	assert_not_null(page.find_child("LevelEndDialogHost", true, false))
	assert_not_null(page.find_child("LevelEndDimmer", true, false))


func test_settings_cheats_flow_page_setup() -> void:
	var page = SETTINGS_CHEATS_FLOW_PAGE.new()
	add_child_autofree(page)
	page._on_opened({})
	await wait_process_frames(3)
	assert_not_null(page.find_child("SettingsCheatsPanel", true, false))


func test_level_end_dialog_victory_confetti() -> void:
	var dialog := Control.new()
	dialog.set_script(load("res://scripts/level_end_dialog.gd"))
	add_child_autofree(dialog)
	dialog.setup_victory(100, 50, 50, 2, 25)
	await wait_process_frames(3)
	assert_not_null(dialog.find_child("TitleLabel", true, false))
	assert_gt(dialog.find_child("TitleLabel", true, false).text.length(), 0)
	assert_not_null(dialog.find_child("LevelEndVictoryGlow", true, false))
	var glow := dialog.find_child("LevelEndVictoryGlow", true, false) as Control
	var center := dialog.find_child("LevelEndCenter", true, false) as Control
	assert_not_null(center)
	assert_eq(glow.get_parent(), center, "Glow должен быть внутри LevelEndCenter")
	assert_lt(glow.get_index(), center.find_child("LevelEndPanel", true, false).get_index(), "Glow должен быть за панелью")
	assert_not_null(dialog.find_child("LevelEndConfetti", true, false))
	assert_not_null(dialog.find_child("LevelEndFireworks", true, false))


func test_level_end_dialog_defeat_has_no_victory_effects() -> void:
	var dialog := Control.new()
	dialog.set_script(load("res://scripts/level_end_dialog.gd"))
	add_child_autofree(dialog)
	dialog.setup_defeat_no_lives(100, 50, 3, true)
	await wait_process_frames(3)
	assert_not_null(dialog.find_child("TitleLabel", true, false))
	assert_gt(dialog.find_child("TitleLabel", true, false).text.length(), 0)
	assert_not_null(dialog.find_child("ContentVBox", true, false))
	var content := dialog.find_child("ContentVBox", true, false) as VBoxContainer
	assert_gt(content.get_child_count(), 2, "Окно поражения должно содержать заголовок, текст и кнопки")
	assert_null(dialog.find_child("LevelEndFireworks", true, false))
	assert_null(dialog.find_child("LevelEndConfetti", true, false))
	assert_null(dialog.find_child("LevelEndVictoryGlow", true, false))


func test_ui_dialog_styles_panel_uses_flat_style() -> void:
	var style := UiDialogStyles.make_flat_panel_stylebox()
	assert_true(style is StyleBoxFlat, "Панель диалога должна быть StyleBoxFlat")
	assert_gt(style.bg_color.a, 0.9, "Фон панели должен быть непрозрачным")
	assert_gte(style.corner_radius_top_left, 12, "Панель должна иметь скругление")


func test_dialog_labels_have_readability_outline() -> void:
	var title := UiDialogStyles.create_title_label("Тест", 24)
	autofree(title)
	assert_eq(title.get_theme_constant("outline_size"), 2, "Заголовок диалога должен иметь тонкую обводку")
	assert_gt(title.get_theme_color("font_outline_color").a, 0.2, "Обводка заголовка должна быть заметной")
	assert_lt(title.get_theme_color("font_color").get_luminance(), 0.35, "Текст заголовка должен быть тёмным на светлой панели")
	var body := UiDialogStyles.create_body_label("Текст 123", 18)
	autofree(body)
	assert_eq(body.get_theme_constant("outline_size"), 2, "Текст диалога должен иметь тонкую обводку")


func test_dialog_panel_has_dark_label_theme() -> void:
	var panel := UiDialogStyles.create_dialog_panel()
	autofree(panel)
	assert_not_null(panel.theme, "Панель диалога должна иметь локальную тему")
	assert_lt(panel.theme.get_color("font_color", "Label").get_luminance(), 0.35)


func test_level_start_dialog_labels_use_dark_colors() -> void:
	var dialog := Control.new()
	dialog.set_script(load("res://scripts/level_start_dialog.gd"))
	add_child_autofree(dialog)
	dialog.setup()
	await wait_process_frames(5)
	var panel := dialog.find_child("LevelStartPanel", true, false) as PanelContainer
	assert_not_null(panel)
	var labels: Array[Label] = []
	_collect_labels(panel, labels)
	assert_gt(labels.size(), 3, "В диалоге старта уровня должны быть подписи")
	for label in labels:
		var color := label.get_theme_color("font_color")
		if label.get_parent() is UiTexturedButton:
			assert_gt(color.get_luminance(), 0.72, "Light text on textured buttons")
			continue
		assert_lt(color.get_luminance(), 0.72, "Подпись '%s' должна быть тёмной: %s" % [label.text, str(color)])


func _collect_labels(node: Node, out: Array[Label]) -> void:
	if node is Label:
		out.append(node as Label)
	for child in node.get_children():
		_collect_labels(child, out)


func test_clear_stack_unblocks_level_end_after_menu_tab() -> void:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	UIFlow.set_ui_root(host)
	UIFlow.clear_stack()
	var tab_stub := Control.new()
	host.add_child(tab_stub)
	var menu_page = MENU_TAB_FLOW_PAGE.new()
	UIFlow.push_instance(menu_page, {
		"tab_id": "main",
		"tab_root": tab_stub,
		"all_tabs": [tab_stub],
		"instant": true,
	})
	assert_eq(UIFlow.stack_depth(), 1, "После входа в меню на стеке должен быть таб")
	UIFlow.clear_stack()
	assert_eq(UIFlow.stack_depth(), 0, "clear_stack перед боем должен сбрасывать MenuTabFlowPage")
	var end_page = LEVEL_END_FLOW_PAGE.new()
	var pushed := UIFlow.push_instance(end_page, {
		"mode": "victory",
		"total": 100,
		"base_reward": 50,
		"chips_bonus": 0,
		"bonus_chips_count": 0,
		"coins_per_bonus_chip": 25,
	})
	assert_not_null(pushed, "LevelEndFlowPage должен открываться после clear_stack")
	assert_eq(UIFlow.stack_depth(), 1)
	UIFlow.clear_stack()


func test_freed_page_during_scene_change_is_not_an_input_target() -> void:
	var nav := UIFlowNavigator.new()
	var focus := UIFlowFocusNavigator.new()
	var handler := UIFlowInputHandler.new()
	autofree(nav)
	autofree(focus)
	autofree(handler)
	focus._navigator = nav
	handler._navigator = nav
	var page := LevelStartFlowPage.new()
	nav._stack.append({"instance": page})
	assert_eq(focus._top_page(), page)
	assert_eq(handler._get_top_page(), page)
	page.free()
	assert_null(focus._top_page())
	assert_null(handler._get_top_page())
	nav._stack.clear()
