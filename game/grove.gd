extends RefCounted
## A playable clearing in front of the old cloister, facing north (-Z).
const Guardian := preload("res://game/grove_guardian.gd")
const Ruins := preload("res://game/grove_ruins.gd")
const Meadow := preload("res://game/grove_meadow.gd")
const OFFSET := Vector3(0, 30, 49)
const FOCUS := Vector3(-3.12, 0, -13.32)
const START := Vector3(6, 0, 1)
const SIZE := 17.7
const MAX_ZOOM := 1.60
const EDGE := 36.0
const NORTH := -3.0
const SOUTH := 15.0
const APPROACH := 90.0


static func build(parent: Node3D, quality: int) -> void:
	var root := Node3D.new()
	root.name = "LostGuardian"
	parent.add_child(root)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("4b6a60")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a1bacb")
	env.ambient_light_energy = 0.47
	env.fog_enabled = true
	env.fog_light_color = Color("4c6b68")
	env.fog_light_energy = 0.58
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 46.0
	env.fog_depth_end = 85.0
	env.fog_depth_curve = 1.32
	var sky := WorldEnvironment.new()
	sky.environment = env
	root.add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff0d2")
	sun.light_energy = 1.66
	sun.shadow_enabled = quality > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 98.0
	sun.shadow_normal_bias = 0.47
	sun.shadow_bias = 0.035
	root.add_child(sun)
	sun.look_at(Vector3(0.91, -1.14, -0.28), Vector3.UP)
	var giant := Node3D.new()
	giant.name = "Sentinel"
	giant.position = Vector3(0.35, 0.04, -13.30)
	giant.rotation.y = -0.22
	root.add_child(giant)
	Guardian.build(giant)
	Ruins.build(root)
	Meadow.new().plant(root, quality)


static func inside(p: Vector3, margin := 0.0) -> bool:
	return absf(p.x) <= EDGE - margin and p.z >= NORTH + margin and p.z <= SOUTH - margin


static func step(origin: Vector3, goal: Vector3) -> Vector3:
	# Keep actors inside the meadow. Beyond either end, arrivals can only walk in.
	goal.x = clampf(goal.x, clampf(origin.x, -APPROACH, -EDGE), clampf(origin.x, EDGE, APPROACH))
	goal.z = clampf(goal.z, NORTH, SOUTH)
	return goal


static func framing(p: Vector3, opening: float) -> Vector3:
	# Frame the relic on arrival and centre the action before enemies reach the hero.
	var intro := opening * (1.0 - smoothstep(0.0, 16.0, p.distance_to(START)))
	return Vector3(0, 0, -3.1).lerp(FOCUS - START, intro)


static func entry(camera: Camera3D, hero: Vector3, rng: RandomNumberGenerator, view: Vector2) -> Vector3:
	# This fixed north-facing orthographic camera projects X independently of Z.
	var span := camera.size * view.x / maxf(1.0, view.y) * 0.5 + 3.0
	var direction := 1.0 if rng.randf() < 0.5 else -1.0
	for attempt in 2:
		# At close zoom the biased opening camera can leave too little space
		# on the near side. Move the entry outwards instead of losing that side.
		var x := direction * maxf(direction * camera.global_position.x + span, direction * hero.x + 8.0)
		if absf(x) <= APPROACH:
			return Vector3(x, 0, rng.randf_range(NORTH + 0.7, SOUTH - 0.7))
		direction = -direction
	return Vector3(-APPROACH if hero.x > 0.0 else APPROACH, 0, 6.0)
