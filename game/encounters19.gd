extends RefCounted

const Mix32 := preload("res://game/mix32.gd")
## One temporary landmark at a time. Everything advances on simulation time,
## including expiry and the lure. No timers or callbacks survive the run.

const PowerUps := preload("res://game/power_ups.gd")
const REACH := 1.95
const GOLD := Color("#ffce72")
const MINT := Color("#75ffdd")
const SIGNAL := Color("#ff7354")
const INFO := {
	"grove": ["Harabelerdeki ilk yardım çantasına ulaş", "İLK YARDIM", MINT],
	"frost": ["Surdaki ilk yardım çantasını bul", "İLK YARDIM", MINT],
	"citadel": ["Avludaki ilk yardım çantasını al", "İLK YARDIM", MINT],
	"oasis": ["Vahadaki ilk yardım çantasına ulaş", "İLK YARDIM", MINT],
	"tower": ["Kule balkonundaki ilk yardım çantasına ulaş", "İLK YARDIM", MINT],
	"glacier": ["Buzuldaki ilk yardım çantasına ulaş", "İLK YARDIM", MINT],
	"city": ["Caddedeki ilk yardım çantasına ulaş", "İLK YARDIM", MINT],
}

var active := false
var site := Vector3.INF
var kind := ""
var _enabled := false
var _played := -1
var _age := 0.0
var _limit := 0.0
var _last_ping := -1
var _next_fire := 0
var _rock := false
var _rock_at := Vector3.INF
var _root: Node3D
var _model: Node3D
var _canopy: Node3D
var _flare: GPUParticles3D
var _light: OmniLight3D
var _tag: Label3D
var _overlay: CanvasLayer
var _veil: TextureRect
var _arrow: Label
var _tone: AudioStreamPlayer


func setup(run, enabled := true) -> void:
	clear()
	_played = -1
	kind = run.map_id
	_enabled = enabled and run.mode == "survival" and INFO.has(kind)


func clear() -> void:
	active = false
	_rock = false
	site = Vector3.INF
	if is_instance_valid(_root):
		_root.hide()
		_root.queue_free()
	if is_instance_valid(_overlay):
		_overlay.hide()
		_overlay.queue_free()
	if is_instance_valid(_tone):
		_tone.stop()
	_root = null
	_overlay = null
	_veil = null
	_flare = null
	_tone = null


func visibility() -> float:
	if not active or kind not in ["snow", "dust"]:
		return 1.0
	return 1.0 - 0.46 * smoothstep(0.0, 1.7, _age) * (1.0 - smoothstep(10.0, 13.0, _age))


func lure_point() -> Vector3:
	if active and (kind == "night" or (kind == "harbor" and _age >= 2.2)):
		return site
	return Vector3.INF


func blocks(point: Vector3) -> bool:
	return _rock and point.distance_squared_to(_rock_at) < 1.45 * 1.45


func _site(run) -> Vector3:
	var here: Vector3 = run.player.position
	if kind == "glacier":
		return run.Glacier.open_spot(here, 6.5, run.random.randf_range(0.0, TAU))
	if kind == "classic":
		# The arena pickup check stops at -35.5, seven metres before the sea.
		# Keep the signal on land and guide the player to it from across camp.
		for dx in [0.0, 4.0, -4.0, 9.0, -9.0]:
			var goal := Vector3(clampf(here.x + dx, -46.0, 40.0), 0, -35.1)
			if run.can_reach_pickup(goal):
				return goal
		return Vector3.INF
	for radius in [6.5, 4.2]:
		for i in 8:
			var offset := Vector3.RIGHT.rotated(Vector3.UP, TAU * (run.wave + i) / 8.0)
			var point := here + offset * float(radius)
			if kind == "tower" and not run.Tower.inside(point, 0.9):
				continue
			if kind == "city" and (not run.Avenue.inside(point, 0.8) or not run.Avenue.clear(here, point)):
				continue
			if kind in ["citadel", "oasis"] and not run.court.inside(point, 0.6):
				continue
			if not run.can_reach_pickup(point):
				continue
			if kind == "canyon":
				_rock_at = point + offset * 2.2
				if not run.world.clear_at(_rock_at, 1.85):
					continue
			return point
	return Vector3.INF


