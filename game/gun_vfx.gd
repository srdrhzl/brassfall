extends Node3D

# Each burst owns its origin until its longest particle has expired.
const ASSET_DIR := "res://addons/pd_gun_vfx/effects/"
const SMOKE_ATLAS := "res://addons/pd_gun_vfx/textures/VFX_Flipbook_01_Smoke_Puff_ONE_8x8_2048_alpha.png"
const PRESETS := {
	"Muzzle_Flash_Rifle": 0.23, "Muzzle_Flash_Shotgun": 0.23,
	"Impact_Dirt": 6.2, "Impact_Concrete": 6.2, "Impact_Flesh": 0.85,
	"Ricochet_Sparks": 1.4,
}
const MAX_PER_PRESET := 16
## Seconds a muzzle flash rides the barrel tip; rounds' traces start at the tip for as long.
const FLASH_FOLLOW := 0.10
const FLOOR_HEIGHT := preload("res://game/ground_plane.gd").FLASH
const FLOOR_FLASH_SOURCE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 tint : source_color;
uniform float power = 0.0;

void fragment() {
	vec2 offset = UV * 2.0 - 1.0;
	float radius = dot(offset, offset);
	float fade = 1.0 - smoothstep(0.0, 1.0, radius);
	ALBEDO = tint.rgb;
	ALPHA = fade * fade * power;
}
"""

var spas_flash := preload("res://game/spas_flash.gd").new()
var scenes := {}
var slots := {}
var smoke_texture: Texture2D
var smoke_frames := 1
var smoke_random := RandomNumberGenerator.new()
var floor_mesh := PlaneMesh.new()
var floor_shader := Shader.new()
var pulses: Array[MuzzlePulse] = []
var wisps: Array[SmokeWisp] = []
var idle_wisps: Array[SmokeWisp] = []
var idle_pulses: Array[MuzzlePulse] = []


class Burst:
	var effect: Node3D
	var remaining := 0.0
	var follow_for := 0.0
	var barrel_tip: Node3D
	var mount_rotation := Basis.IDENTITY


class MuzzlePulse:
	var light: OmniLight3D
	var floor_light: MeshInstance3D
	var floor_material: ShaderMaterial
	var fallback: MeshInstance3D
	var tip: Node3D
	var origin: Vector3
	var direction: Vector3
	var duration: float
	var energy: float
	var floor_strength: float
	var age := 0.0


class SmokeWisp:
	var sprite: Sprite3D
	var tip: Node3D
	var origin: Vector3
	var forward_speed: float
	var sideways_speed: float
	var rise_speed: float
	var jet: Vector3
	var drift: Vector3
	var opacity: float
	var size: float
	var duration: float
	var age: float


func _ready() -> void:
	add_child(spas_flash)
	for preset: String in PRESETS:
		var path := ASSET_DIR + preset + ".tscn"
		if ResourceLoader.exists(path, "PackedScene"):
			scenes[preset] = load(path)
			slots[preset] = []
	floor_mesh.size = Vector2.ONE * 2.0
	floor_shader.code = FLOOR_FLASH_SOURCE
	smoke_random.randomize()
	if ResourceLoader.exists(SMOKE_ATLAS, "Texture2D"):
		smoke_texture = load(SMOKE_ATLAS) as Texture2D
	if smoke_texture != null:
		smoke_frames = 8
	else:
		var falloff := Gradient.new()
		falloff.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
		falloff.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
		var soft_texture := GradientTexture2D.new()
		soft_texture.gradient = falloff
		soft_texture.fill = GradientTexture2D.FILL_RADIAL
		soft_texture.fill_from = Vector2(0.5, 0.5)
		soft_texture.fill_to = Vector2(1.0, 0.5)
		smoke_texture = soft_texture


func fire_muzzle(muzzle: Vector3, direction: Vector3, rifle: bool, tip: Node3D, reference_stage: bool) -> void:
	var up_hint := Vector3.RIGHT if absf(direction.y) > 0.98 else Vector3.UP
	var barrel := Basis.looking_at(direction, up_hint)
	if spas_flash.fire(tip, direction, rifle):
		_add_barrel_smoke(muzzle, direction, rifle, barrel.x, tip)
		_add_muzzle_light(muzzle, direction, rifle, tip, reference_stage, true)
		return
	# The authored flare extends along local +Y.
	var orientation := Basis(barrel.x, -barrel.z, barrel.y)
	var has_flare := burst("Muzzle_Flash_Rifle" if rifle else "Muzzle_Flash_Shotgun", muzzle, orientation, tip)
	_add_muzzle_light(muzzle, direction, rifle, tip, reference_stage, has_flare)
	_add_barrel_smoke(muzzle, direction, rifle, barrel.x, tip)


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
		if preset.begins_with("Muzzle_Flash_"):
			_prepare_flash(chosen.effect, preset == "Muzzle_Flash_Rifle")
		add_child(chosen.effect)
		pool.append(chosen)
	chosen.effect.global_transform = Transform3D(orientation, at)
	chosen.effect.show()
	chosen.effect.call("play")
	chosen.remaining = PRESETS[preset]
	chosen.barrel_tip = barrel_tip
	chosen.follow_for = FLASH_FOLLOW if is_instance_valid(barrel_tip) else 0.0
	# The flash keeps the shot's direction while it rides the barrel tip.
	chosen.mount_rotation = orientation
	return true


func _prepare_flash(effect: Node3D, rifle: bool) -> void:
	for part in effect.get_children():
		if part.name == &"Smoke" or part.name == &"Flash_Light":
			effect.remove_child(part)
			part.free()
		elif part is GPUParticles3D and str(part.name).begins_with("Flash_"):
			part.local_coords = true
			var quad: QuadMesh = part.draw_pass_1.duplicate()
			part.draw_pass_1 = quad
			quad.size *= 5.0
			if str(part.name).begins_with("Flash_Side_"):
				quad.size *= Vector2(0.83, 1.30) if rifle else Vector2(1.53, 1.24)
				part.position.y = quad.size.y * 0.5
				var flame_material: StandardMaterial3D = quad.material.duplicate()
				flame_material.cull_mode = BaseMaterial3D.CULL_DISABLED
				quad.material = flame_material
			elif part.name == &"Flash_Core" or part.name == &"Flash_Front":
				quad.size *= 0.94 if rifle else 1.67
				part.position = Vector3.ZERO
			part.lifetime *= 0.82 if rifle else 1.12


func _add_muzzle_light(origin: Vector3, direction: Vector3, rifle: bool, tip: Node3D, reference_stage: bool, has_flare: bool) -> void:
	var reused:=has_flare and not idle_pulses.is_empty()
	var pulse: MuzzlePulse = idle_pulses.pop_back() if reused else MuzzlePulse.new()
	pulse.age=0.
	pulse.tip = tip
	pulse.origin = origin
	pulse.direction = direction
	pulse.duration = 0.074 if rifle else 0.10
	pulse.energy = 2.1 if rifle else 3.4
	pulse.floor_strength = 0.41 if rifle else 0.57
	if not reference_stage:
		pulse.floor_strength *= 0.70
	var tint := Color("#ffc272") if rifle else Color("#ffad58")
	if not reused:
		pulse.light = OmniLight3D.new()
		pulse.light.name = "Muzzle Light"
		add_child(pulse.light)
		pulse.floor_light = MeshInstance3D.new()
		pulse.floor_light.name = "Muzzle Floor Light"
		pulse.floor_light.mesh = floor_mesh
		pulse.floor_light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pulse.floor_material = ShaderMaterial.new()
		pulse.floor_material.shader = floor_shader
		pulse.floor_material.render_priority = -2
		pulse.floor_light.material_override = pulse.floor_material
		add_child(pulse.floor_light)
	pulse.light.show()
	pulse.floor_light.show()
	pulse.light.light_color = tint
	pulse.light.omni_range = 3.45 if rifle else 4.20
	pulse.light.omni_attenuation = 1.53
	pulse.floor_light.scale = Vector3(1.37, 1.0, 1.73) if rifle else Vector3(2.09, 1.0, 2.43)
	pulse.floor_material.set_shader_parameter("tint", tint)
	if not has_flare:
		var flame := SphereMesh.new()
		flame.radial_segments = 10
		flame.rings = 5
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		glow.albedo_color = Color("#ffe7ae")
		pulse.fallback = MeshInstance3D.new()
		pulse.fallback.mesh = flame
		pulse.fallback.material_override = glow
		pulse.fallback.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pulse.fallback.scale = Vector3(0.18, 0.16, 0.83) if rifle else Vector3(0.46, 0.40, 0.67)
		pulse.fallback.scale *= 5.0
		add_child(pulse.fallback)
	_update_muzzle_light(pulse)
	pulses.append(pulse)


func _update_muzzle_light(pulse: MuzzlePulse) -> void:
	var origin := pulse.origin
	var direction := pulse.direction
	if is_instance_valid(pulse.tip) and pulse.tip.is_visible_in_tree():
		origin = pulse.tip.global_position
		direction = -pulse.tip.global_basis.z.normalized()
		pulse.origin = origin
		pulse.direction = direction
	var strength := 1.0 - smoothstep(0.015, pulse.duration, pulse.age)
	pulse.light.global_position = origin + direction * 0.15
	pulse.light.light_energy = pulse.energy * strength
	var floor_center := origin + direction * 0.4
	floor_center.y = FLOOR_HEIGHT
	pulse.floor_light.global_position = floor_center
	pulse.floor_light.rotation.y = atan2(-direction.x, -direction.z)
	# Height matters for elevated or downward aim on both ground renderers.
	var clearance := maxf(0.7, origin.y)
	pulse.floor_material.set_shader_parameter("power", pulse.floor_strength * strength / clearance)
	if is_instance_valid(pulse.fallback):
		pulse.fallback.global_position = origin + direction * pulse.fallback.scale.z * 0.40
		pulse.fallback.look_at(pulse.fallback.global_position + direction, Vector3.RIGHT if absf(direction.y) > 0.98 else Vector3.UP)
		var glow: StandardMaterial3D = pulse.fallback.material_override
		glow.albedo_color.a = strength


func _add_barrel_smoke(origin: Vector3, direction: Vector3, rifle: bool, side: Vector3, tip: Node3D) -> void:
	for index in (2 if rifle else 4):
		var wisp: SmokeWisp = idle_wisps.pop_back() if not idle_wisps.is_empty() else SmokeWisp.new()
		wisp.tip = tip
		wisp.origin = origin
		wisp.duration = smoke_random.randf_range(1.35, 2.05) if rifle else smoke_random.randf_range(1.75, 2.55)
		wisp.age = -(0.024 + index * (0.025 if rifle else 0.035))
		wisp.opacity = 0.46 if rifle else 0.55
		wisp.size = smoke_random.randf_range(0.22, 0.32) if rifle else smoke_random.randf_range(0.35, 0.52)
		var spread := 0.19 if rifle else 0.43
		wisp.forward_speed = smoke_random.randf_range(0.24, 0.52)
		wisp.sideways_speed = smoke_random.randf_range(-spread, spread)
		wisp.rise_speed = smoke_random.randf_range(0.63, 1.0)
		wisp.jet = direction * wisp.forward_speed
		wisp.drift = side * wisp.sideways_speed + Vector3.UP * wisp.rise_speed
		if wisp.sprite==null:
			wisp.sprite = Sprite3D.new()
			wisp.sprite.name = "Barrel Smoke"
			wisp.sprite.texture = smoke_texture
			wisp.sprite.hframes = smoke_frames
			wisp.sprite.vframes = smoke_frames
			wisp.sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			wisp.sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wisp.sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
			add_child(wisp.sprite)
		wisp.sprite.flip_h = index % 2 == 1
		wisp.sprite.modulate = Color(0.83, 0.81, 0.79, 0.0)
		wisp.sprite.hide()
		wisp.sprite.global_position = wisp.origin
		wisps.append(wisp)


func _process(delta: float) -> void:
	for index in range(pulses.size() - 1, -1, -1):
		var pulse := pulses[index]
		pulse.age += delta
		if pulse.age >= pulse.duration:
			if pulse.fallback==null and idle_pulses.size()<8:
				pulse.light.hide()
				pulse.floor_light.hide()
				pulse.tip=null
				idle_pulses.append(pulse)
			else:
				pulse.light.queue_free()
				pulse.floor_light.queue_free()
			if is_instance_valid(pulse.fallback):
				pulse.fallback.queue_free()
			pulses.remove_at(index)
		else:
			_update_muzzle_light(pulse)
	for index in range(wisps.size() - 1, -1, -1):
		var wisp := wisps[index]
		if is_instance_valid(wisp.tip) and wisp.tip.is_visible_in_tree():
			var tip_basis := wisp.tip.global_basis.orthonormalized()
			wisp.origin = wisp.tip.global_position
			wisp.jet = -tip_basis.z * wisp.forward_speed
			wisp.drift = tip_basis.x * wisp.sideways_speed + Vector3.UP * wisp.rise_speed
		wisp.age += delta
		if wisp.age >= wisp.duration:
			if idle_wisps.size()<64:
				wisp.sprite.hide()
				wisp.tip=null
				idle_wisps.append(wisp)
			else:
				wisp.sprite.queue_free()
			wisps.remove_at(index)
		elif wisp.age >= 0.0:
			wisp.tip = null
			var progress := wisp.age / wisp.duration
			var jet_progress := 1.0 - exp(-wisp.age * 8.0)
			var spread := lerpf(0.60, 2.65, 1.0 - exp(-wisp.age * 3.8))
			var opacity := smoothstep(0.0, 0.11, progress) * (1.0 - smoothstep(0.20, 1.0, progress))
			wisp.sprite.global_position = wisp.origin + wisp.jet * jet_progress + wisp.drift * wisp.age + Vector3(0.16*wisp.age*wisp.age,0.08*wisp.age*wisp.age,0.045*sin(wisp.age*2.6))
			wisp.sprite.frame = int(progress * (smoke_frames * smoke_frames - 1))
			wisp.sprite.pixel_size = wisp.size * spread * smoke_frames / smoke_texture.get_width()
			wisp.sprite.modulate.a = wisp.opacity * opacity
			wisp.sprite.show()
	for pool: Array in slots.values():
		for slot: Burst in pool:
			if slot.remaining <= 0.0:
				continue
			if slot.follow_for > 0.0:
				if is_instance_valid(slot.barrel_tip) and slot.barrel_tip.is_visible_in_tree():
					slot.effect.global_transform = Transform3D(slot.mount_rotation, slot.barrel_tip.global_position)
				slot.follow_for -= delta
			slot.remaining -= delta
			if slot.remaining <= 0.0:
				slot.effect.hide()
