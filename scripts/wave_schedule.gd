extends AcceptDialog

signal event_selected(index: int)

const Block = preload("res://scripts/level_block.gd")


# Report initial occupancy separately from possible contention on later turns.
# Never reorder the source array: its order matters to the combat resolver.
static func events(level: Dictionary) -> Array:
	var occupied := {}
	for kind in ["start_monsters", "boss_units", "obstacles"]:
		for item in level.get(kind, []):
			var rect := Block.footprint(kind, item).intersection(Block.FIELD)
			var reason := "Враг на старте"
			if kind == "boss_units":
				reason = "Босс на старте"
			elif kind == "obstacles":
				reason = "Стена" if item.get("type") == "wall" else "Препятствие"
			for y in range(rect.position.y, rect.end.y):
				for x in range(rect.position.x, rect.end.x):
					occupied[Vector2i(x, y)] = reason
	var waves: Array = level.get("scheduled_spawns", [])
	var result := []
	var totals := {}
	for i in waves.size():
		var spawn: Dictionary = waves[i]
		var cell := Vector2i(int(spawn.get("x", 0)), int(spawn.get("y", 0)))
		var turn := maxi(0, int(spawn.get("spawn_after_player_turns", 0)))
		var count := maxi(1, int(spawn.get("count", 1)))
		var slot := Vector3i(cell.x, cell.y, turn)
		totals[slot] = totals.get(slot, 0) + count
		result.append({"index": i, "turn": turn, "cell": cell, "count": count,
			"hp": maxi(1, int(spawn.get("hp", 1)))})
	result.sort_custom(func(a, b):
		if a.turn != b.turn:
			return a.turn < b.turn
		if a.cell != b.cell:
			return a.cell < b.cell
		return a.index < b.index
	)
	var previous := {}
	for event in result:
		var cell: Vector2i = event.cell
		var reasons: Array[String] = []
		if not Block.FIELD.has_point(cell):
			reasons.append("За границей поля")
		elif occupied.has(cell):
			reasons.append(occupied[cell])
		if totals[Vector3i(cell.x, cell.y, event.turn)] > 1:
			reasons.append("Очередь в одном ходу")
		elif previous.has(cell):
			reasons.append("Повтор после хода %d" % previous[cell])
		event.warning = " · ".join(reasons)
		previous[cell] = event.turn
	return result


func show_schedule(level: Dictionary) -> void:
	title = "Шкала волн"
	ok_button_text = "Закрыть"
	var body := VBoxContainer.new()
	add_child(body)
	for text_line in ["Ход 0 — старт. Занятая клетка задержит выход.", "Нажмите на строку, чтобы выбрать точку."]:
		var note := Label.new()
		note.text = text_line
		body.add_child(note)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(500, 540)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var last_turn := -1
	for event in events(level):
		if last_turn != event.turn:
			last_turn = event.turn
			var header := Label.new()
			header.text = "Ход %d" % last_turn
			header.add_theme_color_override("font_color", Color("81e0d7"))
			list.add_child(header)
		var row := Button.new()
		var cell: Vector2i = event.cell
		var column := String.chr(65 + cell.x) if Block.FIELD.has_point(cell) else "?"
		row.text = "%s%d   (%d, %d)     HP %d   × %d" % [column, cell.y + 1, cell.x, cell.y, event.hp, event.count]
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.custom_minimum_size.y = 48
		if not event.warning.is_empty():
			row.text += "\n! " + event.warning
			row.add_theme_color_override("font_color", Color("ffcc80"))
		row.pressed.connect(_select_event.bind(event.index))
		list.add_child(row)
	if last_turn < 0:
		var empty := Label.new()
		empty.text = "Добавьте точку инструментом «Портал / спавн»."
		list.add_child(empty)
	close_requested.connect(queue_free)
	confirmed.connect(queue_free)
	canceled.connect(queue_free)
	popup_centered()


func _select_event(index: int) -> void:
	event_selected.emit(index)
	queue_free()