func _due(run) -> bool:
	if run.wave < 1 or run.wave == _played or (run.wave - 1) % 3 != 0 or run.wave % 5 == 0:
		return false
	if run.wave_delay > 0.0 or run.wave_clock < 5.0 or run.wave_clock >= 40.0:
		return false
	if kind == "harbor" and is_instance_valid(run.field_events.shadow):
		# Pair the falling package with the actual flyover, not an independent
		# random timer. A radio-only drop covers a late plane on subsequent waves.
		return run.field_events.elapsed >= 2.05 or run.wave_clock >= 26.0
	return run.wave_clock >= 14.0


func advance(run, delta: float) -> void:
	if not _enabled:
		return
	if run.ended or run.mode != "survival" or run.map_id != kind:
		if active:
			clear()
		return
	if active and _played != run.wave:
		clear()
	if not active:
		if not _due(run):
			return
		_played = run.wave
		site = _site(run)
		if not site.is_finite():
			return
		_begin(run)
	_age += delta
	if _age >= _limit:
		clear()
		return
	_light.light_energy = 0.65 + 2.4 * pow(0.5 + 0.5 * cos(7.5 * _age), 3.0)
	match kind:
		"harbor":
			var drop := clampf(_age / 2.2, 0.0, 1.0)
			_model.position = Vector3(0.55 * sin(drop * TAU), 6.2 * (1.0 - drop), 0)
			_canopy.visible = drop < 1.0
			if drop >= 1.0 and not _flare.emitting:
				_flare.emitting = true
		"classic":
			_model.position.z = run.projectile_surfaces.shore_z - site.z - 1.7 - 12.0 * (1.0 - smoothstep(0.0, 5.0, _age))
			_model.position.y = -0.25 + 0.08 * sin(2.5 * _age)
			_model.rotation.z = 0.035 * sin(1.6 * _age)
		"snow", "dust":
			_veil.modulate.a = 1.0 - visibility()
			_flare.global_position = run.player.position + Vector3(-7.0, 2.0, 0.0)
			if _age > 12.0:
				_flare.emitting = false
		"forest":
			# Burn in a moving line beyond the approach to the pump. Skip a
			# patch rather than ignite the player or seal the route to safety.
			if _next_fire < 6 and _age >= 1.4 + 1.25 * _next_fire:
				var here := site + _model.basis * Vector3((_next_fire - 2.5) * 1.65, 0, -3.4)
				_next_fire += 1
				if here.distance_squared_to(run.player.position) > 2.8 * 2.8 and run.world.clear_at(here, 0.75) and run.fire_fx.ready_to_draw():
					run.fire_fx._spill(here, 1.05, 3.1)
		"canyon":
			_model.position.y = 6.0 * (1.0 - pow(clampf((_age - 1.4) / 0.7, 0.0, 1.0), 2.0))
			if _age >= 2.1 and not _rock:
				if run.player.position.distance_squared_to(_rock_at) < 1.65 * 1.65:
					clear()
					return
				_rock = true
				run._ring(_rock_at, GOLD, 2.0, 0.5)
	if lure_point().is_finite() and _last_ping != floori(_age / 1.6):
		_last_ping = floori(_age / 1.6)
		run._ring(site, SIGNAL, 3.5, 1.0, 0.52)
		if is_instance_valid(_tone):
			_tone.play()
	_guide(run)


func _ready_to_use() -> bool:
	match kind:
		"harbor": return _age >= 2.2
		"classic": return _age >= 5.0
		"canyon": return _rock
	return true


