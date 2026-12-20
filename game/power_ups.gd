extends Node3D

const Mix32 := preload("res://game/mix32.gd")
## Automatic tokens drop at accessible zombie deaths. The rotation survives wave changes.
## Manual spawns are separate so scripted effects never draw from the random pool.

const PerkIcons := preload("res://game/perk_icons.gd")
const Synth := preload("res://game/synth.gd")
const FireFx := preload("res://game/fire_fx.gd")

enum Kind { BULLET_TIME, SHIELD, FREEZE, DRAGON, ARTILLERY, MEND, DOUBLE_SCORE, PERK }

const IDS := ["pu_bullettime", "pu_shield", "pu_freeze", "pu_dragon", "pu_artillery", "pu_mend", "pu_double", "pu_perk"]
const NAMES := ["AĞIR ÇEKİM", "KALKAN", "TOPLU FELÇ", "EJDER NEFESİ", "TOPÇU ATEŞİ", "ŞİFA DALGASI", "ÇİFTE PUAN", "YETENEK KARTI"]
const COLORS := [Color("#8fb8ff"), Color("#5fe0ff"), Color("#bfe9ff"), Color("#ff7a2a"), Color("#ff4a4a"), Color("#52edac"), Color("#ffcc53"), Color("#ca97ff")]
const DURATIONS := [6.0, 6.0, 4.0, 10.0, 10.0, 8.0, 12.0, 0.0]
const TOKEN_LIFE := 8.0
const PICK_REACH := 1.5
const MIN_GAP := 9.0
const MAX_GAP := 15.0
const MAX_DRY_KILLS := 6
const HEAL_PER_SECOND := 5
## Enemies run at this share of real time in bullet time.
const SLOW := 0.28
## Bullet time: rounds fly this fast (m/s) so they can be watched, rockets at this share.
const BULLET_SLOW_SPEED := 17.0
const ROCKET_SLOW := 0.3
## Seconds to sink into bullet time and to come back out of it.
const SLOW_IN := 0.35
const SLOW_OUT := 0.5
const SLOW_PITCH := 0.72
const GRADE_SHADER := preload("res://game/bullet_time_grade.gdshader")
const SHIELD_RADIUS := 1.55
## Artillery: a marker every so often, the shell lands after the smoke has risen.
const SHELL_EVERY := 0.75
const SHELL_DELAY := 1.6
const SHELL_RADIUS := 3.0
const SHELL_LOOK := 2.6
# Let the off-screen breech close before the report. Markers, flight and
# damage still use SHELL_DELAY, even if real-time playback is interrupted.
const REPORT_AFTER_MARK39 := 0.64
const MARKER_COLORS := [Color(1.0, 0.25, 0.2), Color(1.0, 0.55, 0.1), Color(0.75, 0.3, 1.0), Color(0.2, 0.9, 0.45)]

var run: Node3D
var rng: RandomNumberGenerator
var tokens: Array[Dictionary] = []
var timers := PackedFloat32Array()
var drop_rng := RandomNumberGenerator.new()
var drop_delay := 0.0
var dry_kills := 0
var remaining_kinds: Array[int] = []
var last_kind := -1
# Session-only memory keeps an immediate restart from repeating the opening reward.
static var previous_opener := -1
static var previous_drop := -1
var auto_spawn := true
## 0..1: how far into bullet time the world is.
var slow_blend := 0.0
var grade: ColorRect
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
var traverse39: AudioStreamPlayer
var breech39: AudioStreamPlayer
var reports39: Array[AudioStreamPlayer] = []
var incoming39: Array[AudioStreamPlayer] = []
var incoming_takes40: Array[AudioStream] = []
var impacts39: Array[AudioStreamPlayer] = []
var impact_index39 := 0
var first_round39 := false
var volley_origin40 := 0
## Walkers held in ice: Fighter -> [shell node, seconds left or INF while the freeze lasts].
var iced := {}
var ice_mesh: CapsuleMesh


