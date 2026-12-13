extends "res://scripts/edenfall_v8_animation_runtime.gd"

const V8_RELEASE_VERSION: String = "0.6.2-entropy"
const AUTHORED_ART_REVISION: String = "0.6.4-art4"
const PRODUCT_REVISION: String = "0.6.4-authored-art4"
const ART4_SPRITE_FORGE_PATH: String = "res://scripts/v8/procedural_sprite_forge_art4.gd"
const ART4_GENOME_DIRECTOR_PATH: String = "res://scripts/v8/enemy_genome_director_art4.gd"
const ART4_WORLD_DIRECTOR_PATH: String = "res://scripts/v8/procedural_world_director_art4.gd"

# The parent animation runtime owns Art4 component installation in _ready().
# Keeping a second Art3 pre-install here made the release root internally
# contradictory and allowed diagnostics to report an obsolete art stack.

func audit_release_binding_contract() -> Dictionary:
	return {
		"product_revision": PRODUCT_REVISION,
		"authored_art_revision": AUTHORED_ART_REVISION,
		"release_root": true,
		"sprite_forge_path": ART4_SPRITE_FORGE_PATH,
		"genome_director_path": ART4_GENOME_DIRECTOR_PATH,
		"world_director_path": ART4_WORLD_DIRECTOR_PATH,
		"parent_installs_art4": true,
		"legacy_art3_preinstall": false,
	}

func restore_suspended_run() -> void:
	super.restore_suspended_run()
	# Older V8 suspend files may contain randomized protagonist geometry. Never
	# allow persistence to override the canonical lineage identity contract.
	if not player.is_empty():
		player["v8_visual_genome"] = genome_director.call(
			"player_genome",
			entropy.call("fork", "canonical_restore"),
			String(player.get("id", "adam")),
			biome_index
		)
		_player_entropy_texture()

func spawn_enemy(id: String, position: Vector2, variant: int = 0) -> void:
	super.spawn_enemy(id, position, variant)
	if enemies.is_empty():
		return
	var index: int = enemies.size() - 1
	var enemy: Dictionary = enemies[index]
	if bool(enemy.get("boss", false)):
		enemies[index] = enemy
		return
	var local_rng: RandomNumberGenerator = entropy.call("fork", "trait_timer:" + String(enemy.get("visual_key", id)))
	enemy["v8_trait_timer"] = local_rng.randf_range(2.6, 5.5)
	enemy["v8_trait_windup"] = 0.0
	enemy["v8_trait_windup_max"] = 0.0
	enemy["v8_burst_time"] = 0.0
	enemy["v8_burst_dir"] = Vector2.ZERO
	enemies[index] = enemy

func update_enemies(delta: float) -> void:
	super.update_enemies(delta)
	_update_entropy_trait_actions(delta)

func update_enemy_style(enemy: Dictionary, direction: Vector2, distance: float, delta: float) -> Vector2:
	# Let the inherited materialization layer finish its countdown first.
	if bool(enemy.get("visual_pending", false)) or float(enemy.get("activation_delay", 0.0)) > 0.0:
		return super.update_enemy_style(enemy, direction, distance, delta)
	# A single actor cannot charge up a legacy shot while committing to a
	# generated attack or authored special. The warning is a real commitment.
	if float(enemy.get("v8_trait_windup", 0.0)) > 0.0 or float(enemy.get("special_windup", 0.0)) > 0.0:
		return Vector2.ZERO
	var burst: float = maxf(0.0, float(enemy.get("v8_burst_time", 0.0)) - delta)
	if float(enemy.get("v8_burst_time", 0.0)) > 0.0:
		enemy["v8_burst_time"] = burst
		var burst_dir: Vector2 = Vector2(enemy.get("v8_burst_dir", direction)).normalized()
		if burst_dir.length_squared() > 0.01:
			return burst_dir * float(enemy.get("speed", 80.0)) * 2.35
	return super.update_enemy_style(enemy, direction, distance, delta)

