extends Node3D

const Assets = preload("res://game/asset_io.gd")

const FRAME_SIZE := Vector2(384, 192)
const CENTER_FROM_TIP := Vector2(156, 4)
const METERS_PER_PIXEL := 0.009
const FRAME_COUNT := 39
var smoke_material := ShaderMaterial.new()
var atlas: Texture2D
var shots: Array[Shot] = []

class Shot:
	var sprite := Sprite3D.new()
	var tip: Node3D
	var rifle := false
	var origin: Vector3
	var direction: Vector3
	var age := 0.0

func _ready() -> void:
	atlas = Assets.texture("res://game/art/pump_trial/side024_atlas.png")

	smoke_material.shader = preload("res://game/muzzle_atlas.gdshader")
	smoke_material.set_shader_parameter("atlas", atlas)

func fire(tip: Node3D, direction: Vector3, rifle := false) -> bool:
	if atlas == null:
		return false
	var shot := Shot.new()
	shot.rifle = rifle
	shot.tip = tip
	shot.origin = tip.global_position
	shot.direction = direction.normalized()
	shot.sprite.texture = atlas
	shot.sprite.material_override = smoke_material
	shot.sprite.hframes = 6
	shot.sprite.vframes = 7
	shot.sprite.pixel_size = METERS_PER_PIXEL
	shot.sprite.shaded = false
	shot.sprite.double_sided = true
	shot.sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shot.sprite)
	shots.append(shot)
	_place(shot)
	return true

func _place(shot: Shot) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var normal := cam.global_basis.z.normalized()
	var axis := shot.direction.slide(normal)
	var length := axis.length()
	var right := axis / length if length > 0.001 else cam.global_basis.x
	var up := normal.cross(right).normalized()
	if up.dot(cam.global_basis.y) < 0.0:
		up = -up
	if shot.rifle:
		up *= lerpf(0.60, 1.0, smoothstep(0.07, 0.18, shot.age))
	var width := maxf(0.40,length)
	if shot.rifle:
		width *= lerpf(0.90, 1.0, smoothstep(0.07, 0.18, shot.age))
	shot.sprite.global_transform = Transform3D(Basis(right * width, up, right.cross(up)), shot.origin + METERS_PER_PIXEL * (right * width * CENTER_FROM_TIP.x + up * CENTER_FROM_TIP.y))
	# Release the lingering smoke from the muzzle and hand it over to the rising wisps.
	var smoke_age := maxf(0.0,shot.age - 0.13)
	shot.sprite.global_position += Vector3.UP * smoke_age * 0.48
	shot.sprite.modulate.a = 1.0 - smoothstep(0.22,1.15,shot.age)
	shot.sprite.frame = mini(int(shot.age * 30.0),FRAME_COUNT - 1)

func _process(delta: float) -> void:
	for i in range(shots.size()-1,-1,-1):
		var shot := shots[i]
		shot.age += minf(delta, 1.0/30.0) if shot.age < 0.1 else delta
		if shot.age >= FRAME_COUNT/30.0:
			shot.sprite.queue_free()
			shots.remove_at(i)
			continue
		# The flame rides the barrel tip through the recoil but keeps the shot's direction,
		# so it stays on the line the pellets fly along.
		if shot.age < 0.10 and is_instance_valid(shot.tip):
			shot.origin = shot.tip.global_position
		_place(shot)