func setup(owner_run: Node3D, random: RandomNumberGenerator, hud_root: Control) -> void:
	run = owner_run
	rng = random
	timers.resize(IDS.size())
	drop_rng.seed = hash([random.seed, "power_up_drops"])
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
	tray = Tray.new()
	tray.owner_ups = self
	tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Top right: the perk tray holds the top left and the combo the middle.
	tray.anchor_left = 1.0
	tray.anchor_right = 1.0
	tray.offset_left = -344.0
	tray.offset_right = -24.0
	tray.offset_top = 12.0
	tray.offset_bottom = 60.0
	if hud_root != null:
		hud_root.add_child(tray)
	voice = AudioStreamPlayer.new()
	voice.bus = Mix32.CUES
	voice.volume_db = -6.0
	voice.max_polyphony = 3
	add_child(voice)
	# Preload the owner's separate cues once. See game/sfx/CREDITS.md.
	traverse39 = _battery_voice39("traverse", Mix32.CUES, -4.6)
	breech39 = _battery_voice39("load", Mix32.GUNS, -6.8)
	for take in ["a", "b", "c"]:
		reports39.append(_battery_voice39("report_" + take, Mix32.GUNS, -6.7))
	for take in ["a", "b"]:
		incoming39.append(_battery_voice39("incoming_" + take, Mix32.CUES, -8.0))
		impacts39.append(_battery_voice39("impact_" + take, Mix32.BLAST, -2.5, 2))
	# A second pickup can restart the volley before older shells have landed.
	# Reserve voices by serial so an old hit never stops a newer whistle.
	for i in 2:
		incoming_takes40.append(incoming39[i].stream)
		var spare := AudioStreamPlayer.new()
		spare.bus = Mix32.CUES
		spare.stream = incoming_takes40[i]
		add_child(spare)
		incoming39.append(spare)


func _battery_voice39(cue: String, bus: StringName, level: float, voices := 1) -> AudioStreamPlayer:
	var path := "res://game/gun_%s39.ogg" % cue
	var audio := AudioStreamPlayer.new()
	audio.stream = preload("res://game/asset_io.gd").sound(path)
	if audio.stream == null:
		push_warning("Missing artillery cue: " + path)
	audio.bus = bus
	audio.volume_db = level
	audio.max_polyphony = voices
	add_child(audio)
	return audio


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


## A stage can postpone a drop, never schedule one or refill the rotation.
func begin_stage() -> void:
	drop_delay = maxf(drop_delay, drop_rng.randf_range(3.0, 6.0))


func _draw_kind() -> int:
	if remaining_kinds.is_empty():
		for kind in IDS.size():
			if kind != Kind.PERK or run.perks != null:
				remaining_kinds.append(kind)
	var choices: Array[int] = []
	for kind in remaining_kinds:
		if active(kind) or kind == last_kind:
			continue
		if last_kind < 0 and (kind == previous_opener or kind == previous_drop):
			continue
		choices.append(kind)
	if choices.is_empty():
		return -1
	var chosen := choices[drop_rng.randi_range(0, choices.size() - 1)]
	remaining_kinds.erase(chosen)
	if last_kind < 0:
		previous_opener = chosen
	last_kind = chosen
	previous_drop = chosen
	return chosen


## Only a confirmed zombie death can roll. Invalid kills never spend a reward.
func on_zombie_killed(at: Vector3) -> bool:
	if not auto_spawn or run.ended or run.player.hp <= 0 or run.wave_delay > 0.0:
		return false
	if drop_delay > 0.0 or not tokens.is_empty() or run.waiting_relay or run.extracting:
		return false
	at.y = 0.0
	if not at.is_finite() or run.player.global_position.distance_squared_to(at) > 14.0 * 14.0:
		return false
	if not run.camera.is_position_in_frustum(at + Vector3.UP) or not run.can_reach_pickup(at):
		return false
	# First chance 24%, rising on dry rolls. At most five eligible misses.
	if dry_kills < MAX_DRY_KILLS - 1 and drop_rng.randf() >= 0.24 + 0.075 * dry_kills:
		dry_kills += 1
		return false
	var kind := _draw_kind()
	if kind < 0:
		return false
	dry_kills = 0
	drop_delay = drop_rng.randf_range(MIN_GAP, MAX_GAP)
	spawn(kind, at)
	return true


