extends RefCounted

const Mix32 := preload("res://game/mix32.gd")
## The second heartbeat. Rescue a handful of actual death rigs before they are
## archived, reverse their capture and put the same actors back into the fight.
## All timing belongs to the run's physics loop, so pause and exit need no timers.

const Synth := preload("res://game/synth.gd")
const MAX_BODIES := 5
const SECOND_BEAT := 1.16
const RISE_TIME := 1.12
const STAGGER := 0.13
const EMBER := Color("#ff6247")

var enabled := true
var active := false
var remaining: int:
	get: return _bodies.size() if active else 0
var _used_wave := -1
var _clock := 0.0
var _bodies: Array[Dictionary] = []
var _sound: AudioStreamPlayer
var _trace: Trace
static var _beat: AudioStreamWAV


class Trace extends Control:
	# A short cardiogram across the warning banner. No full-screen flash.
	var age := 0.0
	func _draw() -> void:
		var end := clampf(age / 2.10, 0.0, 1.0)
		var mid := size * Vector2(0.5, 0.31) + Vector2(0.0, 63.0)
		var alpha := 1.0 - smoothstep(1.82, 2.26, age)
		var points := PackedVector2Array()
		for i in 141:
			var x := float(i) / 140.0
			if x > end: break
			var d := x * 2.1 - 0.11
			if d > 0.58: d -= 1.16
			var peak := exp(-d * d * 650.0)
			var dip := exp(-pow(d - 0.072, 2.0) * 510.0)
			var echo := exp(-pow(d - 0.218, 2.0) * 185.0)
			points.append(mid + Vector2(284.0 * (x - 0.5), -18.0 * peak + 11.0 * dip - 4.5 * echo))
		if points.size() < 2: return
		draw_polyline(points, Color(0.09, 0.018, 0.012, 0.7 * alpha), 4.0, true)
		draw_polyline(points, Color(1.0, 0.41, 0.27, alpha), 1.8, true)
		draw_circle(points[-1], 2.6, Color(1.0, 0.81, 0.53, alpha))


func expected(run: Node) -> bool:
	return enabled and run.mode == "survival" and run.wave > 0 and run.wave % 10 == 0 and _used_wave != run.wave


func prepare(run: Node) -> void:
	# In normal play prepare is called only after the last revived enemy dies.
	_release()
	if expected(run):
		_prime_beat()


func _prime_beat() -> void:
	if _beat != null:
		return
	var samples := PackedFloat32Array()
	samples.resize(int(0.50 * Synth.RATE))
	for i in samples.size():
		var t := float(i) / Synth.RATE
		var phase := TAU * (48.0 * t + 1.30 * (1.0 - exp(-t * 27.0)))
		var body := sin(phase) + 0.42 * sin(2.0 * phase) + 0.13 * sin(4.0 * phase)
		samples[i] = body * smoothstep(0.0, 0.012, t) * exp(-t * 11.0)
	_beat = Synth._stream(samples, 0.94)


func remember(body: Node3D) -> void:
	# No archived, severed-at-the-waist, or sprite impostors. Retain at most
	# five of the normal 16 live corpse slots, never creating extra skeletons.
	var rig: Node3D = body.get("_native_motion")
	if not is_instance_valid(rig) or rig.clip not in [&"death_back", &"death_hit_back", &"crawl_death", &"crawl", &"crawl_melee", &"walk_to_crawl"]:
		return
	if _bodies.size() >= MAX_BODIES:
		_restore(_bodies.pop_front())
	_bodies.append({"body": body, "life": body._lifetime, "started": false})
	body._lifetime = 24.0


func _restore(slot: Dictionary) -> void:
	if is_instance_valid(slot.body) and not slot.body.is_queued_for_deletion():
		slot.body._lifetime = slot.life


func _release() -> void:
	for slot in _bodies:
		_restore(slot)
	_bodies.clear()
	if is_instance_valid(_trace):
		_trace.queue_free()
	if is_instance_valid(_sound):
		_sound.stop()
		_sound.queue_free()
	active = false


func _valid(slot: Dictionary) -> bool:
	var body = slot.body
	return is_instance_valid(body) and not body.is_queued_for_deletion() and is_instance_valid(body._actor) and is_instance_valid(body._native_motion) and body._actor.get_parent() == body


