extends Node3D

# Each burst owns its origin until its longest particle has expired.
const ASSET_DIR := "res://addons/pd_gun_vfx/effects/"
const PRESETS := {
	"Muzzle_Flash_Rifle": 1.05, "Muzzle_Flash_Shotgun": 1.05,
	"Shell_Eject_Brass": 1.25, "Shell_Eject_Shotgun": 1.25,
	"Barrel_Smoke": 1.35, "Impact_Dirt": 6.2, "Impact_Concrete": 6.2, "Impact_Flesh": 0.85,
}
const MAX_PER_PRESET := 16
var scenes := {}
var slots := {}
var fallback_smoke_mesh: QuadMesh

class Burst:
	var effect: Node3D
	var remaining := 0.0
	var follow_for := 0.0
	var barrel_tip: Node3D
	var mount_rotation := Basis.IDENTITY

func _ready() -> void:
	for preset: String in PRESETS:
		var path := ASSET_DIR + preset + ".tscn"
		if ResourceLoader.exists(path, "PackedScene"):
			scenes[preset] = load(path)
			slots[preset] = []

func burst(preset: String, at: Vector3, orientation: Basis, barrel_tip: Node3D = null) -> bool:
	if not scenes.has(preset):
		return false
	var pool: Array = slots[preset]
	var chosen: Burst
	for slot: Burst in pool:
		if slot.remaining <= 0.0:
			chosen = slot
			break
		if chosen == null or slot.remaining < chosen.remaining:
			chosen = slot
	if chosen == null or (chosen.remaining > 0.0 and pool.size() < MAX_PER_PRESET):
		chosen = Burst.new()
		chosen.effect = scenes[preset].instantiate()
		chosen.effect.set("stack_shots", false)
		_prepare(preset, chosen.effect)
		add_child(chosen.effect)
		pool.append(chosen)
	chosen.effect.global_transform = Transform3D(orientation, at)
	chosen.effect.show()
	chosen.effect.call("play")
	chosen.remaining = PRESETS[preset]
	chosen.barrel_tip = barrel_tip
	chosen.follow_for = 0.08 if is_instance_valid(barrel_tip) else 0.0
	if chosen.follow_for > 0.0:
		chosen.mount_rotation = barrel_tip.global_basis.orthonormalized().inverse() * orientation
	return true

func _prepare(preset: String, effect: Node3D) -> void:
	if preset.begins_with("Muzzle_Flash_"):
		for part in effect.get_children():
			if part.name == &"Smoke":
				part.position = Vector3.ZERO
			if part is GPUParticles3D and str(part.name).begins_with("Flash_"):
				part.local_coords = true
				var quad: QuadMesh = part.draw_pass_1.duplicate()
				quad.size *= 1.35
				part.draw_pass_1 = quad
				if part.name == &"Flash_Core" or part.name == &"Flash_Front":
					part.position = Vector3.ZERO
	elif preset == "Barrel_Smoke":
		var wisp := effect.get_node("Wisp") as GPUParticles3D
		wisp.emitting = false
		wisp.one_shot = true
		wisp.preprocess = 0.0
		wisp.amount = 4
		wisp.explosiveness = 0.91
		wisp.lifetime = 1.15
		var puff: QuadMesh = wisp.draw_pass_1.duplicate()
		puff.size = Vector2.ONE * 0.42
		var smoke_material: StandardMaterial3D = puff.material.duplicate()
		smoke_material.albedo_color = Color(0.79, 0.78, 0.75, 0.48)
		puff.material = smoke_material
		wisp.draw_pass_1 = puff


func barrel_smoke(at: Vector3, orientation: Basis) -> void:
	if burst("Barrel_Smoke", at, orientation):
		return
	if fallback_smoke_mesh == null:
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		var material := StandardMaterial3D.new()
		material.albedo_texture = texture
		material.vertex_color_use_as_albedo = true
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		fallback_smoke_mesh = QuadMesh.new()
		fallback_smoke_mesh.size = Vector2.ONE * 0.35
		fallback_smoke_mesh.material = material
	var smoke := CPUParticles3D.new()
	smoke.emitting = false
	smoke.one_shot = true
	smoke.amount = 4
	smoke.lifetime = 0.84
	smoke.explosiveness = 0.9
	smoke.mesh = fallback_smoke_mesh
	smoke.direction = Vector3.UP
	smoke.spread = 19.0
	smoke.initial_velocity_min = 0.35
	smoke.initial_velocity_max = 0.7
	smoke.gravity = Vector3.UP * 0.3
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(0.70, 0.68, 0.64, 0.42), Color(0.74, 0.72, 0.70, 0)])
	smoke.color_ramp = fade
	add_child(smoke)
	smoke.global_transform = Transform3D(orientation, at)
	smoke.finished.connect(smoke.queue_free)
	smoke.emitting = true


func _physics_process(delta: float) -> void:
	for pool: Array in slots.values():
		for slot: Burst in pool:
			if slot.remaining <= 0.0:
				continue
			if slot.follow_for > 0.0 and is_instance_valid(slot.barrel_tip):
				slot.effect.global_transform = Transform3D(slot.barrel_tip.global_basis.orthonormalized() * slot.mount_rotation, slot.barrel_tip.global_position)
				slot.follow_for -= delta
			slot.remaining -= delta
			if slot.remaining <= 0.0:
				slot.effect.hide()
