extends Node3D
## Power-ups: tokens that appear out of nothing near the player, glow and spin in place for
## five seconds and vanish unless walked over. Each grants a timed effect the run asks about:
## bullet time, a shield bubble, a mass freeze, dragon's breath rounds or an artillery barrage.

const PerkIcons := preload("res://game/perk_icons.gd")
const Synth := preload("res://game/synth.gd")
const FireFx := preload("res://game/fire_fx.gd")

enum Kind { BULLET_TIME, SHIELD, FREEZE, DRAGON, ARTILLERY }

const IDS := ["pu_bullettime", "pu_shield", "pu_freeze", "pu_dragon", "pu_artillery"]
const NAMES := ["AĞIR ÇEKİM", "KALKAN", "TOPLU FELÇ", "EJDER NEFESİ", "TOPÇU ATEŞİ"]
const COLORS := [Color("#8fb8ff"), Color("#5fe0ff"), Color("#bfe9ff"), Color("#ff7a2a"), Color("#ff4a4a")]
const DURATIONS := [6.0, 6.0, 4.0, 10.0, 10.0]
const TOKEN_LIFE := 5.0
const PICK_REACH := 1.5
## Every stage (a survival wave, a story chapter) brings each power-up once, in this order.
const ORDER := [Kind.BULLET_TIME, Kind.SHIELD, Kind.FREEZE, Kind.DRAGON, Kind.ARTILLERY]
const STAGE_FIRST := 5.0
const STAGE_GAP := 9.0
## Enemies run at this share of real time in bullet time.
const SLOW := 0.28
## Bullet time: rounds fly this fast (m/s) so they can be watched, rockets at this share.
const BULLET_SLOW_SPEED := 17.0
const ROCKET_SLOW := 0.3
## Seconds to sink into bullet time and to come back out of it.
const SLOW_IN := 0.35
const SLOW_OUT := 0.5
const SLOW_PITCH := 0.72
const TAIL := 1.5
const RIPPLE_EVERY := 0.07
const RIPPLE_LIFE := 0.75
const RIPPLE_CAP := 110
const GRADE_SHADER := preload("res://game/bullet_time_grade.gdshader")
const SHIELD_RADIUS := 1.55
## Artillery: a marker every so often, the shell lands after the smoke has risen.
const SHELL_EVERY := 0.75
const SHELL_DELAY := 1.6
const SHELL_RADIUS := 3.0
const SHELL_LOOK := 2.6
const MARKER_COLORS := [Color(1.0, 0.25, 0.2), Color(1.0, 0.55, 0.1), Color(0.75, 0.3, 1.0), Color(0.2, 0.9, 0.45)]

var run: Node3D
var rng: RandomNumberGenerator
var tokens: Array[Dictionary] = []
var timers := [0.0, 0.0, 0.0, 0.0, 0.0]
var spawn_clock := 0.0
var next_spawn := STAGE_FIRST
## Power-ups still to come this stage, and whether they come on their own (tests turn it off).
var queue: Array[int] = []
var stage := 0
var auto_spawn := true
## 0..1: how far into bullet time the world is.
var slow_blend := 0.0
var grade: ColorRect
var slug_mesh: CapsuleMesh
var slug_material: StandardMaterial3D
var slug_hot: StandardMaterial3D
var ripple_mesh: TorusMesh
## Projectile -> [slug, ripple clock] while bullet time shows each round in flight.
var slugs := {}
var slug_pool: Array[MeshInstance3D] = []
var ripples: Array[Dictionary] = []
var ripple_pool: Array[MeshInstance3D] = []
var icons: Array[Texture2D] = []
var icon_views: Array[SubViewport] = []
var icon_frames := 0
var shield: MeshInstance3D
var tint: ColorRect
var tray: Control
var shells: Array[Dictionary] = []
var shell_clock := 0.0
var marker_index := 0
var voice: AudioStreamPlayer
var whistle: AudioStreamPlayer
## Walkers held in ice: Fighter -> [shell node, seconds left or INF while the freeze lasts].
var iced := {}
var ice_mesh: CapsuleMesh


