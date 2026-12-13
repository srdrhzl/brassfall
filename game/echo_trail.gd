extends RefCounted
## Hayalet. The run owns the clock and all visual nodes, so no global shortcut,
## timers or simulation actors survive leaving the map.
const Hero := preload("res://game/mocap_hero.gd")
const STEP := 0.1
const LIMIT := 81 # 80 intervals, eight seconds
const WINDOW := 5.0
const RADIUS := 12.0
var enabled := false:
	set(value):
		enabled = value
		if not value:
			reset()
var active := false
var offered := 0.0
var path := PackedVector3Array()
var ghost: Node3D
var strip: MeshInstance3D
var _body: Hero
var _gold: ShaderMaterial
var _ink: ShaderMaterial
var _step_clock := 0.0
var _elapsed := 0.0


func reset() -> void:
	active = false
	offered = 0.0
	path.clear()
	_step_clock = 0.0
	_elapsed = 0.0
	if is_instance_valid(ghost):
		ghost.hide()
		strip.hide()


func _eligible(run: Node) -> bool:
	return enabled and run.mode == "survival" and not run.ended and run.perks != null \
		and run.perks.rank("secondwind") > 0 and not run.second_wind_used


## Draw both materials under the loading curtain, then reuse the same nodes.
func warm(run: Node, spot: Vector3) -> void:
	if not is_instance_valid(ghost):
		_build(run)
	path = PackedVector3Array([spot - Vector3.RIGHT, spot + Vector3.RIGHT])
	_draw_route()
	ghost.position = spot
	ghost.reset_physics_interpolation()
	ghost.show()


func offer(run: Node) -> void:
	if not _eligible(run) or active or path.size() < 2:
		return
	if not is_instance_valid(ghost):
		_build(run)
	offered = WINDOW
	_draw_route()
	run._show_feedback("H  ·  Hayalet için bu dalgadaki Son Nefes hakkını kullan")


func activate(run: Node) -> bool:
	if offered <= 0.0 or not _eligible(run) or run.choosing or run.get_tree().paused:
		return false
	run.second_wind_used = true
	offered = 0.0
	active = true
	_elapsed = 0.0
	ghost.position = path[0]
	ghost.rotation.y = run.player.rotation.y
	ghost.reset_physics_interpolation()
	ghost.show()
	_gold.set_shader_parameter("strength", 0.65)
	run._show_feedback("HAYALET   ·   Son Nefes gelecek dalgada yenilenecek")
	return true


func advance(run: Node, delta: float) -> void:
	if not enabled or run.mode != "survival" or run.ended or run.get_tree().paused or delta <= 0.0:
		return
	if offered > 0.0:
		offered -= delta
		if offered <= 0.0 or not _eligible(run):
			reset()
		else:
			_ink.set_shader_parameter("strength", minf(0.7, offered * 1.6))
		return
	if not active:
		if run.second_wind_used:
			return
		_step_clock += delta
		if _step_clock + 0.000001 >= STEP:
			_step_clock -= STEP
			if path.size() == LIMIT:
				path.remove_at(0)
			path.append(run.player.position)
		return
	_elapsed += delta
	var duration := (path.size() - 1) * STEP
	if _elapsed + 0.000001 >= duration:
		reset()
		return
	var cursor := _elapsed / STEP
	var index := mini(floori(cursor), path.size() - 2)
	var at := path[index].lerp(path[index + 1], cursor - index)
	var step := at - ghost.position
	ghost.position = at
	if step.length_squared() > 0.000001:
		ghost.rotation.y = rotate_toward(ghost.rotation.y, atan2(-step.x, -step.z), 12.0 * delta)
	if _body != null:
		_body.move(step, step.length() > 3.0 * delta, delta)
	var fade := minf(1.0, (duration - _elapsed) * 2.4)
	_gold.set_shader_parameter("strength", fade)
	_ink.set_shader_parameter("progress", _elapsed / duration)
	_ink.set_shader_parameter("strength", fade)


## Steering only. Real melee contacts, leap hits, distance checks and hurt boxes
## always use the player. An enemy already within striking distance stays engaged.
func goal(enemy: Vector3, player: Vector3) -> Vector3:
	if active and enemy.distance_squared_to(player) > 2.25 and enemy.distance_squared_to(ghost.position) <= RADIUS * RADIUS:
		return ghost.position
	return player


func _build(run: Node) -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform bool ribbon = false;
uniform float strength = 1.0;
uniform float progress = 0.0;
void fragment() {
	float value;
	float opacity;
	if (ribbon) {
		float d = abs(UV.y * 2.0 - 1.0);
		float front = 1.0 - smoothstep(0.0, 0.065, abs(UV.x - progress));
		value = 1.0 - smoothstep(0.05, 0.43, d);
		opacity = (0.38 + 0.55 * value) * (1.0 - smoothstep(0.4, 1.0, d));
		opacity *= smoothstep(-0.15, 0.0, UV.x - progress) * (0.68 + 0.32 * front);
	} else {
		float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
		value = smoothstep(0.16, 0.9, rim);
		opacity = 0.24 + 0.59 * value;
	}
	ALBEDO = mix(vec3(0.95,0.43,0.07), vec3(1.0,0.93,0.50), value);
	EMISSION = ALBEDO * (0.28 + value * 0.55);
	ALPHA = opacity * strength;
}
"""
	_gold = ShaderMaterial.new()
	_gold.shader = shader
	_ink = ShaderMaterial.new()
	_ink.shader = shader
	_ink.set_shader_parameter("ribbon", true)
	ghost = Node3D.new()
	ghost.name = "Hayalet"
	ghost.hide()
	run.add_child(ghost)
	# Reuse the existing survivor mesh and locomotion. No fighter, inventory,
	# AI, physics body, sound callbacks, input handlers or duplicate effects.
	_body = Hero.attach(ghost) as Hero
	if _body == null:
		var marker := MeshInstance3D.new()
		marker.mesh = CapsuleMesh.new()
		marker.position.y = 1.0
		ghost.add_child(marker)
	for part: MeshInstance3D in ghost.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _gold
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strip = MeshInstance3D.new()
	strip.name = "Hayalet rotası"
	strip.mesh = ImmediateMesh.new()
	strip.material_override = _ink
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	run.add_child(strip)


func _draw_route() -> void:
	var mesh := strip.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var right := Vector3.RIGHT * 0.12
	for i in path.size():
		var diff := path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
		if diff.length_squared() > 0.000001:
			right = diff.cross(Vector3.UP).normalized() * 0.12
		var u := float(i) / (path.size() - 1)
		var floor_point := path[i] + Vector3.UP * 0.065
		mesh.surface_set_uv(Vector2(u, 0))
		mesh.surface_add_vertex(floor_point - right)
		mesh.surface_set_uv(Vector2(u, 1))
		mesh.surface_add_vertex(floor_point + right)
	mesh.surface_end()
	_ink.set_shader_parameter("progress", 0.0)
	_ink.set_shader_parameter("strength", 0.7)
	strip.show()