func advance(delta: float) -> void:
	if run.ended:
		return
	drop_delay = maxf(0.0, drop_delay - delta)
	for kind in timers.size():
		if timers[kind] > 0.0:
			var before := ceili(timers[kind])
			timers[kind] = maxf(0.0, timers[kind] - delta)
			if kind == Kind.MEND and run.player.hp > 0:
				var ticks := before - ceili(timers[kind])
				if ticks > 0:
					run.player.hp = mini(100, run.player.hp + HEAL_PER_SECOND * ticks)
			if timers[kind] == 0.0:
				_ended(kind)
	_tend_tokens(delta)
	_tend_ice(delta)
	_tend_shield(delta)
	_tend_artillery(delta)
	var into := active(Kind.BULLET_TIME)
	slow_blend = move_toward(slow_blend, 1.0 if into else 0.0, delta / (SLOW_IN if into else SLOW_OUT))
	AudioServer.playback_speed_scale = lerpf(1.0, SLOW_PITCH, slow_blend)
	grade.visible = slow_blend > 0.001
	(grade.material as ShaderMaterial).set_shader_parameter("amount", smoothstep(0.0, 1.0, slow_blend))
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
	run.rocket_fx.dragon_burst(at + Vector3.UP, Vector3.FORWARD, run.camera)
	grade.visible = true
	return made


## A token rises out of a flash at `at`.
func spawn(kind: int, at: Vector3) -> void:
	# Direct grants also need a walkable approach, including behind parked cars.
	if (run.glacier or run.city) and (not at.is_finite() or not run.can_reach_pickup(at)):
		return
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
	# The rotating face already identifies the pickup, even in a crowd.
	token.scale = Vector3.ONE * 0.01
	tokens.append({"node": token, "kind": kind, "age": 0.0, "spinner": spinner, "light": light, "halo": halo, "ring": ring})
	run.rocket_fx.flash(token.global_position + Vector3.UP * 1.1, COLORS[kind])
	if kind == Kind.ARTILLERY:
		_play(Synth.pick(), -15.0)
	else:
		_play(Synth.power_up_appear(), -10.5)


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
		if (age >= 0.25 and reach < PICK_REACH and run.player.hp > 0
				and (not run.glacier or run.Glacier.clear(hero, token.global_position))
				and (not run.city or run.Avenue.clear(hero, token.global_position))):
			tokens.erase(entry)
			token.queue_free()
			_activate(int(entry.kind))
		elif remaining <= 0.0:
			tokens.erase(entry)
			run.rocket_fx.flash(token.global_position + Vector3.UP * 1.1, Color(COLORS[entry.kind], 0.5))
			token.queue_free()


func _activate(kind: int) -> void:
	if kind == Kind.PERK:
		if run.perks == null:
			return
		run.perks.pending += 1
		run._show_feedback("+1 YETENEK KARTI  ·  %s ile seç" % ("Select" if run.using_pad else "Q"))
	else:
		timers[kind] = DURATIONS[kind]
		var detail: String = NAMES[kind]
		if kind == Kind.MEND:
			detail = "ŞİFA DALGASI  ·  +5 can/sn"
		elif kind == Kind.DOUBLE_SCORE:
			detail = "ZOMBİ PUANI ×2"
		run._show_feedback("%s · %d sn" % [detail, int(DURATIONS[kind])])
	# Details are printed once by _show_feedback above. The tray counts down.
	if kind != Kind.ARTILLERY:
		_play(Synth.power_up_take(), -8.5)
	match kind:
		Kind.SHIELD:
			shield.visible = true
		Kind.ARTILLERY:
			shell_clock = 0.3
			first_round39 = true
			traverse39.play()
		Kind.BULLET_TIME:
			_play(Synth.slow_down(), -12.0)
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