func update_boss(enemy: Dictionary, direction: Vector2, distance: float, delta: float) -> Vector2:
	if not bool(enemy.get("visual_pending", false)) and float(enemy.get("boss_windup", 0.0)) <= 0.0 and float(enemy.get("cooldown", 0.0)) <= 0.0:
		var cycle: int = int(enemy.get("v8_boss_roll_cycle", 0))
		var local_rng: RandomNumberGenerator = entropy.call(
			"fork",
			"boss_pattern:%s:%d" % [String(enemy.get("visual_key", enemy.get("id", "boss"))), cycle]
		)
		enemy["boss_pattern_index"] = local_rng.randi_range(0, 2)
		enemy["v8_boss_roll_cycle"] = cycle + 1
	return super.update_boss(enemy, direction, distance, delta)

func _update_entropy_trait_actions(delta: float) -> void:
	if player.is_empty() or room_grace > 0.0:
		return
	for index: int in range(enemies.size()):
		if index >= enemies.size():
			break
		var enemy: Dictionary = enemies[index]
		if bool(enemy.get("boss", false)) or bool(enemy.get("visual_pending", false)) or float(enemy.get("activation_delay", 0.0)) > 0.0:
			continue
		var genome: Dictionary = enemy.get("v8_visual_genome", {})
		if genome.is_empty():
			continue
		var windup: float = float(enemy.get("v8_trait_windup", 0.0))
		if windup > 0.0:
			windup = maxf(0.0, windup - delta)
			enemy["v8_trait_windup"] = windup
			enemy["attack"] = maxf(float(enemy.get("attack", 0.0)), windup)
			enemies[index] = enemy
			if windup <= 0.0:
				_release_entropy_trait_action(index)
			continue
		var timer: float = float(enemy.get("v8_trait_timer", 3.6)) - delta
		enemy["v8_trait_timer"] = timer
		if timer <= 0.0 and not _trait_attack_busy(enemy):
			var role: String = String(genome.get("role", enemy.get("style", "melee")))
			var windup_duration: float = _trait_windup_for_role(role)
			enemy["v8_trait_windup"] = windup_duration
			enemy["v8_trait_windup_max"] = windup_duration
			var aim: Vector2 = (Vector2(player["pos"]) - Vector2(enemy["pos"])).normalized()
			enemy["v8_trait_aim"] = aim if aim.length_squared() > 0.001 else Vector2.DOWN
			enemy["attack"] = windup_duration
			_play_trait_warning(role)
		enemies[index] = enemy

func _trait_attack_busy(enemy: Dictionary) -> bool:
	return float(enemy.get("windup", 0.0)) > 0.0 or float(enemy.get("charge_time", 0.0)) > 0.0 or float(enemy.get("special_windup", 0.0)) > 0.0 or float(enemy.get("v8_burst_time", 0.0)) > 0.0

func _trait_locked_direction(enemy: Dictionary, fallback: Vector2) -> Vector2:
	var direction: Vector2 = Vector2(enemy.get("v8_trait_aim", fallback)).normalized()
	return direction if direction.length_squared() > 0.001 else Vector2.DOWN

func _trait_has_directional_warning(trait: String) -> bool:
	return trait in ["burst", "marksman", "suppression", "scatter", "seeker", "dashshot", "ram", "juggernaut", "shockwave", "breach", "ripper", "stalker", "leaper", "bloodrush"]

func _trait_windup_for_role(role: String) -> float:
	match role:
		"charger": return 0.64
		"caster", "radial": return 0.70
		"ranged": return 0.52
		"skirmisher", "orbiter": return 0.46
		_: return 0.42

func _play_trait_warning(role: String) -> void:
	var warning: String = "warning_melee"
	if role == "ranged":
		warning = "warning_aimed"
	elif role in ["caster", "radial", "orbiter"]:
		warning = "warning_radial"
	play_sfx(warning, -9.0, 95)