func interact(run) -> bool:
	if not active or not _ready_to_use() or run.ended or run.wave != _played or run.mode != "survival":
		return false
	if run.player.position.distance_squared_to(site) > REACH * REACH or not run.can_reach_pickup(site):
		return false
	if kind == "city" and not run.Avenue.clear(run.player.position, site):
		return false
	var bonus := 250
	var note := "Alarm sustu"
	match kind:
		"harbor", "classic":
			run.power_ups._activate(PowerUps.Kind.SHIELD)
			note = "İkmal alındı · Kalkan açık" if kind == "harbor" else "Tekneye ulaştın · Kalkan açık"
		"snow", "dust", "frost", "grove", "citadel", "oasis", "tower", "glacier", "city":
			var hp: int = mini(30, 100 - run.player.hp)
			run.player.hp += hp
			note = "Can dolu" if hp == 0 else "+%d can" % hp
		"forest": note = "Yangının yayılması durdu"
		"canyon": note = "Geçit açıldı"
		"olive":
			bonus = 500
			note = "Çiftliğin konumu kurtarma ekibine iletildi"
	run.score += bonus
	run._ring(site, MINT, 2.2, 0.5)
	run._show_feedback("%s · +%d puan" % [note, bonus])
	clear()
	return true


func _begin(run) -> void:
	active = true
	_last_ping = -1
	_next_fire = 0
	_age = 0.0
	_limit = 38.0 if kind == "classic" else (10.1 if kind == "canyon" else 18.0)
	_root = Node3D.new()
	_root.name = "Encounter_" + kind
	_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	run.add_child(_root)
	_root.position = site
	_model = Node3D.new()
	_root.add_child(_model)
	var tint: Color = INFO[kind][2]
	match kind:
		"harbor":
			_parcel()
			_flare = _particles(false)
		"night": _car()
		"classic": _boat()
		"canyon":
			_rocks()
			run._ring(_rock_at, GOLD, 1.55, 2.1)
		_:
			_signal(tint)
			if kind == "tower":
				_model.rotation.y = atan2(site.x, site.z)
			if kind == "forest":
				_model.look_at(run.player.global_position, Vector3.UP)
				_model.rotate_y(PI)
			if kind in ["snow", "dust"]:
				_flare = _particles(true)
	_tag = run._world_label(_root, "", 2.05, tint)
	_tag.no_depth_test = true
	_tag.font_size = 36
	_light = OmniLight3D.new()
	_light.light_color = tint
	_light.omni_range = 3.6
	_light.position.y = 1.5
	_model.add_child(_light)
	if kind in ["harbor", "night"] and is_instance_valid(run.relay_sound):
		_tone = AudioStreamPlayer.new()
		_tone.bus = Mix32.CUES
		_tone.stream = run.relay_sound.stream
		_tone.volume_db = -5.5
		_root.add_child(_tone)
	_overlay = CanvasLayer.new()
	_overlay.layer = 1
	run.add_child(_overlay)
	if kind in ["snow", "dust"]:
		var shade := Color("#d5edff") if kind == "snow" else Color("#d99a56")
		_veil = TextureRect.new()
		_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_veil.texture = _radial(Color(shade, 0.18), shade)
		_veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_overlay.add_child(_veil)
		_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arrow = Label.new()
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.add_theme_color_override("font_color", tint)
	_arrow.add_theme_constant_override("outline_size", 6)
	_arrow.add_theme_font_size_override("font_size", 15)
	_overlay.add_child(_arrow)
	run._show_feedback(INFO[kind][0])