func setup(owner_run: Node3D, random: RandomNumberGenerator, hud_root: Control) -> void:
	run = owner_run
	rng = random
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for index in IDS.size():
		icons.append(_icon_texture(index))
	RenderingServer.frame_post_draw.connect(_icon_frame_drawn)
	shield = MeshInstance3D.new()
	var bubble := SphereMesh.new()
	bubble.radius = SHIELD_RADIUS
	bubble.height = SHIELD_RADIUS * 2.0
	bubble.radial_segments = 40
	bubble.rings = 20
	shield.mesh = bubble
	shield.material_override = _shield_material()
	shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield.visible = false
	add_child(shield)
	var cover := CanvasLayer.new()
	cover.layer = 1
	add_child(cover)
	tint = ColorRect.new()
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint.color = Color(0.4, 0.6, 1.0, 0.0)
	cover.add_child(tint)
	# Bullet time grades only the world: a layer under the HUD reads the 3D frame.
	var under := CanvasLayer.new()
	under.layer = -1
	add_child(under)
	grade = ColorRect.new()
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grade.set_anchors_preset(Control.PRESET_FULL_RECT)
	var grading := ShaderMaterial.new()
	grading.shader = GRADE_SHADER
	grade.material = grading
	grade.visible = false
	under.add_child(grade)
	_build_bullet_looks()
	tray = Tray.new()
	tray.owner_ups = self
	tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Top right: the perk tray holds the top left and the combo the middle.
	tray.anchor_left = 1.0
	tray.anchor_right = 1.0
	tray.offset_left = -344.0
	tray.offset_right = -24.0
	tray.offset_top = 22.0
	tray.offset_bottom = 92.0
	if hud_root != null:
		hud_root.add_child(tray)
	voice = AudioStreamPlayer.new()
	voice.volume_db = -6.0
	voice.max_polyphony = 3
	add_child(voice)
	whistle = AudioStreamPlayer.new()
	whistle.stream = Synth.shell_whistle()
	whistle.volume_db = -9.0
	whistle.max_polyphony = 4
	add_child(whistle)


## Seconds left on an effect.
func left(kind: int) -> float:
	return timers[kind]


func active(kind: int) -> bool:
	return timers[kind] > 0.0


## The share of real time enemies get this tick.
func enemy_time() -> float:
	if active(Kind.FREEZE):
		return 0.0
	return lerpf(1.0, SLOW, slow_blend)


## The share of real time a round in flight gets: in bullet time it slows to a visible crawl.
func projectile_time(speed: float, rocket: bool) -> float:
	if slow_blend <= 0.0:
		return 1.0
	var slow := ROCKET_SLOW if rocket else minf(1.0, BULLET_SLOW_SPEED / maxf(speed, 0.001))
	return lerpf(1.0, slow, slow_blend)


## A new stage: every power-up comes once more, in order.
func begin_stage() -> void:
	queue.assign(ORDER)
	stage += 1
	spawn_clock = 0.0
	next_spawn = STAGE_FIRST


func advance(delta: float) -> void:
	if run.ended:
		return
	for kind in timers.size():
		if timers[kind] > 0.0:
			timers[kind] = maxf(0.0, timers[kind] - delta)
			if timers[kind] == 0.0:
				_ended(kind)
	spawn_clock += delta
	if auto_spawn and not queue.is_empty() and spawn_clock >= next_spawn and not run.enemies.is_empty() and tokens.size() < 2:
		spawn_clock = 0.0
		next_spawn = STAGE_GAP
		spawn(queue.pop_front(), _spawn_point())
	_tend_tokens(delta)
	_tend_ice(delta)
	_tend_shield(delta)
	_tend_artillery(delta)
	var into := active(Kind.BULLET_TIME)
	slow_blend = move_toward(slow_blend, 1.0 if into else 0.0, delta / (SLOW_IN if into else SLOW_OUT))
	AudioServer.playback_speed_scale = lerpf(1.0, SLOW_PITCH, slow_blend)
	grade.visible = slow_blend > 0.001
	(grade.material as ShaderMaterial).set_shader_parameter("amount", smoothstep(0.0, 1.0, slow_blend))
	_tend_bullets(delta)
	var frozen := 1.0 if active(Kind.FREEZE) else 0.0
	tint.color = Color(0.45, 0.62, 1.0, move_toward(tint.color.a, 0.10 * frozen, delta * 0.6))
	tray.queue_redraw()