# This replaces the standard explosion audio only for artillery. Its tails
# overlap on the blast bus without creating a second blast or new gameplay RNG.
func artillery_impact39(center: Vector3) -> void:
	# Break up the A/B rhythm. Both recordings retain their own debris tails.
	var hit := impacts39[(impact_index39 + int(impact_index39 * 0.381966)) % impacts39.size()]
	impact_index39 += 1
	var distance := center.distance_to(run.player.global_position)
	hit.volume_db = -1.1 - clampf(distance - 4.0, 0.0, 21.0) * 0.62
	hit.pitch_scale = rng.randf_range(0.875, 1.085)
	hit.play()


# Colored smoke marks a spot; a shell whistles in and lands there.
func _tend_artillery(delta: float) -> void:
	if active(Kind.ARTILLERY):
		shell_clock -= delta
		if shell_clock <= 0.0:
			shell_clock = SHELL_EVERY
			var target := _shell_target()
			if run.tower and target.is_finite(): target=run.Tower.step(run.player.position,target)
			if target.is_finite():
				var color: Color = MARKER_COLORS[marker_index % MARKER_COLORS.size()]
				# One clear loading stroke at the start of each battery call.
				# Don't retrigger it every 750 ms over another shell's approach.
				var opening := first_round39
				if opening:
					volley_origin40 = marker_index
					breech39.play()
					first_round39 = false
				var serial := marker_index
				marker_index += 1
				# Audio perspective follows each landing, without advancing the
				# gameplay RNG or moving the projectile, warning or damage events.
				var accent := fposmod(serial * 0.618034 + target.x * 0.137 + target.z * 0.063, 1.0)
				var lead := 0.83 if opening else lerpf(0.71, 0.985, accent)
				var lag := REPORT_AFTER_MARK39 if opening else lerpf(0.21, 0.62, 1.0 - accent)
				shells.append({"at": target, "time": SHELL_DELAY, "color": color, "flight": null, "smoke": 0.0,
					"round": serial - volley_origin40, "lag": lag, "lead": lead, "accent": accent,
					"flare": _flare(target, color), "serial": serial, "reported": false, "approach": null})
	for shell in shells.duplicate():
		shell.time -= delta
		if not shell.reported and shell.time <= SHELL_DELAY - shell.lag:
			shell.reported = true
			if shell.time > 0.0:
				# The first gun is foreground. Let the descending shells and
				# ground hits take precedence over subsequent distant reports.
				var report := reports39[shell.round % reports39.size()]
				report.volume_db = -3.8 if shell.round == 0 else lerpf(-19.0, -11.0, shell.accent)
				report.pitch_scale = 1.0 if shell.round == 0 else lerpf(0.89, 1.06, shell.accent)
				report.play()
		shell.smoke -= delta
		if shell.smoke <= 0.0 and shell.time > 0.1:
			shell.smoke = 0.03
			run.rocket_fx.marker_smoke(shell.at, shell.color)
		var flare: Node3D = shell.flare
		if is_instance_valid(flare):
			(flare.get_child(1) as OmniLight3D).light_energy = 2.0 + 1.2 * sin(run.age * 23.0 + shell.at.x)
		if shell.time <= shell.lead and shell.approach == null:
			var approach := incoming39[shell.serial % incoming39.size()]
			approach.stream = incoming_takes40[shell.round % incoming_takes40.size()]
			shell.approach = approach
			var distance: float = run.player.global_position.distance_to(shell.at)
			var perspective := clampf((distance - 5.0) * 0.6, 0.0, 9.0)
			# The first whistle is clear over the gun. Let nearer strikes
			# mask the following high whistle rather than looping a siren.
			var shade := 7.0 if shell.round % 2 == 0 and shell.round % 5 != 0 else 0.0
			approach.volume_db = -4.1 if shell.round == 0 else lerpf(-15.0, -4.0, shell.accent) - perspective - shade
			if shell.time > 0.0 and approach.stream != null:
				# Start the air rush before the visible descent. Let it reach
				# the hit without pitching a short frame into a high chirp.
				var stretch := approach.stream.get_length() / maxf(shell.time, 0.64)
				approach.pitch_scale = stretch / AudioServer.playback_speed_scale
				approach.play()
		var fall := 0.55
		if shell.time <= fall and shell.flight == null:
			var from: Vector3 = shell.at + Vector3(-3.0, 24.0, 2.0)
			shell.flight = run.rocket_fx.launch(from, from.direction_to(shell.at), 1.6, _shell_body())
			# Keep this draw exactly at the original flight event.
			var flutter := rng.randf_range(-0.5, 0.5)
			if shell.approach != null:
				shell.approach.volume_db += flutter
		if shell.flight != null:
			var progress := clampf(1.0 - shell.time / fall, 0.0, 1.0)
			var from: Vector3 = shell.at + Vector3(-3.0, 24.0, 2.0)
			run.rocket_fx.move(shell.flight, from.lerp(shell.at, progress), from.direction_to(shell.at))
		if shell.time <= 0.0:
			if shell.approach != null:
				shell.approach.stop()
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
		if run.tower: return hero.rotated(Vector3.UP, (.77 if angle<PI else -.77))
		if run.glacier:
			var reach := rng.randf_range(8.0, 12.0)
			return run.Glacier.open_spot(hero, reach, angle, 0.8, Vector3.INF, SHELL_RADIUS + 1.8)
		if run.city:
			# Find a clear strip of asphalt. Skip a shell rather than slide a
			# distant point back into the player's blast radius at a corner.
			for radius in [rng.randf_range(8.0, 12.0), 6.0]:
				for i in 16:
					var spot := hero + Vector3.RIGHT.rotated(Vector3.UP, angle + TAU * i / 16.0) * float(radius)
					if run.Avenue.inside(spot, 0.8) and run.Avenue.clear(hero, spot):
						return spot.slide(Vector3.UP)
			return Vector3.INF
		return hero + Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(7.0, 12.0)
	var pick: Vector3 = candidates[rng.randi_range(0, candidates.size() - 1)]
	var aim := Vector3(pick.x, 0.0, pick.z) + Vector3(rng.randf_range(-0.6, 0.6), 0.0, rng.randf_range(-0.6, 0.6))
	if run.city:
		aim = run.Avenue.step(pick.slide(Vector3.UP), aim)
		if aim.distance_to(hero) <= SHELL_RADIUS + 1.6:
			return pick.slide(Vector3.UP)
	if run.glacier:
		# Keep scatter on the same side of the ridge as the selected enemy.
		aim = run.Glacier.step(pick, aim)
		if aim.distance_to(hero) <= SHELL_RADIUS + 1.6:
			return pick.slide(Vector3.UP)
	return aim