func _guide(run) -> void:
	var remaining := ceili(_limit - _age)
	var dist: float = run.player.position.distance_to(site)
	var turn := Vector3.INF
	if kind == "glacier" and not run.Glacier.clear(run.player.position, site):
		turn = run.Glacier.waypoint(run.player.position, site)
		dist = run.Glacier.distance(run.player.position, site)
	elif kind == "city" and not run.Avenue.clear(run.player.position, site):
		turn = run.Avenue.waypoint(run.player.position, site)
		dist = run.player.position.distance_to(turn) + turn.distance_to(site)
	var action := ""
	if dist <= REACH and _ready_to_use() and not turn.is_finite():
		action = "[A] " if run.using_pad else "[F] "
		if not run.using_pad and InputMap.has_action(&"interact"):
			for binding in InputMap.action_get_events(&"interact"):
				if binding is InputEventKey:
					action = "[%s] " % OS.get_keycode_string(binding.physical_keycode if binding.physical_keycode else binding.keycode)
					break
	_tag.text = "%s%s · %d" % [action, INFO[kind][1], remaining]
	var bounds: Vector2 = run.get_viewport().get_visible_rect().size
	var uv: Vector2 = run.camera.unproject_position(_tag.global_position)
	var center := bounds * 0.5
	var safe := center - Vector2(94, 86)
	var offset := uv - center
	if kind == "tower":
		var angle: float = run.player.position.signed_angle_to(site, Vector3.UP)
		if absf(angle) > 1.08:
			offset = Vector2(signf(angle) * bounds.x, 0.0)
			dist = absf(angle) * 14.7
	elif turn.is_finite():
		var origin: Vector2 = run.camera.unproject_position(run.player.position)
		var next: Vector2 = run.camera.unproject_position(turn)
		offset = origin.direction_to(next) * bounds.length()
	var ratio := maxf(absf(offset.x) / maxf(1.0, safe.x), absf(offset.y) / maxf(1.0, safe.y))
	_arrow.visible = ratio > 1.0
	_tag.visible = not _arrow.visible
	if _arrow.visible:
		var direction := roundi(offset.angle() * 4.0 / PI) & 7
		var arrow := ["→","↘","↓","↙","←","↖","↑","↗"]
		_arrow.text = "%s %s · %d m" % [arrow[direction], "KIYI" if kind == "classic" else "OLAY", ceili(dist)]
		_arrow.position = center + offset / ratio - Vector2(55, 12)


# Each landmark body batches into a single draw. Moving parts use their own
# transforms so the chute, boat and dust can be animated independently.
func _batch(parent: Node3D, parts: Array, shape: Mesh = null) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = shape if shape != null else BoxMesh.new()
	mm.instance_count = parts.size()
	for i in parts.size():
		var p: Array = parts[i]
		var basis := Basis.from_euler(p[3] if p.size() > 3 else Vector3.ZERO)
		mm.set_instance_transform(i, Transform3D(basis.scaled_local(p[1]), p[0]))
		mm.set_instance_color(i, p[2])
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.71
	var mesh := MultiMeshInstance3D.new()
	mesh.multimesh = mm
	mesh.material_override = paint
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)


func _parcel() -> void:
	var parts := [
		[Vector3(0,0.43,0), Vector3(1.27,0.85,0.98), Color("#705b3e")],
		[Vector3(0,0.9,0), Vector3(1.33,0.13,1.03), SIGNAL],
		[Vector3(0,0.975,0), Vector3(0.16,0.03,0.62), Color.WHITE],
		[Vector3(0,0.975,0), Vector3(0.61,0.03,0.16), Color.WHITE],
	]
	for s in [-1.0, 1.0]:
		parts.append([Vector3(0.43*s,0.49,0), Vector3(0.08,0.98,1.05), Color("#252831")])
	_batch(_model, parts)
	_canopy = Node3D.new()
	_model.add_child(_canopy)
	var fabric := SphereMesh.new()
	fabric.is_hemisphere = true
	fabric.height = 0.5
	fabric.radial_segments = 12
	fabric.rings = 6
	parts = []
	var ropes := []
	for i in 8:
		var angle := TAU * i / 8.0
		var radial := Vector3.RIGHT.rotated(Vector3.UP, angle)
		var axis := Vector3(0, angle, 0)
		parts.append([radial * 0.62 + Vector3.UP*2.7,Vector3(1.75,1.65,1.13),SIGNAL if i%2 == 0 else Color("#f6dfb3"),axis])
		var orientation := (Basis(Vector3.UP, angle) * Basis(Vector3.BACK, -0.44)).get_euler()
		ropes.append([radial*0.9 + Vector3.UP*1.77,Vector3(0.026,2.12,0.026),Color.WHITE,orientation])
	_batch(_canopy, parts, fabric)
	_batch(_canopy, ropes)