## Nodes drawing every power-up material once at `at`, so shaders compile before the run.
func warm_nodes(at: Vector3) -> Array[Node]:
	var made: Array[Node] = []
	var materials: Array[Material] = [_shield_material(), _halo_material(COLORS[0]), _face_material(icons[0]), _coin_material(COLORS[1])]
	var ice := ShaderMaterial.new()
	ice.shader = ICE_SHADER
	materials.append(ice)
	for index in materials.size():
		var mesh := MeshInstance3D.new()
		mesh.mesh = ice_mesh if ice_mesh != null else CapsuleMesh.new()
		mesh.material_override = materials[index]
		add_child(mesh)
		mesh.global_position = at + Vector3(index * 0.6 - 1.5, 1.0, 1.5)
		made.append(mesh)
	var sick := ShaderMaterial.new()
	sick.shader = SICK_SHADER
	(made[0] as MeshInstance3D).material_overlay = sick
	made.append(_flare(at + Vector3(1.0, 0.0, -1.5), MARKER_COLORS[0]))
	made.append(_shell_body())
	add_child(made[-1])
	(made[-1] as Node3D).global_position = at + Vector3(0.0, 1.5, -1.5)
	run.rocket_fx.marker_smoke(at, MARKER_COLORS[1])
	run.rocket_fx.tinted_wisp(at + Vector3.UP, Color(0.45, 0.95, 0.2))
	run.rocket_fx.flame_lick(at + Vector3.UP, Vector3.FORWARD)
	var slug := MeshInstance3D.new()
	slug.mesh = slug_mesh
	slug.material_override = slug_hot
	add_child(slug)
	slug.global_position = at + Vector3(1.5, 1.2, 1.5)
	made.append(slug)
	_ripple(at + Vector3(-1.5, 1.2, 1.5), Basis())
	grade.visible = true
	return made


# Somewhere open within sight, a few strides from the player.
func _spawn_point() -> Vector3:
	var home: Vector3 = run.player.global_position
	for attempt in 10:
		var angle := rng.randf_range(0.0, TAU)
		var at := home + Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(3.5, 8.0)
		at.y = 0.0
		if run.props == null or run.props.clear_at(at, 1.2):
			return at
	return home + Vector3(4.0, 0.0, 0.0)


## A token rises out of a flash at `at`.
func spawn(kind: int, at: Vector3) -> void:
	var token := Node3D.new()
	token.name = "Power-up " + IDS[kind]
	add_child(token)
	token.global_position = Vector3(at.x, 0.0, at.z)
	var spinner := Node3D.new()
	spinner.position.y = 1.15
	token.add_child(spinner)
	var coin := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.74
	disc.bottom_radius = 0.74
	disc.height = 0.12
	disc.radial_segments = 36
	coin.mesh = disc
	coin.rotation.x = PI * 0.5
	coin.material_override = _coin_material(COLORS[kind])
	spinner.add_child(coin)
	for side in [1.0, -1.0]:
		var face := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(1.22, 1.22)
		face.mesh = quad
		face.position.z = 0.066 * side
		face.rotation.y = 0.0 if side > 0.0 else PI
		face.material_override = _face_material(icons[kind])
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spinner.add_child(face)
	var halo := MeshInstance3D.new()
	var glow_quad := QuadMesh.new()
	glow_quad.size = Vector2(3.0, 3.0)
	halo.mesh = glow_quad
	halo.material_override = _halo_material(COLORS[kind])
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.position.y = 1.15
	token.add_child(halo)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.72
	torus.outer_radius = 0.8
	torus.rings = 40
	ring.mesh = torus
	ring.position.y = 0.04
	ring.material_override = _halo_ring(COLORS[kind])
	token.add_child(ring)
	var light := OmniLight3D.new()
	light.light_color = COLORS[kind]
	light.light_energy = 2.2
	light.omni_range = 3.2
	light.position.y = 1.2
	light.shadow_enabled = false
	token.add_child(light)
	var label := Label3D.new()
	label.text = NAMES[kind]
	label.font_size = 40
	label.pixel_size = 0.009
	label.outline_size = 10
	label.modulate = COLORS[kind]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position.y = 2.25
	token.add_child(label)
	token.scale = Vector3.ONE * 0.01
	tokens.append({"node": token, "kind": kind, "age": 0.0, "spinner": spinner, "light": light, "halo": halo, "ring": ring})
	run.rocket_fx.flash(token.global_position + Vector3.UP * 1.1, COLORS[kind])
	_play(Synth.power_up_appear(), -10.0)


