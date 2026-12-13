extends SceneTree

const EXPECTED_RELEASE_ROOT: String = "res://scripts/edenfall_v8_release_runtime.gd"
const EXPECTED_FORGE: String = "res://scripts/v8/procedural_sprite_forge_art4.gd"
const EXPECTED_GENOME: String = "res://scripts/v8/enemy_genome_director_art4.gd"
const EXPECTED_WORLD: String = "res://scripts/v8/procedural_world_director_art4.gd"
const EXPECTED_REVISION: String = "0.6.4-authored-art4"

func _script_path(value: Variant) -> String:
	if value == null or not (value is Object):
		return ""
	var object: Object = value as Object
	if object == null:
		return ""
	var script: Script = object.get_script() as Script
	return script.resource_path if script != null else ""

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var errors: Array[String] = []
	var scene: PackedScene = load("res://main.tscn") as PackedScene
	if scene == null:
		errors.append("main.tscn failed to load")
		_finish(errors, {})
		return

	var instance: Node = scene.instantiate()
	root.add_child(instance)
	await process_frame

	var runtime_script: Script = instance.get_script() as Script
	var release_root_path: String = runtime_script.resource_path if runtime_script != null else ""
	if release_root_path != EXPECTED_RELEASE_ROOT:
		errors.append("Live root script mismatch: " + release_root_path)

	var forge: Variant = instance.get("sprite_forge")
	var genomes: Variant = instance.get("genome_director")
	var world: Variant = instance.get("world_director")
	var forge_path: String = _script_path(forge)
	var genome_path: String = _script_path(genomes)
	var world_path: String = _script_path(world)

	if forge_path != EXPECTED_FORGE:
		errors.append("Live sprite forge is not Art4: " + forge_path)
	if genome_path != EXPECTED_GENOME:
		errors.append("Live genome director is not Art4: " + genome_path)
	if world_path != EXPECTED_WORLD:
		errors.append("Live world director is not Art4: " + world_path)

	var forge_contract: Dictionary = {}
	if forge != null and forge.has_method("audit_contract"):
		forge_contract = forge.call("audit_contract")
		if String(forge_contract.get("art4_forge_version", "")) != EXPECTED_REVISION:
			errors.append("Live forge contract revision mismatch")
	else:
		errors.append("Live sprite forge audit contract unavailable")

	var genome_contract: Dictionary = {}
	if genomes != null and genomes.has_method("audit_contract"):
		genome_contract = genomes.call("audit_contract")
		if String(genome_contract.get("art4_genome_version", "")) != EXPECTED_REVISION:
			errors.append("Live genome contract revision mismatch")
	else:
		errors.append("Live genome audit contract unavailable")

	var world_contract: Dictionary = {}
	if world != null and world.has_method("audit_contract"):
		world_contract = world.call("audit_contract")
		if String(world_contract.get("art4_world_version", "")) != EXPECTED_REVISION:
			errors.append("Live world contract revision mismatch")
	else:
		errors.append("Live world audit contract unavailable")

	var runtime_contract: Dictionary = {}
	if instance.has_method("audit_release_binding_contract"):
		runtime_contract = instance.call("audit_release_binding_contract")
		if String(runtime_contract.get("product_revision", "")) != EXPECTED_REVISION:
			errors.append("Live release binding revision mismatch")
		if not bool(runtime_contract.get("parent_installs_art4", false)):
			errors.append("Release binding does not require parent Art4 installation")
	else:
		errors.append("Release binding contract unavailable on live instance")

	# Counter-check the contracts with actual generated output from the installed
	# objects. This prevents a set of true flags from passing while the live
	# component graph is wrong or non-functional.
	if forge != null and genomes != null and forge.has_method("build_player_sheet") and genomes.has_method("player_genome"):
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 440044
		var adam: Dictionary = genomes.call("player_genome", rng, "adam", 0)
		var sheet: Image = forge.call("build_player_sheet", adam)
		if sheet == null or sheet.is_empty():
			errors.append("Live Art4 forge could not generate canonical Adam sheet")
		elif sheet.get_width() < 48 or sheet.get_height() < 48:
			errors.append("Live Art4 player sheet is below the 48px actor ABI")
	else:
		errors.append("Live Art4 components cannot generate a player sheet")

	var combat_report: Dictionary = _test_combat_commitment(instance, errors)

	var report: Dictionary = {
		"revision": EXPECTED_REVISION,
		"inside_tree": instance.is_inside_tree(),
		"release_root": release_root_path,
		"sprite_forge": forge_path,
		"genome_director": genome_path,
		"world_director": world_path,
		"forge_contract": forge_contract,
		"genome_contract": genome_contract,
		"world_contract": world_contract,
		"release_binding": runtime_contract,
		"combat_commitment": combat_report,
		"errors": errors,
		"passed": errors.is_empty(),
	}
	instance.queue_free()
	_finish(errors, report)

