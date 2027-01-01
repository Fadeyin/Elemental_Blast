extends ConfirmationDialog

signal applied(level: Dictionary)

const Block = preload("res://scripts/level_block.gd")
const NONE := Vector2i(-1, -1)
var source: Dictionary
var first := NONE
var selection := Rect2i()
var target := NONE
var candidate := {}
var cells := GridContainer.new()
var operation := OptionButton.new()
var horizontal := CheckBox.new()
var vertical := CheckBox.new()
var hint := Label.new()


func _ready() -> void:
	title = "Блок поля"
	ok_button_text = "Применить"
	cancel_button_text = "Отмена"
	var body := VBoxContainer.new()
	add_child(body)
	for label in ["Отразить на месте", "Копировать", "Перенести"]:
		operation.add_item(label)
	body.add_child(operation)
	operation.item_selected.connect(func(_index):
		target = NONE
		refresh()
	)
	var options := HBoxContainer.new()
	body.add_child(options)
	horizontal.text = "Лево ↔ право"
	horizontal.button_pressed = true
	vertical.text = "Верх ↔ низ"
	for axis in [horizontal, vertical]:
		options.add_child(axis)
		axis.toggled.connect(func(_pressed): refresh())
	var reset := Button.new()
	reset.text = "Выделить заново"
	reset.pressed.connect(clear_selection)
	options.add_child(reset)
	cells.columns = 8
	body.add_child(cells)
	for i in 80:
		var button := Button.new()
		button.custom_minimum_size = Vector2(58, 52)
		button.clip_text = true
		button.pressed.connect(pick.bind(Vector2i(i % 8, i / 8)))
		cells.add_child(button)
	var legend := Label.new()
	legend.text = "М враг · П портал · Я ящик · С стена · Б босс"
	body.add_child(legend)
	body.add_child(hint)
	confirmed.connect(func():
		if not candidate.is_empty():
			applied.emit(candidate)
	)
	visibility_changed.connect(func():
		if not visible:
			queue_free()
	)


func open_level(level: Dictionary) -> void:
	source = level
	refresh()
	popup_centered()


func clear_selection() -> void:
	first = NONE
	selection = Rect2i()
	target = NONE
	refresh()


func pick(cell: Vector2i) -> void:
	if first == NONE:
		first = cell
	elif not selection.has_area():
		selection = Rect2i(first.min(cell), (first - cell).abs() + Vector2i.ONE)
	elif operation.selected != 0:
		target = cell
	else:
		clear_selection()
		first = cell
	refresh()


func refresh() -> void:
	candidate = {}
	var origin := selection.position if operation.selected == 0 else target
	if first == NONE:
		hint.text = "Выберите первый угол блока."
	elif not selection.has_area():
		hint.text = "Укажите второй угол или нажмите ту же клетку."
	elif origin == NONE:
		hint.text = "Куда поместить левый верхний угол?"
	elif operation.selected == 0 and not horizontal.button_pressed and not vertical.button_pressed:
		hint.text = "Выберите ось отражения."
	else:
		var result := Block.preview(source, selection, origin, operation.selected == 1,
			horizontal.button_pressed, vertical.button_pressed)
		candidate = result.get("level", {})
		hint.text = result.get("error", "Бирюзовым показан результат.")
	get_ok_button().disabled = candidate.is_empty()
	for i in 80:
		var cell := Vector2i(i % 8, i / 8)
		var button: Button = cells.get_child(i)
		button.text = ""
		button.self_modulate = Color.WHITE
		if selection.has_point(cell) or cell == first:
			button.self_modulate = Color("ffcb63")
		if not candidate.is_empty() and Rect2i(origin, selection.size).has_point(cell):
			button.self_modulate = Color("52f7de")
	var level := source if candidate.is_empty() else candidate
	for kind in Block.KINDS:
		for item in level.get(kind, []):
			var rect := Block.footprint(kind, item).intersection(Block.FIELD)
			var mark: String = {"start_monsters": "М", "scheduled_spawns": "П",
				"boss_units": "Б", "obstacles": "С" if item.get("type") == "wall" else "Я"}[kind]
			for y in range(rect.position.y, rect.end.y):
				for x in range(rect.position.x, rect.end.x):
					var button: Button = cells.get_child(y * 8 + x)
					button.text += mark + str(int(item.get("hp", 1)))