func _tend_tokens(delta: float) -> void:
	var hero: Vector3 = run.player.global_position
	for entry in tokens.duplicate():
		var token: Node3D = entry.node
		entry.age += delta
		var age: float = entry.age
		var grow := clampf(age / 0.35, 0.0, 1.0)
		token.scale = Vector3.ONE * maxf(0.01, ease(grow, 0.4) * (1.0 + 0.25 * sin(clampf(age / 0.35, 0.0, 1.0) * PI)))
		# The face turns to the camera so the icon always reads; the coin spins about its face
		# and rocks side to side, faster while it is still appearing.
		var spinner: Node3D = entry.spinner
		spinner.position.y = 1.15 + 0.12 * sin(age * 3.2)
		var toward: Vector3 = run.camera.global_position - spinner.global_position
		var face := Basis.looking_at(-toward.normalized(), Vector3.UP)
		var spin := age * 2.4 + 5.0 * (1.0 - grow)
		spinner.basis = face * Basis(Vector3.UP, sin(age * 4.0) * 0.55) * Basis(Vector3.BACK, spin)
		var pulse := 0.5 + 0.5 * sin(age * 6.0)
		(entry.light as OmniLight3D).light_energy = 1.6 + 1.4 * pulse
		(entry.halo as Node3D).look_at(run.camera.global_position, Vector3.UP)
		(entry.ring as Node3D).scale = Vector3.ONE * (1.0 + 0.1 * pulse)
		var remaining := TOKEN_LIFE - age
		if remaining < 1.5:
			token.visible = fposmod(age * (6.0 if remaining > 0.6 else 12.0), 1.0) < 0.62
		var reach := Vector2(hero.x - token.global_position.x, hero.z - token.global_position.z).length()
		if reach < PICK_REACH and run.player.hp > 0:
			tokens.erase(entry)
			token.queue_free()
			_activate(int(entry.kind))
		elif remaining <= 0.0:
			tokens.erase(entry)
			run.rocket_fx.flash(token.global_position + Vector3.UP * 1.1, Color(COLORS[entry.kind], 0.5))
			token.queue_free()


func _activate(kind: int) -> void:
	timers[kind] = DURATIONS[kind]
	run._show_feedback("%s · %d sn" % [NAMES[kind], int(DURATIONS[kind])])
	if run.hud_fx != null:
		run.hud_fx.popup(run.player.global_position + Vector3.UP * 2.2, NAMES[kind], COLORS[kind], true)
	_play(Synth.power_up_take(), -5.0)
	match kind:
		Kind.SHIELD:
			shield.visible = true
		Kind.ARTILLERY:
			shell_clock = 0.3
		Kind.BULLET_TIME:
			_play(Synth.slow_down(), -6.0)
	run._power_up_started(kind)


func _ended(kind: int) -> void:
	if kind == Kind.SHIELD:
		shield.visible = false
	if kind == Kind.FREEZE:
		for enemy in iced.keys():
			if iced[enemy][1] == INF:
				iced[enemy][1] = 0.35
	run._power_up_ended(kind)


## Encase a walker in ice for `seconds` (INF: until the mass freeze ends).
func encase(enemy: Node3D, seconds: float, color := Color(0.72, 0.9, 1.0)) -> void:
	if iced.has(enemy):
		iced[enemy][1] = maxf(iced[enemy][1], seconds)
		return
	if ice_mesh == null:
		ice_mesh = CapsuleMesh.new()
		ice_mesh.radius = 0.46
		ice_mesh.height = 2.05
		ice_mesh.radial_segments = 14
		ice_mesh.rings = 6
	var shell := MeshInstance3D.new()
	shell.mesh = ice_mesh
	var material := ShaderMaterial.new()
	material.shader = ICE_SHADER
	material.set_shader_parameter("tint", color)
	material.set_shader_parameter("strength", 0.0)
	shell.material_override = material
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.position = Vector3(0.0, 0.98, 0.0)
	shell.rotation = Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(0.0, TAU), rng.randf_range(-0.08, 0.08))
	enemy.add_child(shell)
	iced[enemy] = [shell, seconds, 0.0]


