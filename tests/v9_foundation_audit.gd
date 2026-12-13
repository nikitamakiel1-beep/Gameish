extends SceneTree

const Geometry: Script = preload("res://scripts/v9/orthogonal_room_director.gd")
const Chassis: Script = preload("res://scripts/v9/weapon_chassis_director.gd")
const Director: Script = preload("res://scripts/v4/run_director.gd")

func _initialize() -> void:
	var geometry: RefCounted = Geometry.new()
	var chassis: RefCounted = Chassis.new()
	var director: RefCounted = Director.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 923711
	var arena: Rect2 = Rect2(18, 110, 1244, 552)
	var dirs: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	var seen: Dictionary = {}
	var failures: Array[String] = []
	var recipes: int = 0
	for mask in range(16):
		var neighbors: Array = []
		for i in range(4):
			if mask & (1 << i):
				neighbors.append(dirs[i])
		for sample in range(128):
			var recipe: Dictionary = geometry.call("make_recipe", rng, neighbors, "combat")
			var cuts: Array[Rect2] = []
			cuts.assign(geometry.call("cut_rects", recipe, arena))
			seen[recipe["shape"]] = true
			recipes += 1
			if not bool(geometry.call("point_clear", arena.get_center(), 15.0, arena, cuts)):
				failures.append("blocked center")
			for dir_variant in neighbors:
				var dir: Vector2i = dir_variant
				var door: Vector2 = geometry.call("doorway_center", arena, dir)
				var entry: Vector2 = door - Vector2(dir) * 17.0
				if not bool(geometry.call("at_door", entry, 15.0, arena, dir)):
					failures.append("door not recognized")
				if bool(geometry.call("at_door", entry + Vector2(dir).orthogonal() * 70.0, 15.0, arena, dir)):
					failures.append("edge teleport")
				for step in range(21):
					var p: Vector2 = entry.lerp(arena.get_center(), float(step) / 20.0)
					if not bool(geometry.call("point_clear", p, 15.0, arena, cuts)):
						failures.append("blocked door lane")
						break
			for cut in cuts:
				var p: Vector2 = geometry.call("nearest_clear", cut.get_center(), 15.0, arena, cuts)
				if not bool(geometry.call("point_clear", p, 15.0, arena, cuts)):
					failures.append("invalid projection")
	if seen.size() != 8:
		failures.append("missing room grammar family")
	var variants: int = 0
	for lineage in ["adam","abel","cain","seth","naamah"]:
		var base: Dictionary = director.call("weapon_for", lineage)
		var unique: Dictionary = {}
		for sample in range(100):
			var weapon: Dictionary = chassis.call("roll", rng, lineage, base)
			unique[weapon["chassis_id"]] = true
			if weapon["id"] != base["id"] or weapon["pattern"] != base["pattern"]:
				failures.append("canonical weapon changed")
			if float(weapon["damage"]) <= 0.0 or int(weapon["projectiles"]) > 5:
				failures.append("unsafe chassis range")
			if JSON.parse_string(JSON.stringify(weapon)) != weapon:
				# JSON may change numeric Variant types; compare semantic fields instead.
				var roundtrip: Dictionary = JSON.parse_string(JSON.stringify(weapon))
				if roundtrip.get("chassis_id") != weapon["chassis_id"] or roundtrip.get("name") != weapon["name"]:
					failures.append("chassis persistence")
		variants += unique.size()
		if unique.size() != 4:
			failures.append("missing chassis")
	if failures.is_empty():
		print("EDEN_V9_FOUNDATION=PASS recipes=%d shapes=%d chassis=%d" % [recipes, seen.size(), variants])
		quit(0)
	else:
		push_error("EDEN_V9_FOUNDATION=FAIL " + str(failures.slice(0, 15)))
		quit(1)
