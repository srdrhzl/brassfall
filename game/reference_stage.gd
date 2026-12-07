extends Node3D

const EVACUATION_PLATE := "res://game/art/evacuation_road.jpg"
const CHAPTER_PLATE := "res://game/art/chapters/%02d.jpg"
const PLATE_LAYER := -100
const SHADOW_SOURCE := """
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled;

varying vec2 ground_offset;

void vertex() {
	// Keep the cast direction fixed in world space as the actor turns.
	ground_offset = (MODEL_MATRIX * vec4(VERTEX, 0.0)).xz / length(MODEL_MATRIX[0].xyz);
}

void fragment() {
	float contact = length(ground_offset / vec2(0.59, 0.43));
	vec2 cast_axes = vec2(dot(ground_offset, vec2(0.94, 0.34)), dot(ground_offset, vec2(-0.34, 0.94)));
	float cast_shadow = length((cast_axes - vec2(0.69, 0.0)) / vec2(1.10, 0.40));
	float contact_alpha = 0.46 * (1.0 - smoothstep(0.18, 1.0, contact));
	float cast_alpha = 0.32 * (1.0 - smoothstep(0.28, 1.0, cast_shadow));
	ALBEDO = vec3(0.12, 0.09, 0.07);
	ALPHA = contact_alpha + cast_alpha * (1.0 - contact_alpha);
}
"""

static var shadow_material: ShaderMaterial
static var shadow_mesh: PlaneMesh


static func build(parent: Node3D, camera: Camera3D, layout: int = 0) -> Vector2:
	var plate_path := EVACUATION_PLATE if layout == 0 else CHAPTER_PLATE % layout
	if not ResourceLoader.exists(plate_path, "Texture2D"):
		return Vector2.ZERO
	var texture := load(plate_path) as Texture2D
	if texture == null:
		return Vector2.ZERO

	var stage := new()
	stage.name = "Evacuation Road" if layout == 0 else "Chapter Plate"
	parent.add_child(stage)
	stage._add_plate(texture)
	stage._add_environment()
	stage._set_camera(camera)
	stage._add_sun()
	return texture.get_size()


func _add_plate(texture: Texture2D) -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "Matte Layer"
	canvas.layer = PLATE_LAYER
	add_child(canvas)
	var plate := TextureRect.new()
	plate.texture = texture
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(plate)
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _add_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CANVAS
	environment.background_canvas_max_layer = PLATE_LAYER
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c7beb1")
	environment.ambient_light_energy = 0.63
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)


func _set_camera(camera: Camera3D) -> void:
	# Keep the projected floor aligned with the fixed artwork throughout the run.
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 19.2
	var target := global_position + Vector3(0, 1.72, -0.35)
	camera.global_position = target + Vector3(12.2, 11.0, 15.4)
	camera.look_at(target)


func _add_sun() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Late Sun"
	sun.rotation_degrees = Vector3(-40.0, -61.0, 0)
	sun.light_color = Color("#ffd3a0")
	sun.light_energy = 1.36
	add_child(sun)


static func add_contact_shadow(actor: Node3D, scale_factor: float = 1.0) -> MeshInstance3D:
	if shadow_material == null:
		var shader := Shader.new()
		shader.code = SHADOW_SOURCE
		shadow_material = ShaderMaterial.new()
		shadow_material.shader = shader
		shadow_mesh = PlaneMesh.new()
		shadow_mesh.size = Vector2(3.65, 3.65)
	var receiver := MeshInstance3D.new()
	receiver.name = "Contact Shadow"
	receiver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	receiver.mesh = shadow_mesh
	receiver.material_override = shadow_material
	receiver.position.y = 0.015
	receiver.scale = Vector3.ONE * scale_factor
	actor.add_child(receiver)
	return receiver