func _car() -> void:
	var metal := Color("#495c69")
	var rubber := Color("#121720")
	var parts := [
		[Vector3(0,0.54,0),Vector3(3.7,0.64,1.6),metal],
		[Vector3(0.17,1.09,0),Vector3(1.92,0.5,1.44),Color("#193139")],
		[Vector3(0.17,1.39,0),Vector3(2.05,0.12,1.54),metal],
		[Vector3(0.13,1.08,0),Vector3(0.1,0.55,1.46),metal],
		[Vector3(0,1.52,0),Vector3(0.38,0.14,0.75),SIGNAL],
	]
	var wheels := []
	for side in [-1.0,1.0]:
		parts.append([Vector3(-1.86,0.66,0.56*side),Vector3(0.05,0.2,0.36),GOLD])
		parts.append([Vector3(1.86,0.6,0.56*side),Vector3(0.05,0.23,0.34),SIGNAL])
		for sign_x in [-1.0,1.0]:
			wheels.append([Vector3(1.16*sign_x,0.34,0.77*side),Vector3(0.69,0.13,0.69),rubber,Vector3(PI/2,0,0)])
			parts.append([Vector3(0.17+sign_x*0.93,1.08,0.71*side),Vector3(0.12,0.58,0.13),metal])
	var tyre := CylinderMesh.new()
	tyre.radial_segments = 12
	_batch(_model, parts)
	_batch(_model, wheels, tyre)


func _boat() -> void:
	var navy := Color("#21384b")
	var cream := Color("#f2e5c4")
	var parts := [
		[Vector3(0,0.31,0),Vector3(4.6,0.7,1.84),navy],
		[Vector3(0,0.67,0),Vector3(4.72,0.18,1.94),SIGNAL],
		[Vector3(0.24,1.06,0),Vector3(2.11,0.75,1.45),cream],
		[Vector3(0.24,1.63,0),Vector3(1.92,0.41,1.4),navy],
		[Vector3(0.24,1.88,0),Vector3(2.14,0.13,1.58),cream],
		[Vector3(0.49,2.46,0),Vector3(0.06,1.13,0.06),navy],
		[Vector3(0.49,3.03,0),Vector3(0.23,0.16,0.23),MINT]
	]
	for s in [-1.0,1.0]:
		parts.append([Vector3(-2.75,0.4,0.46*s),Vector3(1.34,0.72,0.17),SIGNAL,Vector3(0,-0.76*s,0)])
		parts.append([Vector3(0.28,1.61,0.72*s),Vector3(0.11,0.54,0.11),cream])
	_batch(_model, parts)
	_batch(_root, [[Vector3(0,0.56,0),Vector3(0.11,1.12,0.11),navy],
		[Vector3(0,1.16,0),Vector3(0.34,0.22,0.34),MINT]])


func _rocks() -> void:
	_model.position = _rock_at - site
	var stone := SphereMesh.new()
	stone.radial_segments = 6
	stone.rings = 3
	var chunks := [[Vector3(0,0.59,0),Vector3(1.75,0.86,1.58),Color("#8f4a33"),Vector3(0.24,0.18,0.51)]]
	for i in 7:
		var at := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 7.0) * 0.81
		chunks.append([at+Vector3.UP*0.23,Vector3(0.76,0.36,0.79),Color("#b8704c"),Vector3(i,0.46,i*0.21)])
	_batch(_model, chunks, stone)