func _release_entropy_trait_action(index: int) -> void:
	if index < 0 or index >= enemies.size() or player.is_empty():
		return
	var enemy: Dictionary = enemies[index]
	var genome: Dictionary = enemy.get("v8_visual_genome", {})
	var behavior_trait: String = String(genome.get("trait", ""))
	var role: String = String(genome.get("role", enemy.get("style", "melee")))
	var origin: Vector2 = Vector2(enemy["pos"])
	var target: Vector2 = _trait_locked_direction(enemy, Vector2(player["pos"]) - origin)
	match behavior_trait:
		"burst":
			for angle_variant: float in [-0.12, 0.0, 0.12]:
				enemy_shoot(origin, target.rotated(angle_variant), 380.0 * float(genome.get("projectile_speed_mult", 1.0)), 1.0)
		"marksman":
			enemy_shoot(origin, target, 520.0 * float(genome.get("projectile_speed_mult", 1.0)), 1.2)
		"suppression":
			for angle_variant: float in [-0.42, -0.21, 0.0, 0.21, 0.42]:
				enemy_shoot(origin, target.rotated(angle_variant), 305.0, 0.85)
		"scatter":
			for angle_variant: float in [-0.54, -0.36, -0.18, 0.0, 0.18, 0.36, 0.54]:
				enemy_shoot(origin, target.rotated(angle_variant), 280.0, 0.75)
		"ritual", "nova", "ring":
			var count: int = 8 if behavior_trait != "nova" else 12
			var phase: float = float(genome.get("phase_offset", 0.0)) + visual_clock * 0.11
			for shot: int in range(count):
				enemy_shoot(origin, Vector2.RIGHT.rotated(TAU * float(shot) / float(count) + phase), 275.0, 0.9)
		"seeker":
			for angle_variant: float in [-0.22, 0.0, 0.22]:
				enemy_shoot(origin, target.rotated(angle_variant), 340.0, 0.9)
		"zone", "minefield":
			for shot: int in range(6):
				enemy_shoot(origin, Vector2.RIGHT.rotated(TAU * float(shot) / 6.0), 205.0, 0.8)
		"summoner":
			if enemies.size() < 9:
				var pool: Array = enemy_pool_for_biome()
				var summon_id: String = String(entropy.call("pick", pool, "feral_scavenger"))
				var side_rng: RandomNumberGenerator = entropy.call("fork", "summon:" + String(enemy.get("visual_key", "")))
				var angle: float = side_rng.randf_range(0.0, TAU)
				spawn_enemy(summon_id, _resolve_position_against_obstacles(origin + Vector2.RIGHT.rotated(angle) * 82.0, 20.0), _enemy_uid_counter)
		"flanker", "feint", "blink", "dashshot":
			var side: float = -1.0 if bool(entropy.call("chance", 0.5)) else 1.0
			enemy["v8_burst_dir"] = target.rotated(side * 0.82)
			enemy["v8_burst_time"] = 0.24
			if behavior_trait == "dashshot":
				enemy_shoot(origin, target, 390.0, 0.9)
		"ram", "juggernaut", "shockwave", "breach":
			enemy["v8_burst_dir"] = target
			enemy["v8_burst_time"] = 0.30 if behavior_trait != "juggernaut" else 0.38
			if behavior_trait == "shockwave":
				for shot: int in range(6):
					enemy_shoot(origin, Vector2.RIGHT.rotated(TAU * float(shot) / 6.0), 190.0, 0.75)
		"orbit", "satellite", "spiral", "harrier":
			var count: int = 6 if behavior_trait != "spiral" else 9
			for shot: int in range(count):
				enemy_shoot(origin, Vector2.RIGHT.rotated(TAU * float(shot) / float(count) + visual_clock * 0.24), 250.0, 0.8)
		"ripper", "stalker", "leaper", "bloodrush":
			enemy["v8_burst_dir"] = target
			enemy["v8_burst_time"] = 0.20 if behavior_trait != "bloodrush" else 0.32
		_:
			if role in ["ranged", "caster", "radial", "orbiter"]:
				enemy_shoot(origin, target, 320.0, 0.85)
	var reset_rng: RandomNumberGenerator = entropy.call("fork", "trait_reset:" + String(enemy.get("visual_key", enemy.get("id", "enemy"))))
	enemy["v8_trait_timer"] = reset_rng.randf_range(3.0, 6.2)
	enemy["v8_trait_windup"] = 0.0
	enemy.erase("v8_trait_aim")
	enemy["cooldown"] = maxf(0.25, float(enemy.get("cooldown", 0.0)))
	enemy["attack"] = 0.22
	if index < enemies.size():
		enemies[index] = enemy