## A glowing sickly coat over a walker's body: poison and plague.
func sicken(enemy: Node3D, color: Color) -> void:
	var rig: Node3D = enemy.get(&"zombie_rig")
	if rig == null:
		return
	var coat := ShaderMaterial.new()
	coat.shader = SICK_SHADER
	coat.set_shader_parameter("color", color)
	coat.set_shader_parameter("phase", rng.randf() * TAU)
	for mesh in rig.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_overlay = coat


func cure(enemy: Node3D) -> void:
	var rig: Node3D = enemy.get(&"zombie_rig")
	if rig == null or not is_instance_valid(rig):
		return
	for mesh in rig.find_children("*", "MeshInstance3D", true, false):
		var overlay := (mesh as MeshInstance3D).material_overlay as ShaderMaterial
		if overlay != null and overlay.shader == SICK_SHADER:
			(mesh as MeshInstance3D).material_overlay = null


func release(enemy: Node3D) -> void:
	if iced.has(enemy):
		var shell: Node3D = iced[enemy][0]
		if is_instance_valid(shell):
			shell.queue_free()
		iced.erase(enemy)


func is_iced(enemy: Node3D) -> bool:
	return iced.has(enemy)


func _tend_ice(delta: float) -> void:
	if active(Kind.FREEZE):
		for enemy in run.enemies:
			if not iced.has(enemy):
				encase(enemy, INF)
	for enemy in iced.keys():
		var state: Array = iced[enemy]
		if not is_instance_valid(enemy) or not run.enemies.has(enemy):
			release(enemy)
			continue
		state[1] -= delta
		state[2] += delta
		var fade_out: float = clampf(state[1] / 0.35, 0.0, 1.0) if state[1] < INF else 1.0
		var material := (state[0] as MeshInstance3D).material_override as ShaderMaterial
		material.set_shader_parameter("strength", minf(1.0, state[2] / 0.25) * fade_out)
		if state[1] <= 0.0:
			release(enemy)


func _tend_shield(delta: float) -> void:
	if not shield.visible:
		return
	var hero: Vector3 = run.player.global_position
	shield.global_position = hero + Vector3.UP * 1.0
	var material := shield.material_override as ShaderMaterial
	var fading := clampf(left(Kind.SHIELD) / 0.8, 0.0, 1.0)
	material.set_shader_parameter("strength", fading * (0.85 + 0.15 * sin(run.age * 9.0)))
	# Nothing gets inside: the bubble shoves the infected back out.
	for enemy in run.enemies:
		var offset: Vector3 = enemy.global_position - hero
		offset.y = 0.0
		var distance := offset.length()
		var edge: float = SHIELD_RADIUS + 0.35 * enemy.bulk
		if distance < edge:
			var away := offset / maxf(distance, 0.01) if distance > 0.01 else Vector3.FORWARD
			enemy.knock = away * 7.0
			enemy.stagger = maxf(enemy.stagger, 0.3)
			enemy.swing_time = -1.0
			enemy.attack_cooldown = maxf(enemy.attack_cooldown, 0.5)


# Colored smoke marks a spot; a shell whistles in and lands there.
func _tend_artillery(delta: float) -> void:
	if active(Kind.ARTILLERY):
		shell_clock -= delta
		if shell_clock <= 0.0:
			shell_clock = SHELL_EVERY
			var target := _shell_target()
			if target.is_finite():
				var color: Color = MARKER_COLORS[marker_index % MARKER_COLORS.size()]
				marker_index += 1
				shells.append({"at": target, "time": SHELL_DELAY, "color": color, "flight": null, "smoke": 0.0, "flare": _flare(target, color)})
	for shell in shells.duplicate():
		shell.time -= delta
		shell.smoke -= delta
		if shell.smoke <= 0.0 and shell.time > 0.1:
			shell.smoke = 0.03
			run.rocket_fx.marker_smoke(shell.at, shell.color)
		var flare: Node3D = shell.flare
		if is_instance_valid(flare):
			(flare.get_child(1) as OmniLight3D).light_energy = 2.0 + 1.2 * sin(run.age * 23.0 + shell.at.x)
		var fall := 0.55
		if shell.time <= fall and shell.flight == null:
			var from: Vector3 = shell.at + Vector3(-3.0, 24.0, 2.0)
			shell.flight = run.rocket_fx.launch(from, from.direction_to(shell.at), 1.6, _shell_body())
			whistle.pitch_scale = rng.randf_range(0.92, 1.08)
			whistle.play()
		if shell.flight != null:
			var progress := clampf(1.0 - shell.time / fall, 0.0, 1.0)
			var from: Vector3 = shell.at + Vector3(-3.0, 24.0, 2.0)
			run.rocket_fx.move(shell.flight, from.lerp(shell.at, progress), from.direction_to(shell.at))
		if shell.time <= 0.0:
			shells.erase(shell)
			if is_instance_valid(shell.flare):
				(shell.flare as Node3D).queue_free()
			if shell.flight != null:
				run.rocket_fx.detonate(shell.flight)
			run._artillery_blast(shell.at, SHELL_RADIUS, SHELL_LOOK)


