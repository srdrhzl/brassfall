extends RefCounted
## Presentation only. Contact shadows share one draw. The grade is under the HUD.
const DURATION := 1.60
const LOOKS := {
	"glacier": [Vector3(-.012,.002,.013), Vector3(.002,.005,.012), Vector3(.22,.31,.43), .114, .967],
	"tower": [Vector3(-.012,.001,.012), Vector3(.002,.004,.011), Vector3(.18,.29,.4), .112, .95],
	"citadel": [Vector3(-.009,.002,.014), Vector3(-.005,.003,.012), Vector3(.26,.38,.54), .087, .955],
	"oasis": [Vector3(-.006,.003,.01), Vector3(.009,.004,-.003), Vector3(.58,.43,.24), .078, .94],
	# shadow lift, midtone tint, directional haze, contrast and saturation
	"grove": [Vector3(0.002, 0.017, 0.022), Vector3(0.012, 0.018, 0.009), Vector3(0.08, 0.13, 0.12), 0.126, 0.855],
	"classic": [Vector3(-0.023, 0.012, 0.026), Vector3(0.029, 0.012, -0.008), Vector3(0.33, 0.30, 0.25), 0.18, 1.03],
	"frost": [Vector3(-0.014, 0.003, 0.022), Vector3(-0.008, 0.004, 0.018), Vector3(0.21, 0.35, 0.50), 0.155, 0.94],
}
const CONTACT := """
shader_type spatial;
render_mode unshaded, depth_draw_never, fog_disabled;
void fragment() {
	vec2 d = (UV - 0.5) * 2.0;
	float k = max(0.0, 1.0 - dot(d,d));
	ALBEDO = vec3(0.012, 0.018, 0.03);
	ALPHA = k * k * 0.50;
}
"""
var quality := 2
var enabled := true
var grade: ShaderMaterial
var feet: MultiMesh
var focus := Vector3.ZERO
var weight := 0.0
var time := 0.0
var last_wave := -1
var _prior_msaa := -1
var _prior_lod := 1.0
var _viewport: Viewport
var veil_material: ShaderMaterial
var heat := 0.
var air26: Node3D

func illuminate(from:Vector3, to:Vector3) -> void:
	if veil_material == null: return
	heat = 1.
	veil_material.set_shader_parameter("light_origin", from)
	veil_material.set_shader_parameter("light_end", to)
	veil_material.set_shader_parameter("light_power", 1.)



func _sunlight(run: Node) -> void:
	var surface := QuadMesh.new()
	surface.size = Vector2(2, 2)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game/ultra_light.gdshader")
	mat.render_priority = -125
	mat.set_shader_parameter("glacier", run.glacier)
	mat.set_shader_parameter("woodland", run.map_id == "grove")
	mat.set_shader_parameter("winter", run.map_id in ["frost","citadel","tower","glacier"])
	mat.set_shader_parameter("weather", run.weather_enabled)
	veil_material = mat
	if run.map_id in ["grove","frost","citadel","oasis","tower","glacier"] and run.weather_enabled:
		air26 = preload("res://game/air26.gd").new()
		run.add_child(air26)
		air26.setup(run.map_id in ["frost","citadel","tower","glacier"], run.court != null or run.tower or run.glacier)
	surface.material = mat
	var veil := MeshInstance3D.new()
	veil.name = "UltraLight"
	veil.mesh = surface
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# A camera-space quad with its bounds wholly inside the view frustum.
	veil.position.z = -1.0
	run.camera.add_child(veil)


func setup(run: Node) -> void:
	_viewport = run.get_viewport()
	_prior_lod = _viewport.mesh_lod_threshold
	_viewport.mesh_lod_threshold = [2.6, 1.55, 0.55][quality]
	if quality == 2:
		_prior_msaa = _viewport.msaa_3d
		_viewport.msaa_3d = Viewport.MSAA_4X
		_sunlight(run)
	if quality > 0:
		var layer := CanvasLayer.new()
		layer.layer = 1
		layer.name = "Film"
		var screen := ColorRect.new()
		screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grade = ShaderMaterial.new()
		grade.shader = preload("res://game/film.gdshader")
		var key := str(run.map_info.id)
		grade.set_shader_parameter("clarity", quality == 2)
		grade.set_shader_parameter("soft_light", key == "grove" and quality == 2)
		var look: Array = LOOKS.get(key, LOOKS.classic)
		var keys := ["low", "high", "air", "contrast", "saturation"]
		for i in keys.size():
			grade.set_shader_parameter(keys[i], look[i])
		screen.material = grade
		layer.add_child(screen)
		screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		run.add_child(layer)
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.55, 1.55)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = CONTACT
	plane.material = mat
	feet = MultiMesh.new()
	feet.transform_format = MultiMesh.TRANSFORM_3D
	feet.mesh = plane
	feet.instance_count = 80
	feet.visible_instance_count = 0
	var shadows := MultiMeshInstance3D.new()
	shadows.name = "Contact"
	shadows.multimesh = feet
	shadows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadows.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	run.add_child(shadows)
	update_contacts(run)


func update_contacts(run: Node) -> void:
	var count := 1
	_contact(0, run.player)
	for enemy in run.enemies:
		if count >= feet.instance_count: break
		_contact(count, enemy)
		count += 1
	feet.visible_instance_count = count


func _contact(index: int, actor: Node3D) -> void:
	var at := actor.get_global_transform_interpolated().origin
	at.y = 0.023
	var scale: float = actor.bulk
	feet.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3(scale, 1.0, scale)), at))


func try_closeup(run: Node, at: Vector3) -> bool:
	if not enabled or run.mode != "survival" or run.ended or run.wave % 3 != 0 or run.wave == last_wave:
		return false
	if run.wave_spawned < run.wave_quota or run._living_threats() > 0 or run.wave_clock < run.Survival.SPAWN_SECONDS:
		return false
	if not run.pack_kinds.is_empty() and run.packs_spawned < run.Survival.animal_packs(run.wave):
		return false
	if run.second_pulse.active or run.second_pulse.expected(run) or run.player.position.distance_to(at) > minf(11.0, run.camera.size * 0.65):
		return false
	if not is_equal_approx(Engine.time_scale, 1.0) or run.power_ups.enemy_time() != 1.0:
		return false
	focus = at + Vector3.UP * 0.55
	time = DURATION
	last_wave = run.wave
	Engine.time_scale = 0.4
	return true


func advance(run: Node, delta: float) -> void:
	update_contacts(run)
	if heat > 0.:
		heat = move_toward(heat,0.,delta*3.9)
		veil_material.set_shader_parameter("light_power", heat*heat)
	if time <= 0.0:
		return
	if run.ended or not is_equal_approx(Engine.time_scale, 0.4) or delta >= time * 0.4:
		stop()
		return
	time -= delta / 0.4
	weight = smoothstep(0.0, 0.44, DURATION - time) * smoothstep(0.0, 0.55, time)
	if grade != null:
		grade.set_shader_parameter("closeup", weight)


func skip(event: InputEvent) -> void:
	if time <= 0.0: return
	if event.is_pressed() or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		stop()


func stop() -> void:
	if time > 0.0 and is_equal_approx(Engine.time_scale, 0.4):
		Engine.time_scale = 1.0
	time = 0.0
	weight = 0.0
	if grade != null:
		grade.set_shader_parameter("closeup", 0.0)


func release() -> void:
	stop()
	if is_instance_valid(_viewport):
		_viewport.mesh_lod_threshold = _prior_lod
	if is_instance_valid(_viewport) and _prior_msaa >= 0:
		_viewport.msaa_3d = _prior_msaa
	_prior_msaa = -1
