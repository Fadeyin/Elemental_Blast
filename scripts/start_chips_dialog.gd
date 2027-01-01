extends ConfirmationDialog

signal applied(rows: Array)

const Mask = preload("res://scripts/start_chips.gd")
const TEXTURES := [
	preload("res://textures/Chip_Base_Red.png"),
	preload("res://textures/Chip_Base_Blue.png"),
	preload("res://textures/Chip_Base_Green.png"),
	preload("res://textures/Chip_Base_White.png")
]

var rows: Array
var brush := 0
var cells := GridContainer.new()
var hint := Label.new()


func _ready() -> void:
	title = "Стартовые фишки"
	ok_button_text = "Применить"
	cancel_button_text = "Отмена"
	var tools := VBoxContainer.new()
	add_child(tools)
	var palette := OptionButton.new()
	for label in ["Огонь", "Вода", "Земля", "Воздух", "Ластик"]:
		palette.add_item(label)
	palette.item_selected.connect(func(index: int): brush = index)
	tools.add_child(palette)
	cells.columns = 8
	tools.add_child(cells)
	for i in 48:
		var button := Button.new()
		button.custom_minimum_size = Vector2(52, 52)
		button.expand_icon = true
		button.pressed.connect(paint.bind(i % 8, i / 8))
		cells.add_child(button)
	tools.add_child(hint)
	confirmed.connect(func(): applied.emit(rows.duplicate()))
	visibility_changed.connect(func():
		if not visible:
			queue_free()
	)


func open_mask(source: Variant) -> void:
	var error := Mask.validate(source)
	rows = source.duplicate() if error.is_empty() else Mask.EMPTY.duplicate()
	refresh()
	if not error.is_empty():
		hint.text = "Ошибка маски. Примените новую или отмените."
	popup_centered()


func paint(x: int, y: int) -> void:
	var row: String = rows[y]
	var color := str(brush) if brush < 4 else "."
	rows[y] = row.left(x) + color + row.substr(x + 1)
	refresh()


func refresh() -> void:
	for i in 48:
		var button: Button = cells.get_child(i)
		var symbol: String = rows[i / 8][i % 8]
		button.icon = null if symbol == "." else TEXTURES[int(symbol)]
		button.text = "·" if symbol == "." else ""
	var error := Mask.validate(rows)
	get_ok_button().disabled = not error.is_empty()
	hint.text = "Точка — случайная фишка. Фиксация только на старте." if error.is_empty() else error