# A burning signal flare on the ground: a colored disc of light under the smoke column.
func _flare(at: Vector3, color: Color) -> Node3D:
	var flare := Node3D.new()
	add_child(flare)
	flare.global_position = Vector3(at.x, 0.03, at.z)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = SHELL_RADIUS * 0.55
	torus.outer_radius = SHELL_RADIUS * 0.6
	torus.rings = 48
	ring.mesh = torus
	ring.material_override = _halo_ring(color)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flare.add_child(ring)
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = 3.0
	light.light_energy = 2.5
	light.shadow_enabled = false
	light.position.y = 0.4
	flare.add_child(light)
	var stick := MeshInstance3D.new()
	var can := CylinderMesh.new()
	can.top_radius = 0.05
	can.bottom_radius = 0.05
	can.height = 0.22
	stick.mesh = can
	stick.position.y = 0.11
	stick.material_override = _halo_ring(color.lightened(0.5))
	flare.add_child(stick)
	return flare


# A finned mortar bomb, nose forward along -Z.
func _shell_body() -> Node3D:
	var body := Node3D.new()
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("#4b5243")
	steel.metallic = 0.6
	steel.roughness = 0.45
	var nose := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.08
	cone.height = 0.16
	nose.mesh = cone
	nose.rotation.x = -PI * 0.5
	nose.position.z = -0.2
	nose.material_override = steel
	body.add_child(nose)
	var hull := MeshInstance3D.new()
	var tube := CapsuleMesh.new()
	tube.radius = 0.08
	tube.height = 0.34
	hull.mesh = tube
	hull.rotation.x = PI * 0.5
	hull.material_override = steel
	body.add_child(hull)
	for fin in 4:
		var blade := MeshInstance3D.new()
		var plate := BoxMesh.new()
		plate.size = Vector3(0.008, 0.11, 0.12)
		blade.mesh = plate
		blade.position = Vector3(0, 0, 0.2)
		blade.rotation.z = fin * PI * 0.5
		blade.material_override = steel
		body.add_child(blade)
	return body


# Aim at the infected, never on top of the player.
func _shell_target() -> Vector3:
	var hero: Vector3 = run.player.global_position
	var candidates: Array[Vector3] = []
	for enemy in run.enemies:
		var at: Vector3 = enemy.global_position
		var distance := Vector2(at.x - hero.x, at.z - hero.z).length()
		if distance > SHELL_RADIUS + 1.6 and distance < 22.0:
			candidates.append(at)
	if candidates.is_empty():
		var angle := rng.randf_range(0.0, TAU)
		return hero + Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(7.0, 12.0)
	var pick: Vector3 = candidates[rng.randi_range(0, candidates.size() - 1)]
	return Vector3(pick.x, 0.0, pick.z) + Vector3(rng.randf_range(-0.6, 0.6), 0.0, rng.randf_range(-0.6, 0.6))


func clear() -> void:
	for entry in tokens:
		(entry.node as Node3D).queue_free()
	tokens.clear()
	for shell in shells:
		if is_instance_valid(shell.flare):
			(shell.flare as Node3D).queue_free()
	shells.clear()
	for kind in timers.size():
		timers[kind] = 0.0
	shield.visible = false
	tint.color.a = 0.0
	slow_blend = 0.0
	grade.visible = false
	AudioServer.playback_speed_scale = 1.0
	_tend_bullets(0.0)
	for entry in ripples:
		(entry.node as Node3D).visible = false
		ripple_pool.append(entry.node)
	ripples.clear()
	for enemy in iced.keys():
		release(enemy)


