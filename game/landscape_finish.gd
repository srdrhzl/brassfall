extends RefCounted
## Low plants and material wear. No walk obstacles, no influence on chunk RNG.
const Photos := preload("res://game/ground_photos.gd")
const Plants := preload("res://game/plant_kit.gd")
const COVER := [&"low_blades", &"low_scrub"]
const PALETTES := [
	["bda66e", "828553", 22], ["918862", "657248", 8], ["807460", "695e45", 16],
	["c9d4d9", "758582", 14], ["627a54", "7d9360", 19], ["ce9b54", "958044", 20]
]
static var finishes := {}


static func aged(wet := false) -> Material:
	if not finishes.has(wet):
		var set_maps := Photos.material("concrete047a")
		if set_maps.is_empty():
			var base := StandardMaterial3D.new()
			base.vertex_color_use_as_albedo = true
			return base
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://game/landscape_finish.gdshader")
		mat.set_shader_parameter("stain", set_maps[0])
		mat.set_shader_parameter("grain", set_maps[1])
		mat.set_shader_parameter("rain", wet)
		finishes[wet] = mat
	return finishes[wet]


static func register(shared: Dictionary, style: int) -> void:
	if style >= PALETTES.size() or not Plants.exists("bush_3"):
		return
	var palette: Array = PALETTES[style]
	var grass := {"tint": Color(palette[0]), "tint_amount": 0.86, "brightness": 1.1, "response": 1.14}
	var shrub := {"tint": Color(palette[1]), "tint_amount": 0.88, "brightness": 1.0, "response": 1.02}
	shared[COVER[0]] = [Plants.grass_patch("green" if style == 4 else "dry", 2, grass), null, false]
	shared[COVER[1]] = [Plants.mesh_with_materials("bush_3", shrub), null, false]


static func scatter(world, batch, origin: Vector3, key: Vector2i) -> void:
	var style: int = world.style
	if not world._shared.has(COVER[0]) or world.quality == 0:
		return
	var random := RandomNumberGenerator.new()
	random.seed = hash([world.seed_value, key, "understory"])
	var clusters := int(PALETTES[style][2])
	for i in clusters:
		var base: Vector3 = origin + Vector3(random.randf(), 0, random.randf()) * world.CHUNK
		if style == 4 and world._road_distance(base) < world.WALK_HALF + 0.8:
			continue
		if style == 1:
			# Tufts grow out of the quay joints only.
			base.x = snappedf(base.x, 6.0)
		if style in [0, 3] and world._track_distance(base) < 3.0:
			continue
		var spread := random.randf_range(0.65, 1.36)
		for j in (6 if world.quality == 2 else 4):
			var at: Vector3 = base + Vector3(random.randfn(0, .68),0,random.randfn(0,.62))
			var shrub := j == 0 and i%2 == 0
			var s := spread * random.randf_range(.68,1.3)
			if style == 1:
				at.x = base.x
				s *= .48
			elif style == 3:
				s *= .74
				at.y -= .06
			elif style == 2:
				s *= .82
			var tone := random.randf_range(.58,1.0)
			var scale := Vector3(s, .81*s, s)
			if shrub:
				scale *= Vector3(1.6,1.23,1.6)
			var pose := Transform3D(Basis(Vector3.UP, random.randf()*TAU).scaled_local(scale), at)
			batch.add(COVER[1 if shrub else 0], pose, Color(tone,tone,tone))