func draw_enemies() -> void:
	super.draw_enemies()
	var strong: bool = bool(settings.get("strong_telegraphs", true))
	for enemy_variant in enemies:
		var enemy: Dictionary = enemy_variant
		if bool(enemy.get("boss", false)):
			continue
		var windup: float = float(enemy.get("v8_trait_windup", 0.0))
		if windup <= 0.0:
			continue
		var maximum: float = maxf(windup, float(enemy.get("v8_trait_windup_max", windup)))
		var progress: float = clampf(1.0 - windup / maxf(0.001, maximum), 0.0, 1.0)
		var pos: Vector2 = Vector2(enemy["pos"])
		var radius: float = float(enemy.get("radius", 18.0)) + 20.0
		var color: Color = Color(1.0, 0.49, 0.22, 0.90 if strong else 0.58)
		draw_arc(pos, radius, -PI * 0.5, -PI * 0.5 + TAU * progress, 28, color, 4.0 if strong else 2.0)
		var genome: Dictionary = enemy.get("v8_visual_genome", {})
		var trait: String = String(genome.get("trait", ""))
		if _trait_has_directional_warning(trait):
			var aim: Vector2 = _trait_locked_direction(enemy, Vector2.DOWN)
			var start: Vector2 = pos + aim * radius
			var finish: Vector2 = pos + aim * (radius + 86.0)
			var warning: Color = Color(color, (0.50 + progress * 0.40) if strong else 0.38)
			draw_line(start, finish, warning, 3.0 if strong else 2.0)
			draw_line(finish, finish - aim.rotated(0.45) * 11.0, warning, 2.0)
			draw_line(finish, finish - aim.rotated(-0.45) * 11.0, warning, 2.0)

func get_v6_diagnostics() -> Dictionary:
	var report: Dictionary = super.get_v6_diagnostics()
	report["v8_release_version"] = V8_RELEASE_VERSION
	report["authored_art_revision"] = AUTHORED_ART_REVISION
	report["product_revision"] = PRODUCT_REVISION
	report["generation_mode"] = "stochastic_condition_driven"
	report["fixed_seed_replay"] = false
	report["premium_sprite_forge"] = true
	report["chunky_roguelike_sprite_forge"] = true
	report["art4_sprite_forge"] = true
	report["art4_genome_director"] = true
	report["art4_world_director"] = true
	report["hero_identity_locked"] = true
	report["curated_enemy_module_families"] = true
	report["quiet_biome_visual_hierarchy"] = true
	report["stochastic_guardian_pattern_order"] = true
	report["generated_trait_combat_actions"] = true
	return report

func audit_godmode_contract() -> Dictionary:
	var report: Dictionary = super.audit_godmode_contract()
	report["version"] = V8_RELEASE_VERSION
	report["authored_art_revision"] = AUTHORED_ART_REVISION
	report["product_revision"] = PRODUCT_REVISION
	report["deterministic_floor_graph"] = false
	report["deterministic_special_rooms"] = false
	report["fixed_seed_replay"] = false
	report["entropy_floor_graph"] = true
	report["entropy_special_rooms"] = true
	report["active_run_recipe_persistence"] = true
	report["stochastic_guardian_pattern_order"] = true
	report["hero_identity_locked"] = true
	report["release_art4_binding"] = true
	return report

func audit_entropy_contract() -> Dictionary:
	var report: Dictionary = super.audit_entropy_contract()
	report["version"] = V8_RELEASE_VERSION
	report["authored_art_revision"] = AUTHORED_ART_REVISION
	report["product_revision"] = PRODUCT_REVISION
	report["release_root"] = true
	report["premium_sprite_forge"] = true
	report["chunky_roguelike_sprite_forge"] = true
	report["art4_sprite_forge"] = true
	report["art4_genome_director"] = true
	report["art4_world_director"] = true
	report["hero_identity_locked"] = true
	report["curated_enemy_module_families"] = true
	report["quiet_biome_visual_hierarchy"] = true
	report["stochastic_guardian_pattern_order"] = true
	report["generated_trait_combat_actions"] = true
	report["trait_windups"] = true
	report["release_art4_binding"] = true
	return report