# ---------------------------------------------------------------- bullet time

func _build_bullet_looks() -> void:
	slug_mesh = CapsuleMesh.new()
	slug_mesh.radius = 0.075
	slug_mesh.height = 0.42
	slug_mesh.radial_segments = 10
	slug_mesh.rings = 3
	slug_material = StandardMaterial3D.new()
	slug_material.albedo_color = Color(1.0, 0.8, 0.42)
	slug_material.metallic = 0.85
	slug_material.roughness = 0.25
	slug_material.emission_enabled = true
	slug_material.emission = Color(1.0, 0.72, 0.3)
	slug_material.emission_energy_multiplier = 3.2
	slug_hot = slug_material.duplicate() as StandardMaterial3D
	slug_hot.albedo_color = Color(1.0, 0.55, 0.15)
	slug_hot.emission = Color(1.0, 0.42, 0.06)
	slug_hot.emission_energy_multiplier = 4.0
	ripple_mesh = TorusMesh.new()
	ripple_mesh.inner_radius = 0.105
	ripple_mesh.outer_radius = 0.115
	ripple_mesh.rings = 32
	ripple_mesh.ring_segments = 6


## Each round in flight shows as a brass slug pushing rings of air behind it, Matrix style.
func _tend_bullets(delta: float) -> void:
	var seen := {}
	if slow_blend > 0.05 and not run.ended:
		for projectile in run.projectiles:
			if run.is_rocket_round(projectile):
				continue
			seen[projectile] = true
			var entry: Array = slugs.get(projectile, [])
			if entry.is_empty():
				entry = [_take_slug(projectile.dragon), 0.0]
				slugs[projectile] = entry
			var slug: MeshInstance3D = entry[0]
			var heading: Vector3 = projectile.direction
			var axis := _along(heading)
			var size := 1.0 if projectile.pellet_count == 1 else 0.7
			slug.global_transform = Transform3D(axis.scaled(Vector3.ONE * size), projectile.position)
			entry[1] = float(entry[1]) - delta
			if float(entry[1]) <= 0.0 and (projectile.pellet_count == 1 or projectile.pellet % 3 == 0):
				entry[1] = RIPPLE_EVERY
				_ripple(projectile.position - heading * 0.2, axis)
	for projectile in slugs.keys():
		if not seen.has(projectile):
			var slug: MeshInstance3D = slugs[projectile][0]
			slug.visible = false
			slug_pool.append(slug)
			slugs.erase(projectile)
	for index in range(ripples.size() - 1, -1, -1):
		var entry: Dictionary = ripples[index]
		entry.age = float(entry.age) + delta
		var node: MeshInstance3D = entry.node
		var share: float = float(entry.age) / RIPPLE_LIFE
		if share >= 1.0:
			node.visible = false
			ripple_pool.append(node)
			ripples.remove_at(index)
			continue
		node.scale = Vector3.ONE * (0.8 + 6.5 * sqrt(share))
		# Rings fade in behind the slug, widen and thin out into the air.
		var color := Color(0.8, 1.0, 0.88, 0.34 * smoothstep(0.0, 0.08, share) * pow(1.0 - share, 2.0))
		(node.material_override as StandardMaterial3D).albedo_color = color


## A basis whose Y runs along `heading`: capsules and tori stand on their Y axis.
func _along(heading: Vector3) -> Basis:
	var up := Vector3.UP if absf(heading.y) < 0.95 else Vector3.FORWARD
	return Basis.looking_at(heading, up) * Basis(Vector3.RIGHT, -PI * 0.5)


func _take_slug(hot: bool) -> MeshInstance3D:
	var slug: MeshInstance3D
	if slug_pool.is_empty():
		slug = MeshInstance3D.new()
		slug.mesh = slug_mesh
		slug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(slug)
	else:
		slug = slug_pool.pop_back()
	slug.material_override = slug_hot if hot else slug_material
	slug.visible = true
	return slug