# Drive the actual release root without advancing the main loop or writing saves.
func _test_combat_commitment(instance: Node, errors: Array[String]) -> Dictionary:
	instance.set_process(false)
	var old_player: Dictionary = instance.get("player")
	var old_enemies: Array = instance.get("enemies")
	var old_bullets: Array = instance.get("bullets")
	var old_grace: float = float(instance.get("room_grace"))
	var enemy: Dictionary = {
		"id": "outlaw_gunner",
		"pos": Vector2(100, 100),
		"v8_visual_genome": {"role": "ranged", "trait": "marksman"},
		"v8_trait_timer": 0.0,
		"windup": 0.4,
	}
	instance.set("player", {"pos": Vector2(200, 100)})
	instance.set("enemies", [enemy])
	instance.set("bullets", [])
	instance.set("room_grace", 0.0)
	instance.call("_update_entropy_trait_actions", 0.1)
	var no_overlap: bool = float(enemy.get("v8_trait_windup", 0.0)) == 0.0
	if not no_overlap:
		errors.append("Generated trait began while a normal attack was winding up")
	enemy["windup"] = 0.0
	enemy["visual_pending"] = true
	instance.call("_update_entropy_trait_actions", 0.1)
	var materialization_safe: bool = float(enemy.get("v8_trait_windup", 0.0)) == 0.0
	if not materialization_safe:
		errors.append("Generated trait began before visual materialization")
	enemy["visual_pending"] = false
	instance.set("room_grace", 0.3)
	instance.call("_update_entropy_trait_actions", 0.1)
	var grace_safe: bool = float(enemy.get("v8_trait_windup", 0.0)) == 0.0
	if not grace_safe:
		errors.append("Generated trait began during entry grace")
	instance.set("room_grace", 0.0)
	instance.call("_update_entropy_trait_actions", 0.1)
	var aim_locked: bool = float(enemy.get("v8_trait_windup", 0.0)) > 0.0 and Vector2(enemy.get("v8_trait_aim", Vector2.ZERO)).is_equal_approx(Vector2.RIGHT)
	if not aim_locked:
		errors.append("Generated trait did not lock aim at windup")
	instance.set("player", {"pos": Vector2(100, 200)})
	instance.call("_update_entropy_trait_actions", 0.6)
	var shots: Array = instance.get("bullets")
	var aimed_shot: bool = false
	if shots.size() == 1:
		var shot: Dictionary = shots[0]
		var velocity: Vector2 = Vector2(shot.get("vel", Vector2.ZERO))
		aimed_shot = velocity.x > 0.0 and absf(velocity.y) < 0.01 and String(shot.get("owner", "")) == "enemy"
	if not aimed_shot:
		errors.append("Marksman did not fire along its locked warning direction")
	var recovery: bool = float(enemy.get("cooldown", 0.0)) >= 0.25 and not enemy.has("v8_trait_aim")
	if not recovery:
		errors.append("Generated trait did not clear its commitment and enforce recovery")
	# Force a non-unit procedural mobility multiplier through the actual spawn
	# chain. The generated speed must survive the older status-effect baseline.
	var old_genome: Dictionary = instance.get("_next_enemy_genome")
	var director: RefCounted = instance.get("genome_director")
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = 19037
	var genome: Dictionary = director.call("generate", local_rng, "outlaw_gunner", "preadamic", "ranged", 0, 1.0, false, false)
	genome["speed_mult"] = 1.17
	instance.set("_next_enemy_genome", genome)
	instance.set("enemies", [])
	instance.call("spawn_enemy", "outlaw_gunner", Vector2(400, 300), 0)
	var spawned: Array = instance.get("enemies")
	var mobility_persisted: bool = false
	if spawned.size() == 1:
		var actor: Dictionary = spawned[0]
		mobility_persisted = is_equal_approx(float(actor.get("base_speed", -1.0)), float(actor.get("speed", -2.0))) and float(actor.get("speed", 0.0)) > 0.0
	if not mobility_persisted:
		errors.append("Generated mobility was not stored in the persistent speed baseline")
	instance.set("_next_enemy_genome", old_genome)
	instance.set("player", old_player)
	instance.set("enemies", old_enemies)
	instance.set("bullets", old_bullets)
	instance.set("room_grace", old_grace)
	return {
		"normal_attack_exclusion": no_overlap,
		"materialization_safe": materialization_safe,
		"entry_grace_safe": grace_safe,
		"aim_locked": aim_locked,
		"actual_projectile_direction": aimed_shot,
		"recovery": recovery,
		"procedural_mobility_persisted": mobility_persisted,
	}

func _finish(errors: Array[String], report: Dictionary) -> void:
	if report.is_empty():
		report = {"revision": EXPECTED_REVISION, "errors": errors, "passed": false}
	print("EDEN_FALL_V8_LIVE_BINDING_COUNTERAUDIT_REPORT=" + JSON.stringify(report))
	if errors.is_empty():
		print("EDEN_FALL_V8_LIVE_BINDING_COUNTERAUDIT=PASS")
		quit(0)
	else:
		for message: String in errors:
			push_error(message)
		quit(1)
