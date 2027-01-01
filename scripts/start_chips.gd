extends RefCounted

# Six rows from top to bottom. A dot is random, digits index CHIP_TEXTURES.
const EMPTY := ["........", "........", "........", "........", "........", "........"]
const SIDES := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


static func allowed(rows: Array, x: int, y: int) -> Array:
	var colors := [0, 1, 2, 3]
	for side in SIDES:
		var cell := Vector2i(x, y) + Vector2i(side)
		if cell.x >= 0 and cell.x < 8 and cell.y >= 0 and cell.y < 6:
			var neighbor: String = rows[cell.y][cell.x]
			if neighbor != ".":
				colors.erase(int(neighbor))
	return colors


static func validate(rows: Variant) -> String:
	if not rows is Array or rows.size() != 6:
		return "Для стартовых фишек нужно 6 рядов."
	for row in rows:
		if not row is String or row.length() != 8:
			return "В каждом ряду должно быть 8 фишек."
		for symbol in row:
			if not ".0123".contains(symbol):
				return "Допустимы только точка и цифры 0–3."
	# Reserve room for arrow, bomb and rainbow selected before a level.
	if "".join(rows).count(".") < 3:
		return "Оставьте 3 свободные клетки для стартовых бонусов."
	for y in 6:
		for x in 8:
			if rows[y][x] == "." and allowed(rows, x, y).is_empty():
				return "Клетка %d, %d окружена четырьмя цветами." % [x + 1, y + 1]
	return ""


static func apply(rows: Array, chips: Array, offset: int, rng: RandomNumberGenerator) -> void:
	for y in 6:
		for x in 8:
			var symbol: String = rows[y][x]
			if symbol != ".":
				chips[offset + y][x] = int(symbol)
			else:
				var colors := allowed(rows, x, y)
				if not colors.has(chips[offset + y][x]):
					chips[offset + y][x] = colors[rng.randi_range(0, colors.size() - 1)]