func _ripple(at: Vector3, axis: Basis) -> void:
	if ripples.size() >= RIPPLE_CAP:
		return
	var node: MeshInstance3D
	if ripple_pool.is_empty():
		node = MeshInstance3D.new()
		node.mesh = ripple_mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.no_depth_test = false
		node.material_override = material
		add_child(node)
	else:
		node = ripple_pool.pop_back()
	node.global_transform = Transform3D(axis, at)
	node.scale = Vector3.ONE
	node.visible = true
	ripples.append({"node": node, "age": 0.0})


func _play(stream: AudioStream, volume: float) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume
	add_child(player)
	player.play()
	player.finished.connect(player.queue_free)


# ---------------------------------------------------------------- looks

func _icon_texture(kind: int) -> Texture2D:
	var view := SubViewport.new()
	view.size = Vector2i(192, 192)
	view.transparent_bg = true
	# Drawn for a few frames, then frozen: the texture keeps the last frame.
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var canvas := IconCanvas.new()
	canvas.id = IDS[kind]
	canvas.tint = COLORS[kind]
	canvas.size = Vector2(192, 192)
	view.add_child(canvas)
	add_child(view)
	icon_views.append(view)
	return view.get_texture()


# Count drawn frames (not seconds: the warm-up's first frame is long), then freeze the icons.
func _icon_frame_drawn() -> void:
	icon_frames += 1
	if icon_frames < 8:
		return
	for view in icon_views:
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	RenderingServer.frame_post_draw.disconnect(_icon_frame_drawn)


class IconCanvas extends Control:
	var id := ""
	var tint := Color.WHITE

	func _draw() -> void:
		var center := size * 0.5
		draw_circle(center, size.x * 0.47, Color(0.06, 0.07, 0.09, 0.92))
		draw_arc(center, size.x * 0.45, 0.0, TAU, 64, tint, size.x * 0.035, true)
		PerkIcons.draw(self, id, center, size.x * 0.3, Color(1.0, 1.0, 1.0).lerp(tint, 0.35))


class Tray extends Control:
	var owner_ups: Node

	func _draw() -> void:
		var shown := 0
		for kind in owner_ups.timers.size():
			if owner_ups.timers[kind] > 0.0:
				shown += 1
		var x := size.x - shown * 58.0 + 8.0
		for kind in owner_ups.timers.size():
			var left: float = owner_ups.timers[kind]
			if left <= 0.0:
				continue
			var color: Color = COLORS[kind]
			var center := Vector2(x + 25.0, 25.0)
			draw_circle(center, 24.0, Color(0.05, 0.06, 0.08, 0.85))
			draw_arc(center, 23.0, -PI * 0.5, -PI * 0.5 + TAU * left / DURATIONS[kind], 40, color, 3.5, true)
			PerkIcons.draw(self, IDS[kind], center, 14.0, Color.WHITE.lerp(color, 0.35))
			draw_string(ThemeDB.fallback_font, Vector2(x, 62.0), "%d" % ceili(left), HORIZONTAL_ALIGNMENT_CENTER, 50.0, 13, color)
			x += 58.0


func _coin_material(color: Color) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	made.albedo_color = color.darkened(0.55)
	made.metallic = 0.8
	made.roughness = 0.3
	made.emission_enabled = true
	made.emission = color
	made.emission_energy_multiplier = 0.8
	return made


func _face_material(icon: Texture2D) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	made.albedo_texture = icon
	made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	made.cull_mode = BaseMaterial3D.CULL_BACK
	return made


func _halo_material(color: Color) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = HALO_SHADER
	made.set_shader_parameter("color", color)
	return made


func _halo_ring(color: Color) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	made.albedo_color = color
	made.emission_enabled = true
	made.emission = color
	return made


func _shield_material() -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = SHIELD_SHADER
	return made


const HALO_SHADER := preload("res://game/power_up_halo.gdshader")
const SHIELD_SHADER := preload("res://game/power_up_shield.gdshader")
const ICE_SHADER := preload("res://game/power_up_ice.gdshader")
const SICK_SHADER := preload("res://game/power_up_sick.gdshader")


func _exit_tree() -> void:
	if RenderingServer.frame_post_draw.is_connected(_icon_frame_drawn):
		RenderingServer.frame_post_draw.disconnect(_icon_frame_drawn)