func audit_masterpiece_contract() -> Dictionary:
	var report: Dictionary = super.audit_masterpiece_contract()
	report["version"] = V8_RELEASE_VERSION
	report["authored_art_revision"] = AUTHORED_ART_REVISION
	report["product_revision"] = PRODUCT_REVISION
	report["release_root"] = true
	report["premium_sprite_forge"] = true
	report["chunky_roguelike_sprite_forge"] = true
	report["art4_sprite_forge"] = true
	report["art4_genome_director"] = true
	report["art4_world_director"] = true
	report["hero_identity_locked"] = true
	report["curated_enemy_module_families"] = true
	report["quiet_biome_visual_hierarchy"] = true
	report["generated_trait_combat_actions"] = true
	report["release_art4_binding"] = true
	return report


# V9 experimental foundation: additive to the Art4 release root.
const V9_GEOMETRY_SCRIPT: Script = preload("res://scripts/v9/orthogonal_room_director.gd")
const V9_CHASSIS_SCRIPT: Script = preload("res://scripts/v9/weapon_chassis_director.gd")
var _v9_geometry: RefCounted = V9_GEOMETRY_SCRIPT.new()
var _v9_chassis: RefCounted = V9_CHASSIS_SCRIPT.new()
var _v9_cuts: Array[Rect2] = []
var _v9_transition_lock: float = 0.0

func _ensure_world_recipe(room: Dictionary) -> Dictionary:
	var recipe: Dictionary = super._ensure_world_recipe(room)
	if not recipe.has("v9_geometry"):
		var local_rng: RandomNumberGenerator = entropy.call("fork", "v9_geometry:" + _coord_key(current_room))
		recipe["v9_geometry"] = _v9_geometry.call("make_recipe", local_rng, Array(room.get("neighbors", [])), String(room.get("kind", "combat")))
		room["v8_world_recipe"] = recipe
		room_graph[current_room] = room
	return recipe

func _rebuild_room_obstacles() -> void:
	_v9_cuts.clear()
	super._rebuild_room_obstacles()
	if not room_graph.has(current_room):
		return
	var room: Dictionary = room_graph[current_room]
	var recipe: Dictionary = _ensure_world_recipe(room)
	var arena: Rect2 = arena_rect()
	_v9_cuts.assign(_v9_geometry.call("cut_rects", Dictionary(recipe.get("v9_geometry", {})), arena))
	# Keep cover out of the solid silhouette and away from its walkable edge.
	for index in range(room_obstacles.size() - 1, -1, -1):
		var cover: Rect2 = Rect2(room_obstacles[index]["rect"])
		for cut in _v9_cuts:
			if cut.grow(PLAYER_RADIUS * 2.0 + 8.0).intersects(cover):
				room_obstacles.remove_at(index)
				break
	# These exact rectangles participate in existing actor sweep, dash and projectile collision.
	for cut in _v9_cuts:
		room_obstacles.append({"rect":cut, "kind":"v9_wall", "variant":0})

func _resolve_position_against_obstacles(position: Vector2, radius: float) -> Vector2:
	if _v9_cuts.is_empty():
		return super._resolve_position_against_obstacles(position, radius)
	var arena: Rect2 = arena_rect()
	var candidate: Vector2 = _v9_geometry.call("nearest_clear", position, radius, arena, _v9_cuts)
	var resolved: Vector2 = super._resolve_position_against_obstacles(candidate, radius)
	if not bool(_v9_geometry.call("point_clear", resolved, radius, arena, _v9_cuts)):
		resolved = _v9_geometry.call("nearest_clear", resolved, radius, arena, _v9_cuts)
	return resolved

func random_arena_position(margin: float) -> Vector2:
	var candidate: Vector2 = super.random_arena_position(margin)
	if _v9_cuts.is_empty():
		return candidate
	return _v9_geometry.call("nearest_clear", candidate, margin, arena_rect(), _v9_cuts)

