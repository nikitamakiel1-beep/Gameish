extends RefCounted
## Run-bound receiver modifications. Canonical hero identity and base weapon ID remain intact.
## These are fictional game balance parameters, not real equipment specifications.
const VARIANTS: Dictionary = {
	"adam": [
		{"id":"precision", "label":"PRECISION", "damage":1.20, "speed":1.14, "delay":1.25, "pierce":1},
		{"id":"rapid", "label":"RAPID", "damage":0.74, "speed":1.02, "delay":0.76},
		{"id":"twin", "label":"TWIN", "damage":0.53, "projectiles":2, "spread":0.13, "delay":1.08},
		{"id":"seeker", "label":"SEEKER", "damage":0.88, "homing":0.32, "delay":1.04}
	],
	"abel": [
		{"id":"prism", "label":"PRISM", "damage":0.51, "projectiles":2, "spread":0.13, "delay":1.05},
		{"id":"focus", "label":"FOCUS", "damage":1.24, "speed":1.13, "delay":1.24, "pierce":1},
		{"id":"choir", "label":"CHOIR", "damage":0.82, "homing":0.26, "delay":1.02},
		{"id":"pulse", "label":"PULSE", "damage":0.73, "delay":0.78}
	],
	"cain": [
		{"id":"siege", "label":"SIEGE", "damage":1.22, "explosion":24.0, "delay":1.33, "speed":0.90},
		{"id":"scatter", "label":"SCATTER", "damage":0.43, "projectiles":3, "spread":0.20, "explosion_scale":0.57, "delay":1.12},
		{"id":"impact", "label":"IMPACT", "damage":1.14, "speed":1.28, "explosion_scale":0.63, "delay":1.08},
		{"id":"repeater", "label":"REPEATER", "damage":0.67, "explosion_scale":0.78, "delay":0.75}
	],
	"seth": [
		{"id":"ricochet", "label":"RICOCHET", "damage":0.90, "bounces":1, "delay":1.05},
		{"id":"rail", "label":"RAIL", "damage":1.25, "speed":1.20, "delay":1.30, "pierce":1},
		{"id":"twin", "label":"TWIN", "damage":0.52, "projectiles":2, "spread":0.11, "delay":1.07},
		{"id":"pulse", "label":"PULSE", "damage":0.72, "delay":0.77}
	],
	"naamah": [
		{"id":"bloom", "label":"BLOOM", "damage":0.75, "projectiles":4, "spread":0.18, "delay":1.10},
		{"id":"needle", "label":"NEEDLE", "damage":1.47, "projectiles":2, "spread":0.08, "speed":1.15, "pierce":1, "delay":1.10},
		{"id":"seeker", "label":"SEEKER", "damage":0.92, "homing":0.29, "delay":1.05},
		{"id":"cloud", "label":"CLOUD", "damage":0.66, "projectiles":5, "spread":0.24, "speed":0.83, "delay":1.22}
	]
}

func roll(rng: RandomNumberGenerator, lineage: String, base: Dictionary) -> Dictionary:
	var profiles: Array = VARIANTS.get(lineage, VARIANTS["adam"])
	var profile: Dictionary = profiles[rng.randi_range(0, profiles.size() - 1)]
	return apply_profile(base, profile)

func apply_profile(base: Dictionary, profile: Dictionary) -> Dictionary:
	var result: Dictionary = base.duplicate(true)
	result["chassis_id"] = String(profile.get("id", "standard"))
	result["chassis_label"] = String(profile.get("label", "STANDARD"))
	result["name"] = "%s / %s" % [String(base.get("name", "WEAPON")), result["chassis_label"]]
	result["damage"] = clampf(float(base.get("damage", 1.0)) * float(profile.get("damage", 1.0)), 0.20, 2.5)
	result["speed"] = clampf(float(base.get("speed", 1.0)) * float(profile.get("speed", 1.0)), 0.50, 1.8)
	result["projectiles"] = clampi(int(profile.get("projectiles", base.get("projectiles", 1))), 1, 5)
	result["spread"] = clampf(float(profile.get("spread", base.get("spread", 0.0))), 0.0, 0.28)
	result["pierce"] = clampi(int(base.get("pierce", 0)) + int(profile.get("pierce", 0)), 0, 5)
	result["homing"] = clampf(float(profile.get("homing", base.get("homing", 0.0))), 0.0, 0.38)
	result["explosion"] = clampf(float(base.get("explosion", 0.0)) * float(profile.get("explosion_scale", 1.0)) + float(profile.get("explosion", 0.0)), 0.0, 120.0)
	result["chassis_delay"] = clampf(float(profile.get("delay", 1.0)), 0.70, 1.40)
	result["chassis_bounces"] = clampi(int(profile.get("bounces", 0)), 0, 1)
	return result
