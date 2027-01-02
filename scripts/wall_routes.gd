extends RefCounted

# Distance to a column open to fire. A crate behind a permanent wall cannot clear.
# Search backwards because enemies may move down and sideways, never up.
static func routes(cfg: Dictionary, cols: int, rows: int, size := Vector2i.ONE) -> Dictionary:
	var walls := {}
	var front := {}
	for obs in cfg.get("obstacles", []):
		if obs is Dictionary and obs.get("type") == "wall":
			var x := int(obs.get("x", 0))
			front[x] = maxi(front.get(x, -1), int(obs.get("y", 0)))
	if front.is_empty():
		return {}
	for obs in cfg.get("obstacles", []):
		if obs is Dictionary:
			var pos := Vector2i(int(obs.get("x", 0)), int(obs.get("y", 0)))
			if pos.y <= front.get(pos.x, -1):
				walls[pos] = true
	var valid := {}
	var distance := {}
	var queue: Array[Vector2i] = []
	for y in range(rows - size.y + 1):
		for x in range(cols - size.x + 1):
			var pos := Vector2i(x, y)
			var rect := Rect2i(pos, size)
			var covered := {}
			var fits := true
			for wall in walls:
				if rect.has_point(wall):
					fits = false
					break
				if wall.y >= rect.end.y and wall.x >= x and wall.x < rect.end.x:
					covered[wall.x] = true
			if fits:
				valid[pos] = true
				if covered.size() < size.x:
					distance[pos] = 0
					queue.append(pos)
	while not queue.is_empty():
		var cell := queue.pop_front() as Vector2i
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
			var next: Vector2i = cell + offset
			if valid.has(next) and not distance.has(next):
				distance[next] = distance[cell] + 1
				queue.append(next)
	return distance


static func validate(cfg: Dictionary, cols: int, rows: int) -> String:
	var obstacles: Array = cfg.get("obstacles", [])
	if not obstacles.any(func(o): return o is Dictionary and o.get("type") == "wall"):
		return ""
	var paths := routes(cfg, cols, rows)
	for obs in obstacles:
		if obs is Dictionary and obs.get("spawn_on_destroy") is Dictionary:
			var cell := Vector2i(int(obs.get("x", 0)), int(obs.get("y", 0)))
			if paths.get(cell, -1) != 0:
				return "Стена закрывает яйцо %s" % cell
	for group in ["start_monsters", "scheduled_spawns"]:
		for unit in cfg.get(group, []):
			if unit is Dictionary:
				var cell := Vector2i(int(unit.get("x", 0)), int(unit.get("y", 0)))
				if not paths.has(cell):
					return "Стена блокирует врага %s" % cell
	for boss in cfg.get("boss_units", []):
		if boss is Dictionary:
			var anchor := Vector2i(int(boss.get("anchor_x", 0)), int(boss.get("anchor_y", 0)))
			var size := Vector2i(maxi(1, int(boss.get("width", 1))), maxi(1, int(boss.get("height", 1))))
			if not routes(cfg, cols, rows, size).has(anchor):
				return "Стена блокирует босса %s" % anchor
	return ""