func _signal(tint: Color) -> void:
	var steel := Color("#244353")
	var pieces := [
		[Vector3(0,0.41,0), Vector3(0.84,0.82,0.66),steel],
		[Vector3(0,0.84,0), Vector3(0.94,0.1,0.75),tint],
		[Vector3(-0.34,1.18,0),Vector3(0.045,0.63,0.045),steel],
		[Vector3(-0.34,1.53,0),Vector3(0.16,0.16,0.16),tint]
	]
	if kind in ["snow", "citadel", "oasis", "tower", "glacier", "city"]:
		pieces.append([Vector3(0,0.44,0.339),Vector3(0.49,0.13,0.03),Color.WHITE])
		pieces.append([Vector3(0,0.44,0.339),Vector3(0.13,0.49,0.03),Color.WHITE])
		if kind in ["citadel", "oasis", "tower", "glacier", "city"]:
			pieces.append([Vector3(0,0.90,0),Vector3(0.50,0.025,0.13),Color.WHITE])
			pieces.append([Vector3(0,0.90,0),Vector3(0.13,0.025,0.50),Color.WHITE])
	elif kind == "olive":
		pieces.append([Vector3(0,0.61,0.34),Vector3(0.61,0.18,0.032),tint])
		for i in 5:
			pieces.append([Vector3(0.1*i-0.19,0.29,0.34),Vector3(0.035,0.25,0.032),Color.BLACK])
	else:
		pieces.append([Vector3(0.22,1.02,0.28),Vector3(0.28,0.1,0.1),SIGNAL])
		pieces.append([Vector3(0.22,0.7,0.37),Vector3(0.08,0.63,0.08),GOLD])
		pieces.append([Vector3(0,0.47,0.335),Vector3(0.6,0.15,0.05),tint])
	_batch(_model, pieces)


func _radial(center: Color, edge: Color) -> GradientTexture2D:
	var texture := GradientTexture2D.new()
	texture.gradient = Gradient.new()
	texture.gradient.colors = PackedColorArray([center, edge])
	texture.width = 96
	texture.height = 96
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1, 0.5)
	return texture


func _particles(storm: bool) -> GPUParticles3D:
	var snow := kind == "snow"
	var p := GPUParticles3D.new()
	p.emitting = storm
	p.amount = (196 if snow else 58) if storm else 26
	p.fixed_fps = 30
	p.lifetime = 2.1
	p.visibility_aabb = AABB(Vector3(-22,-5,-22), Vector3(44,16,44))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position.y = 0.8
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(5.0,2.0,15.0) if storm else Vector3(0.28,0.16,0.28)
	motion.direction = Vector3.RIGHT if storm else Vector3.UP
	motion.gravity = Vector3(0,-1.3,0) if storm else Vector3(0.6,0.6,0)
	motion.spread = 9.0 if storm else 24.0
	motion.initial_velocity_min = 8.5 if storm else 0.87
	motion.initial_velocity_max = 12.0 if storm else 1.8
	motion.scale_min = 0.6
	motion.scale_max = 1.7
	var fade := GradientTexture1D.new()
	fade.gradient = Gradient.new()
	fade.gradient.offsets = PackedFloat32Array([0.0,0.16,0.63,1.0])
	fade.gradient.colors = PackedColorArray([Color(1,1,1,0),Color.WHITE,Color.WHITE,Color(1,1,1,0)])
	motion.color_ramp = fade
	p.process_material = motion
	var surface := StandardMaterial3D.new()
	surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	surface.vertex_color_use_as_albedo = true
	surface.albedo_color = (Color(0.94,0.97,1,0.94) if snow else Color(0.88,0.63,0.38,0.28)) if storm else Color(0.95,0.07,0.025,0.73)
	surface.albedo_texture = _radial(Color.WHITE, Color(1,1,1,0))
	var quad := QuadMesh.new()
	quad.size = (Vector2(0.34,0.09) if snow else Vector2(3.8,1.1)) if storm else Vector2(1.35,1.43)
	quad.material = surface
	p.draw_pass_1 = quad
	_root.add_child(p)
	return p