func clear() -> void:
	first_round39 = false
	traverse39.stop()
	breech39.stop()
	for channel in reports39 + incoming39 + impacts39:
		channel.stop()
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
	for enemy in iced.keys():
		release(enemy)


func _play(stream: AudioStream, volume: float) -> void:
	var player := AudioStreamPlayer.new()
	player.bus = Mix32.CUES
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
		var x := size.x - shown * 38.0
		for kind in owner_ups.timers.size():
			var left: float = owner_ups.timers[kind]
			if left <= 0.0:
				continue
			var color: Color = COLORS[kind]
			var center := Vector2(x + 19.0, 16.0)
			draw_circle(center, 16.0, Color(0.05, 0.06, 0.08, 0.85))
			draw_arc(center, 15.0, -PI * 0.5, -PI * 0.5 + TAU * left / DURATIONS[kind], 36, color, 2.0, true)
			PerkIcons.draw(self, IDS[kind], center, 10.0, Color.WHITE.lerp(color, 0.35))
			var label := "%d" % ceili(left)
			draw_string_outline(ThemeDB.fallback_font, Vector2(x, 44.0), label, HORIZONTAL_ALIGNMENT_CENTER, 38.0, 11, 3, Color("#0b1117"))
			draw_string(ThemeDB.fallback_font, Vector2(x, 44.0), label, HORIZONTAL_ALIGNMENT_CENTER, 38.0, 11, color)
			x += 38.0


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
	# Global pitch outlives this node on a direct return to the map picker.
	AudioServer.playback_speed_scale = 1.0
	if RenderingServer.frame_post_draw.is_connected(_icon_frame_drawn):
		RenderingServer.frame_post_draw.disconnect(_icon_frame_drawn)