func begin(run: Node) -> bool:
	if not expected(run):
		return false
	_used_wave = run.wave
	var limit := mini(MAX_BODIES, 2 + floori(run.wave / 10.0))
	var kept := 0
	for i in range(_bodies.size() - 1, -1, -1):
		var slot := _bodies[i]
		if not _valid(slot) or kept >= limit or slot.body._actor.global_position.distance_squared_to(run.player.global_position) > 400.0:
			_restore(slot)
			_bodies.remove_at(i)
			continue
		# Reserve the original visual through the warning and rise.
		slot.body._lifetime = slot.body._elapsed + 5.0
		slot.delay = SECOND_BEAT + STAGGER * kept
		kept += 1
	if _bodies.is_empty():
		return false
	active = true
	_clock = 0.0
	if run.hud_fx != null:
		run.hud_fx.wave_banner("İKİNCİ NABIZ", "Hâlâ buradalar.", EMBER)
		_trace = Trace.new()
		_trace.mouse_filter = Control.MOUSE_FILTER_IGNORE
		run.hud_fx.add_child(_trace)
		_trace.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sound = AudioStreamPlayer.new()
	_sound.bus = Mix32.CUES
	_prime_beat()
	_sound.stream = _beat
	_sound.volume_db = -7.0
	run.add_child(_sound)
	_pulse(run, false)
	return true


func hush(voices: Array) -> void:
	# CombatMusic restores the normal mix on its next advance.
	for voice in voices:
		if voice.playing:
			voice.volume_db = minf(voice.volume_db, -35.0)


func _pulse(run: Node, second: bool) -> void:
	_sound.pitch_scale = 0.89 if second else 1.0
	_sound.play()
	for slot in _bodies:
		if _valid(slot):
			run._ring(slot.body._actor.global_position, EMBER, 1.9 if second else 1.22, 0.86, 0.82)


func advance(run: Node, delta: float) -> void:
	var before := _clock
	_clock += delta
	if before < SECOND_BEAT and _clock >= SECOND_BEAT:
		_pulse(run, true)
	if is_instance_valid(_trace):
		_trace.age = _clock
		_trace.queue_redraw()
	for i in range(_bodies.size() - 1, -1, -1):
		var slot := _bodies[i]
		if not _valid(slot):
			_bodies.remove_at(i)
			continue
		var t: float = _clock - slot.delay
		if t < 0.0:
			continue
		var body = slot.body
		var rig = body._native_motion
		var anim: AnimationPlayer = rig.animation
		if not slot.started:
			slot.started = true
			body.set_process(false)
			rig.set_process(false)
			if rig.clip in [&"crawl", &"crawl_melee", &"walk_to_crawl"]:
				# Rigs without crawl_death settle with a short root roll.
				# Unroll them on the ground, keeping the current crawl pose.
				slot.roll = rig.rotation.z
				slot.height = rig.position.y
			else:
				var length: float = anim.get_animation(rig.clip).length
				slot.start = anim.current_animation_position if anim.is_playing() else length
				anim.play(rig.clip, 0.0)
			run.landing_fx.impact(body._actor.global_position)
		# Seek the skinned pose from the frame actually on screen. Previously
		# lost limbs keep their collapsed bones throughout the reverse motion.
		var weight := 1.0 - smoothstep(0.0, RISE_TIME, t)
		if slot.has("roll"):
			rig.rotation.z = slot.roll * weight
			rig.position.y = slot.height * weight
		else:
			anim.seek(slot.start * weight, true)
		for bone in rig.collapsed_bones:
			rig.skeleton.set_bone_pose_scale(bone, Vector3.ONE * 0.001)
		if t >= RISE_TIME:
			_awaken(run, body, rig)
			_bodies.remove_at(i)
	if _bodies.is_empty():
		_release()


func _awaken(run: Node, body: Node3D, rig: Node3D) -> void:
	var actor = body._actor
	actor.reparent(run, true)
	actor.reset_physics_interpolation()
	# Destroy the old presentation without baking another corpse.
	body.queue_free()
	rig.dead = false
	rig.collapse_left = 0.0
	actor.hp = maxi(1, roundi(run._walker_health() * 0.6))
	actor.damage_remainder = 0.0
	actor.swing_time = -1.0
	actor.swing_hands.clear()
	actor.attack_cooldown = 0.95
	actor.stagger = 0.0
	actor.leap_timer = 0.0
	actor.leap_prep = 0.0
	actor.leap_cooldown = 2.0
	actor.knock = Vector3.ZERO
	actor.separation_heading = Vector3.ZERO
	actor.pose_elapsed = 0.0
	# A limb detached on the fatal hit only appears on the rig's loss list.
	if rig.missing_parts.has(&"left_leg"):
		actor.missing_leg = -1
	elif rig.missing_parts.has(&"right_leg"):
		actor.missing_leg = 1
	actor.crawling = actor.missing_leg != 0
	actor.crawl_applied = actor.crawling
	rig.locomote(&"crawl" if actor.crawling else &"idle", 0.0, 0.0)
	run.enemies.append(actor)
