extends RefCounted
## Orthogonal room grammar. All stored coordinates are normalized JSON numbers.
## The cardinal door apertures and central circulation lane are invariants.
const SHAPES: Array[String] = ["hall", "compact", "gallery", "elbow", "tee", "cross", "horseshoe", "double_wing"]
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

func make_recipe(rng: RandomNumberGenerator, neighbors: Array, kind: String) -> Dictionary:
	var allowed: Array[String] = ["hall", "elbow", "tee", "cross"]
	var closed: Array[Vector2i] = []
	for direction in DIRECTIONS:
		if not neighbors.has(direction):
			closed.append(direction)
	if not closed.is_empty():
		allowed.append_array(["compact", "gallery", "horseshoe"])
	var vertical_closed: bool = not neighbors.has(Vector2i.UP) and not neighbors.has(Vector2i.DOWN)
	var horizontal_closed: bool = not neighbors.has(Vector2i.LEFT) and not neighbors.has(Vector2i.RIGHT)
	if vertical_closed or horizontal_closed:
		allowed.append("double_wing")
	if kind in ["start", "shop", "sanctuary", "treasure", "boss"]:
		allowed = ["hall"]
	var shape: String = allowed[rng.randi_range(0, allowed.size() - 1)]
	var cuts: Array = []
	var w: float = rng.randf_range(0.20, 0.32)
	var h: float = rng.randf_range(0.22, 0.34)
	var corner: int = rng.randi_range(0, 3)
	match shape:
		"elbow":
			cuts.append(_corner(corner, w + 0.04, h + 0.08))
		"tee":
			cuts.append(_corner(corner, w, h))
			cuts.append(_corner((corner + 1) % 4, w, h))
		"cross":
			for i in range(4):
				cuts.append(_corner(i, w, h))
		"compact":
			var side: Vector2i = closed[rng.randi_range(0, closed.size() - 1)]
			cuts.append(_edge(side, 0.0, 1.0, rng.randf_range(0.12, 0.20)))
		"gallery":
			var side: Vector2i = closed[rng.randi_range(0, closed.size() - 1)]
			cuts.append(_edge(side, 0.0, 1.0, rng.randf_range(0.24, 0.30)))
			if closed.has(-side):
				cuts.append(_edge(-side, 0.0, 1.0, rng.randf_range(0.08, 0.12)))
		"horseshoe":
			var side: Vector2i = closed[rng.randi_range(0, closed.size() - 1)]
			cuts.append(_edge(side, 0.36, 0.28, 0.34))
		"double_wing":
			var side: Vector2i = Vector2i.UP if vertical_closed else Vector2i.LEFT
			if vertical_closed and horizontal_closed and rng.randf() < 0.5:
				side = Vector2i.LEFT
			cuts.append(_edge(side, 0.35, 0.30, 0.29))
			cuts.append(_edge(-side, 0.35, 0.30, 0.29))
		_:
			pass
	return {"version":1, "shape":shape, "cuts":cuts}

func _corner(index: int, w: float, h: float) -> Array:
	match index:
		0: return [0.0, 0.0, w, h]
		1: return [1.0 - w, 0.0, w, h]
		2: return [1.0 - w, 1.0 - h, w, h]
		_: return [0.0, 1.0 - h, w, h]

func _edge(side: Vector2i, offset: float, span: float, depth: float) -> Array:
	match side:
		Vector2i.UP: return [offset, 0.0, span, depth]
		Vector2i.DOWN: return [offset, 1.0 - depth, span, depth]
		Vector2i.LEFT: return [0.0, offset, depth, span]
		_: return [1.0 - depth, offset, depth, span]

func cut_rects(recipe: Dictionary, arena: Rect2) -> Array[Rect2]:
	var result: Array[Rect2] = []
	# Extremely small viewports fall back to a safe rectangle.
	if arena.size.x < 360.0 or arena.size.y < 300.0:
		return result
	for item_variant in Array(recipe.get("cuts", [])):
		if not item_variant is Array:
			continue
		var item: Array = item_variant
		if item.size() != 4:
			continue
		var uv: Vector2 = Vector2(float(item[0]), float(item[1]))
		var size: Vector2 = Vector2(float(item[2]), float(item[3]))
		if not uv.is_finite() or not size.is_finite() or size.x <= 0.0 or size.y <= 0.0:
			continue
		var normalized: Rect2 = Rect2(uv, size).intersection(Rect2(Vector2.ZERO, Vector2.ONE))
		if normalized.has_area():
			result.append(Rect2(arena.position + normalized.position * arena.size, normalized.size * arena.size))
	return result

func point_clear(point: Vector2, radius: float, arena: Rect2, cuts: Array[Rect2]) -> bool:
	var inner: Rect2 = arena.grow(-radius)
	if point.x < inner.position.x - 0.01 or point.x > inner.end.x + 0.01 or point.y < inner.position.y - 0.01 or point.y > inner.end.y + 0.01:
		return false
	for cut in cuts:
		if cut.grow(radius).has_point(point):
			return false
	return true

func nearest_clear(point: Vector2, radius: float, arena: Rect2, cuts: Array[Rect2]) -> Vector2:
	var inner: Rect2 = arena.grow(-radius)
	var clamped: Vector2 = Vector2(clampf(point.x, inner.position.x, inner.end.x), clampf(point.y, inner.position.y, inner.end.y))
	if point_clear(clamped, radius, arena, cuts):
		return clamped
	var xs: Array[float] = [clamped.x, inner.position.x, inner.end.x, arena.get_center().x]
	var ys: Array[float] = [clamped.y, inner.position.y, inner.end.y, arena.get_center().y]
	for cut in cuts:
		xs.append(cut.position.x - radius - 1.0)
		xs.append(cut.end.x + radius + 1.0)
		ys.append(cut.position.y - radius - 1.0)
		ys.append(cut.end.y + radius + 1.0)
	var best: Vector2 = arena.get_center()
	var distance: float = INF
	for x in xs:
		for y in ys:
			var candidate: Vector2 = Vector2(x, y)
			if point_clear(candidate, radius, arena, cuts) and candidate.distance_squared_to(point) < distance:
				distance = candidate.distance_squared_to(point)
				best = candidate
	return best

func doorway_center(arena: Rect2, direction: Vector2i) -> Vector2:
	return arena.get_center() + Vector2(direction) * arena.size * 0.5

func doorway_offset(point: Vector2, arena: Rect2, direction: Vector2i) -> float:
	var tangent: Vector2 = Vector2(direction).orthogonal()
	return (point - doorway_center(arena, direction)).dot(tangent)

func at_door(point: Vector2, radius: float, arena: Rect2, direction: Vector2i, half_width: float = 43.0) -> bool:
	var center: Vector2 = doorway_center(arena, direction)
	var inward: float = (center - point).dot(Vector2(direction))
	return inward <= radius + 3.0 and inward >= -3.0 and absf(doorway_offset(point, arena, direction)) <= maxf(2.0, half_width - radius)
