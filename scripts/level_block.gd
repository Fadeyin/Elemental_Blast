extends RefCounted

const FIELD := Rect2i(0, 0, 8, 10)
const KINDS := ["start_monsters", "scheduled_spawns", "obstacles", "boss_units"]


static func footprint(kind: String, item: Dictionary) -> Rect2i:
	if kind == "boss_units":
		return Rect2i(int(item.anchor_x), int(item.anchor_y), int(item.width), int(item.height))
	return Rect2i(int(item.x), int(item.y), 1, 1)


# A failed preview never changes the source. Keep array order for scheduled spawns.
static func preview(level: Dictionary, selection: Rect2i, target: Vector2i,
		copy: bool, flip_x: bool, flip_y: bool) -> Dictionary:
	if not selection.has_area() or not FIELD.encloses(selection):
		return {"error": "Выберите прямоугольник внутри поля."}
	if not FIELD.encloses(Rect2i(target, selection.size)):
		return {"error": "Блок выходит за границу поля."}
	var result := level.duplicate(true)
	var occupied: Array[Rect2i] = []
	var placed: Array[Rect2i] = []
	for kind in KINDS:
		var items: Array = level.get(kind, [])
		for index in items.size():
			var item: Dictionary = items[index]
			var rect := footprint(kind, item)
			if copy or not selection.intersects(rect):
				occupied.append(rect)
			if not selection.intersects(rect):
				continue
			if not selection.encloses(rect):
				return {"error": "Выделите босса целиком."}
			var offset := rect.position - selection.position
			if flip_x:
				offset.x = selection.size.x - offset.x - rect.size.x
			if flip_y:
				offset.y = selection.size.y - offset.y - rect.size.y
			var pos := target + offset
			placed.append(Rect2i(pos, rect.size))
			var changed := item.duplicate(true)
			if kind == "boss_units":
				changed.anchor_x = pos.x
				changed.anchor_y = pos.y
			else:
				changed.x = pos.x
				changed.y = pos.y
			if copy:
				result[kind].append(changed)
			else:
				result[kind][index] = changed
	if placed.is_empty():
		return {"error": "В выделении нет объектов."}
	for rect in placed:
		for other in occupied:
			if rect.intersects(other):
				return {"error": "Место занято. Выберите другое."}
	return {"level": result}
