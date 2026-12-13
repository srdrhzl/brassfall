extends RefCounted
## A local, recoverable outage in the rainy suburb. All nodes belong to the
## current run. No timers, global lights or changes to the gameplay RNG.
const START := 12.0
const DURATION := 11.0
const REACH := 1.8
const MINT := Color("#67ffda")

var enabled := false:
	set(value):
		enabled = value
		if not value:
			clear()
var active := false
var generator: Node3D
var _grid: Node
var _label: Label3D
var _played_wave := -1
var _remaining := 0.0
var _seconds := 0
var _pad := false
var _keyboard := "F"


func clear() -> void:
	if is_instance_valid(_grid) and _grid.blackout_active:
		_grid.set_blackout(false)
	_grid = null
	active = false
	if is_instance_valid(generator):
		generator.hide()


func _eligible(run: Node) -> bool:
	return enabled and not run.ended and run.mode == "survival" and run.map_id == "night" \
		and run.wave > 0 and run.wave % 3 == 0 and is_instance_valid(run.world)


func advance(run: Node, delta: float) -> void:
	if not _eligible(run):
		if active:
			clear()
		return
	if active and (run.wave != _played_wave or _grid != run.world or not _grid.blackout_active):
		clear()
	if not active:
		if _played_wave == run.wave:
			return
		if not is_instance_valid(generator):
			_build(run)
		if run.wave_clock < START or run.wave_delay > 0.0:
			return
		_played_wave = run.wave
		if run.wave_clock >= START + DURATION or run.world.blackout_active:
			return
		var spot := _site(run)
		if not spot.is_finite():
			return # Never darken the map without a reachable switch.
		run.world.set_blackout(true)
		if not run.world.blackout_active:
			return
		_grid = run.world
		active = true
		_remaining = START + DURATION - run.wave_clock
		_seconds = 0
		if InputMap.has_action(&"interact"):
			for binding in InputMap.action_get_events(&"interact"):
				if binding is InputEventKey:
					var key := binding as InputEventKey
					_keyboard = OS.get_keycode_string(key.physical_keycode if key.physical_keycode else key.keycode)
					break
		generator.position = spot
		generator.show()
		run._show_feedback("Elektrik kesildi  ·  Jeneratörü çalıştır")
	else:
		_remaining = minf(_remaining - delta, START + DURATION - run.wave_clock)
		if _remaining <= 0.00001:
			clear()
			run._show_feedback("Şebeke yeniden devrede")
			return
	var seconds := ceili(_remaining)
	if _seconds != seconds or _pad != run.using_pad:
		_seconds = seconds
		_pad = run.using_pad
		_label.text = "[%s]  JENERATÖR  ·  %d" % ["A / Çarpı" if _pad else _keyboard, seconds]


func interact(run: Node) -> bool:
	if not active or not _eligible(run) or _grid != run.world or run.wave != _played_wave:
		return false
	if run.player.position.distance_squared_to(generator.position) > REACH * REACH:
		return false
	if not run.can_reach_pickup(generator.position):
		return false
	clear()
	if is_instance_valid(run.relay_sound):
		run.relay_sound.play()
	run._show_feedback("Jeneratör devrede  ·  Işıklar açıldı")
	return true


func _site(run: Node) -> Vector3:
	# Fixed search order, at most 16 short path checks once per eligible wave.
	var here: Vector3 = run.player.position
	for ring in [4.4, 2.6]:
		for index in 8:
			var direction := Vector3.RIGHT.rotated(Vector3.UP, (index + run.wave) * TAU / 8.0)
			var point := here + direction * float(ring)
			if run.can_reach_pickup(point):
				return point
	return Vector3.INF


func _build(run: Node) -> void:
	generator = Node3D.new()
	generator.name = "Emergency generator"
	generator.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	generator.hide()
	run.add_child(generator)
	# Vented motor housing, brass fuel tank and protective rails in one draw.
	var body := Color("#46525a")
	var frame := Color("#141b22")
	var brass := Color("#f49a32")
	var parts := [
		[Vector3(0, 0.08, 0), Vector3(1.24, 0.14, 0.78), frame],
		[Vector3(0, 0.42, 0), Vector3(1.06, 0.55, 0.66), body],
		[Vector3(0, 0.76, 0), Vector3(1.13, 0.16, 0.72), brass],
		[Vector3(-0.32, 0.87, 0), Vector3(0.17, 0.06, 0.17), frame]
	]
	for x in [-0.58, 0.58]:
		for z in [-0.36, 0.36]:
			parts.append([Vector3(x, 0.49, z), Vector3(0.07, 0.88, 0.07), frame])
		parts.append([Vector3(x, 0.95, 0), Vector3(0.07, 0.07, 0.79), frame])
	for i in 5:
		parts.append([Vector3(-0.38 + i * 0.11, 0.42, 0.335), Vector3(0.05, 0.36, 0.02), frame])
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.51
	var boxes := MultiMesh.new()
	boxes.transform_format = MultiMesh.TRANSFORM_3D
	boxes.use_colors = true
	boxes.mesh = BoxMesh.new()
	boxes.instance_count = parts.size()
	for index in parts.size():
		var part: Array = parts[index]
		boxes.set_instance_transform(index, Transform3D(Basis.from_scale(part[1]), part[0]))
		boxes.set_instance_color(index, part[2])
	var casing := MultiMeshInstance3D.new()
	casing.multimesh = boxes
	casing.material_override = paint
	casing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	generator.add_child(casing)
	var panel := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.36, 0.25, 0.08)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = MINT
	glow.emission_enabled = true
	glow.emission = MINT
	glow.emission_energy_multiplier = 2.1
	box.material = glow
	panel.mesh = box
	panel.position = Vector3(0.28, 0.48, 0.34)
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	generator.add_child(panel)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.24, 0.94, 0.48)
	lamp.light_color = MINT
	lamp.light_energy = 1.55
	lamp.omni_range = 2.8
	lamp.shadow_enabled = false
	generator.add_child(lamp)
	_label = Label3D.new()
	_label.position.y = 1.48
	_label.font_size = 38
	_label.pixel_size = 0.0065
	_label.outline_size = 9
	_label.modulate = MINT
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	generator.add_child(_label)