func enter_room(coord: Vector2i, movement_direction: Vector2i) -> void:
	var offset: float = 0.0
	if movement_direction != Vector2i.ZERO and not player.is_empty():
		offset = float(_v9_geometry.call("doorway_offset", Vector2(player["pos"]), arena_rect(), movement_direction))
	_v9_cuts.clear()
	super.enter_room(coord, movement_direction)
	if player.is_empty() or not room_graph.has(current_room):
		return
	# Incoming and outgoing tangents use the same travel direction: no mirrored arrival.
	if movement_direction != Vector2i.ZERO:
		var tangent: Vector2 = Vector2(movement_direction).orthogonal()
		var spawn: Vector2 = Vector2(player["pos"]) + tangent * clampf(offset, -18.0, 18.0)
		player["pos"] = _resolve_position_against_obstacles(spawn, PLAYER_RADIUS)
		_v9_transition_lock = 0.18
	for index in range(pickups.size()):
		var pickup: Dictionary = pickups[index]
		if pickup.has("pos"):
			pickup["pos"] = _resolve_position_against_obstacles(Vector2(pickup["pos"]), 10.0)
			pickups[index] = pickup
	save_suspended_run()

func check_room_transition() -> void:
	if _v9_transition_lock > 0.0 or state != "run" or choice_open or player.is_empty() or not room_graph.has(current_room):
		return
	var room: Dictionary = room_graph[current_room]
	if not bool(room.get("cleared", false)):
		return
	var arena: Rect2 = arena_rect()
	var point: Vector2 = Vector2(player["pos"])
	for direction_variant in Array(room.get("neighbors", [])):
		var direction: Vector2i = Vector2i(direction_variant)
		if not room_graph.has(current_room + direction):
			continue
		if bool(_v9_geometry.call("at_door", point, PLAYER_RADIUS, arena, direction)):
			super.check_room_transition()
			return

func _process(delta: float) -> void:
	_v9_transition_lock = maxf(0.0, _v9_transition_lock - delta)
	super._process(delta)

func draw_arena() -> void:
	super.draw_arena()
	# Paint inaccessible void AFTER every inherited floor, decoration and cover pass.
	# Doors, actors and effects are still drawn by the existing draw_run pipeline.
	for cut in _v9_cuts:
		draw_rect(cut, Color8(8, 13, 16))
		draw_rect(cut, Color8(34, 50, 54), false, 3.0)
		if cut.size.x > 20.0 and cut.size.y > 20.0:
			draw_rect(cut.grow(-5.0), Color8(15, 23, 27), false, 1.0)

func start_new_run(lineage_index: int, seed_override: int = 0) -> void:
	_v9_cuts.clear()
	_v9_transition_lock = 0.0
	super.start_new_run(lineage_index, seed_override)
	if _restoring_entropy or player.is_empty():
		return
	var base: Dictionary = player.get("weapon", director.weapon_for(String(player["id"])))
	if not base.has("chassis_id"):
		var local_rng: RandomNumberGenerator = entropy.call("fork", "v9_weapon_chassis")
		player["weapon"] = _v9_chassis.call("roll", local_rng, String(player["id"]), base)
		save_suspended_run()

func fire_player_weapon() -> void:
	super.fire_player_weapon()
	if player.is_empty():
		return
	var weapon: Dictionary = player.get("weapon", {})
	fire_timer *= clampf(float(weapon.get("chassis_delay", 1.0)), 0.70, 1.40)

func _spawn_rc6_projectile(direction: Vector2, damage: float, weapon: Dictionary, critical: bool, rank: int, refracted: bool) -> void:
	var before: int = bullets.size()
	super._spawn_rc6_projectile(direction, damage, weapon, critical, rank, refracted)
	if bullets.size() <= before:
		return
	var bullet: Dictionary = bullets[bullets.size() - 1]
	bullet["bounces"] = mini(4, int(bullet.get("bounces", 0)) + int(weapon.get("chassis_bounces", 0)))
	bullets[bullets.size() - 1] = bullet
