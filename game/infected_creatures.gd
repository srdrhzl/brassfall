extends Node3D
# Infected animals: fast pack hunters that run in, crouch, lunge and bite.
# Each kind is a CC0 Quaternius model (game/creatures/CREDITS.md) loaded from FBX at run
# time, so new kinds only need a model file and a row in KINDS.
const HoundPose42 := preload("res://game/hound_pose42.gd")
const ShotGeometry := preload("res://game/shot_geometry.gd")

const KINDS := {
	&"dog": {"file": "res://game/creatures/Dog.fbx", "length": 1.05, "speed": 6.1, "health": 0.40,
		"bite": 9, "reach": 2.2, "points": 0.6, "fur": Color("#4a4137"), "stride": 1.15},
	&"wolf": {"file": "res://game/creatures/Wolf.fbx", "length": 1.55, "speed": 5.5, "health": 0.80,
		"bite": 15, "reach": 2.7, "points": 1.0, "fur": Color("#585c57"), "stride": 1.6},
}
const WINDUP := 0.22
const LUNGE := 0.30
const RECOVER := 0.55
const BODY_LIMIT := 24
const LIFETIME := 14.0

enum State { CHASE, WINDUP, LUNGE, RECOVER, DEAD }

class Creature extends Node3D:
	var kind: StringName
	var hp := 1.0
	var model: Node3D
	var anim: AnimationPlayer
	var gait42 := HoundPose42.new()
	var walk_clip: StringName
	var idle_clip: StringName
	var state := 0
	var timer := 0.0
	var velocity := Vector3.ZERO
	var lunge_from := Vector3.ZERO
	var lunge_to := Vector3.ZERO
	var bitten := false
	var flank := 1.0
	var approach := .0
	var last_prey42 := Vector3.INF
	var prey_velocity := Vector3.ZERO
	var takeoff := Vector3.FORWARD
	var length := 1.0
	var height := 0.6
	var speed := 5.0
	var stagger := 0.0
	var dead_time := 0.0
	var fall_side := 1.0
	var settled := false
	var stride := 1.0


static var _templates := {}
static var _fur_shader: Shader

var living: Array[Creature] = []
var bodies: Array[Creature] = []
var random := RandomNumberGenerator.new()
# Callbacks into the run; kept as callables so this node never needs the run's script.
var bite_player: Callable
var team_target: Callable
var team_bite: Callable
var creature_killed: Callable
var body_settled: Callable
var ground_splash: Callable
var arena_step: Callable
var arena_route: Callable
var arena_clear: Callable
var arena_inside: Callable


func _ready() -> void:
	random.randomize()


static func prepare(kind: StringName) -> Dictionary:
	if _templates.has(kind):
		return _templates[kind]
	var info: Dictionary = KINDS[kind]
	var template := {}
	_templates[kind] = template
	if not FileAccess.file_exists(info.file) and not ResourceLoader.exists(info.file):
		return template
	var scene: Node3D
	if ResourceLoader.exists(info.file, "PackedScene"):
		scene = (load(info.file) as PackedScene).instantiate() as Node3D
	else:
		var document := FBXDocument.new()
		var state := FBXState.new()
		if document.append_from_buffer(FileAccess.get_file_as_bytes(info.file), "", state) != OK:
			return template
		scene = document.generate_scene(state) as Node3D
	if scene == null:
		return template
	var skeletons := scene.find_children("*", "Skeleton3D", true, false)
	var players := scene.find_children("*", "AnimationPlayer", true, false)
	if skeletons.is_empty() or players.is_empty():
		scene.free()
		return template
	# Measure the rest skeleton to scale the model to its real body length.
	var skeleton := skeletons[0] as Skeleton3D
	var low := Vector3.INF
	var high := -Vector3.INF
	for bone in skeleton.get_bone_count():
		var at := _local_point(scene, skeleton, bone)
		low = low.min(at)
		high = high.max(at)
	var model_length := maxf(0.01, high.x - low.x)
	# Keep a packed copy: a node held in a static variable would outlive the scene tree.
	for node in scene.find_children("*", "", true, false):
		node.owner = scene
	var packed := PackedScene.new()
	if packed.pack(scene) != OK:
		scene.free()
		return template
	template.scene = packed
	template.scale = float(info.length) / model_length
	template.height = maxf(0.2, (high.y - minf(0.0, low.y)) * template.scale)
	var clips := (players[0] as AnimationPlayer).get_animation_list()
	for clip in clips:
		if String(clip).ends_with("Walking"):
			template.walk = clip
		elif String(clip).ends_with("Idle"):
			template.idle = clip
	scene.free()
	return template


# Drops the cached models; the next run loads them again.
static func release() -> void:
	_templates.clear()


# Removes every animal, living or dead, without kills or score.
func clear_all() -> void:
	for creature in living + bodies:
		creature.queue_free()
	living.clear()
	bodies.clear()


static func _local_point(scene: Node3D, skeleton: Skeleton3D, bone: int) -> Vector3:
	# Model space of the imported scene root, without the scene tree.
	var chain := Transform3D.IDENTITY
	var node: Node = skeleton
	while node != null and node != scene:
		if node is Node3D:
			chain = (node as Node3D).transform * chain
		node = node.get_parent()
	return chain * skeleton.get_bone_global_rest(bone).origin


func spawn(kind: StringName, at: Vector3, facing: Vector3) -> Creature:
	if arena_inside.is_valid() and (not at.is_finite() or not arena_inside.call(at)):
		return null
	var template := prepare(kind)
	if not template.has("scene"):
		return null
	var info: Dictionary = KINDS[kind]
	var creature := Creature.new()
	creature.name = String(kind).capitalize()
	creature.kind = kind
	creature.length = info.length
	creature.height = template.height
	creature.speed = float(info.speed) * random.randf_range(0.92, 1.08)
	creature.stride = info.stride
	creature.flank = -1. if living.size()%2==0 else 1.
	creature.approach = random.randf_range(.09,.23)
	add_child(creature)
	creature.position = at
	creature.rotation.y = atan2(-facing.x, -facing.z)
	var model := (template.scene as PackedScene).instantiate() as Node3D
	# The models face +X; the game's actors face -Z.
	model.rotation.y = PI * 0.5
	model.scale = Vector3.ONE * float(template.scale)
	creature.add_child(model)
	creature.model = model
	creature.anim = model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	creature.anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	creature.walk_clip = template.get("walk", &"")
	creature.idle_clip = template.get("idle", creature.walk_clip)
	if creature.anim.has_animation(creature.walk_clip):
		creature.anim.get_animation(creature.walk_clip).loop_mode = Animation.LOOP_LINEAR
		creature.anim.play(creature.walk_clip)
		creature.anim.seek(random.randf_range(0.0, 1.5), true)
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = _fur(info.fur)
	creature.hp = 1.0
	creature.gait42.setup(creature)
	living.append(creature)
	if arena_inside.is_valid():
		creature.reset_physics_interpolation()
	return creature


func _fur(base: Color) -> ShaderMaterial:
	if _fur_shader == null:
		_fur_shader = Shader.new()
		_fur_shader.code = """
shader_type spatial;
render_mode cull_back;
uniform vec3 fur : source_color;
varying vec3 local;
float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float fur_noise(vec3 p){
	vec3 i=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	vec3 u=vec3(1,0,0),v=vec3(0,1,0),w=vec3(0,0,1);
	return mix(mix(mix(hash(i),hash(i+u),f.x),mix(hash(i+v),hash(i+u+v),f.x),f.y),
	mix(mix(hash(i+w),hash(i+w+u),f.x),mix(hash(i+w+v),hash(i+u+v+w),f.x),f.y),f.z);
}
void vertex() { local = VERTEX; }
void fragment() {
	vec3 p=local;
	p.y+=p.x*.24;
	float coat=fur_noise(p*vec3(15.,96.,71.));
	float patch=fur_noise(p*6.)*.68+fur_noise(p*17.)*.32;
	float wear=smoothstep(.60,.76,patch+.10*(coat-.5));
	vec3 color=fur*(.62+.68*coat+.27*patch);
	ALBEDO=mix(color,vec3(.155,.035,.018)*(.52+coat),wear);
	ROUGHNESS=mix(.83,.46,wear);
	EMISSION=color*.22*pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.);
}
"""
	var material := ShaderMaterial.new()
	material.shader = _fur_shader
	material.set_shader_parameter("fur", base)
	return material


func alive_count() -> int:
	return living.size()


# A pack can split up in shared-screen play. Keep one victim for both
# movement and damage within a tick, even if the lunge passes a teammate.
func advance(delta: float, prey: Vector3) -> void:
	for creature in living:
		var victim: Node3D = team_target.call(creature.position) if team_target.is_valid() else null
		_hunt(creature, delta, victim.position if victim != null else prey, victim)
		creature.gait42.track(creature, victim.position if victim != null else prey, delta)
	for index in range(bodies.size() - 1, -1, -1):
		_rot(bodies[index], delta, index)


func _bite_clear(creature: Creature, prey: Vector3) -> bool:
	# The tower also has line-of-sight limits but no inside callback.
	return not arena_clear.is_valid() or arena_clear.call(creature.position, prey)


func _hunt(creature: Creature, delta: float, prey: Vector3, victim: Node3D = null) -> void:
	if delta <= 0.: return
	var offset := (prey-creature.position).slide(Vector3.UP)
	var distance := offset.length()
	var toward := offset/distance if distance>.001 else -creature.basis.z
	var info: Dictionary = KINDS[creature.kind]
	var reach := float(info.reach)
	var side := Vector3.UP.cross(toward)*creature.flank
	# Estimate the prey's motion, rejecting teleports and a change of target.
	if creature.last_prey42.is_finite():
		var dv := (prey-creature.last_prey42).slide(Vector3.UP)/delta
		creature.prey_velocity = creature.prey_velocity.lerp(dv,1.-exp(-delta*12.)) if dv.length_squared()<144. else Vector3.ZERO
	creature.last_prey42 = prey
	creature.timer = maxf(0.,creature.timer-delta)
	creature.stagger = maxf(0.,creature.stagger-delta)
	match creature.state:
		State.CHASE:
			var direct := distance <= reach and _bite_clear(creature,prey)
			# Lead a moving target by a short step. Approach from a consistent
			# flank, then close directly. Never aim through terrain.
			var route := toward
			if not direct and arena_route.is_valid():
				var point: Vector3 = arena_route.call(creature.position,prey)
				route = (point-creature.position).slide(Vector3.UP).normalized()
			var line := route.dot(toward)>.99
			var heading := route
			if line:
				var flank_weight := smoothstep(reach,reach+3.6,distance)
				heading += side*creature.approach*flank_weight
				heading += creature.prey_velocity.slide(route)*minf(.075,.32/maxf(distance,1.))
			for other in living:
				if other==creature: continue
				var apart := (creature.position-other.position).slide(Vector3.UP)
				var gap2 := apart.length_squared()
				if gap2<1.15:
					var gap := sqrt(gap2)
					var away := apart/gap if gap>.001 else side
					heading += away*(1.08-gap)*(.58 if direct else 1.45)
			if direct: heading = heading.lerp(toward,.64)
			if heading.is_zero_approx(): heading=toward
			heading=heading.normalized()
			# The chest must turn before the dog can accelerate. Slow for
			# tight corners instead of translating sideways at full gallop.
			var steer := lerpf(10.7,4.65,clampf(creature.velocity.length()/creature.speed,0.,1.))
			_turn(creature,heading,delta,steer)
			var forward := -creature.basis.z
			var pace := creature.speed * smoothstep(-.2,.89,forward.dot(heading))
			if line: pace *= lerpf(.22,1.,smoothstep(reach-.41,reach+1.4,distance))
			if creature.stagger>0.: pace *= .23
			if direct and distance<.35+creature.length*.52: pace=0.
			var acceleration := 29. if creature.velocity.length_squared()>pace*pace else 18.
			creature.velocity = creature.velocity.move_toward(forward*pace,delta*acceleration)
			var start := creature.position
			_step(creature,creature.velocity*delta)
			creature.velocity = (creature.position-start)/delta
			if direct and forward.dot(toward)>.91 and creature.stagger<=0.:
				creature.state=State.WINDUP
				creature.timer=WINDUP
		State.WINDUP:
			creature.velocity=creature.velocity.move_toward(Vector3.ZERO,delta*22.)
			if distance>.48+creature.length*.50:
				_step(creature,creature.velocity*delta)
			_turn(creature,toward,delta,9.)
			if creature.timer<=0.:
				if not _bite_clear(creature,prey) or (-creature.basis.z).dot(toward)<.62 or distance>reach+1.32:
					creature.state=State.CHASE
					return
				var lead:= (offset+creature.prey_velocity*.13).normalized()
				creature.takeoff=toward.lerp(lead,.65).normalized() if lead.dot(toward)>.65 else toward
				var extension:=clampf((offset+creature.prey_velocity*.13).dot(creature.takeoff)-(.30+creature.length*.30),0.,reach-.23)
				creature.lunge_from=creature.position
				creature.lunge_to=creature.position+creature.takeoff*extension
				creature.state=State.LUNGE
				creature.timer=LUNGE
				creature.bitten=false
				creature.velocity=Vector3.ZERO
		State.LUNGE:
			# Once the rear paws leave the ground, the dog cannot steer.
			var phase:=1.-creature.timer/LUNGE
			var next:=creature.lunge_from.lerp(creature.lunge_to,phase*(1.5-.5*phase))
			var start:=creature.position
			_turn(creature,creature.takeoff,delta,5.5)
			_step(creature,(next-start).limit_length(1.5*delta*reach/LUNGE))
			# Don't snap past another animal if it blocked the jump.
			if (creature.position-next).length_squared()>.0004:
				creature.lunge_to=creature.position
				creature.lunge_from=creature.position
			creature.velocity=(creature.position-start)/delta
			var gap:=(prey-creature.position).slide(Vector3.UP)
			if not creature.bitten and phase>=.36 and phase<=.93 and gap.length_squared()<.95*.95 and gap.dot(-creature.basis.z)>.54*gap.length()-.06 and _bite_clear(creature,prey):
				creature.bitten=true
				if victim!=null and team_bite.is_valid():team_bite.call(victim,int(info.bite))
				elif bite_player.is_valid():bite_player.call(int(info.bite))
			if creature.timer<=0.:
				creature.state=State.RECOVER
				creature.timer=RECOVER
				if creature.bitten:creature.velocity=Vector3.ZERO
				else:creature.velocity=creature.velocity.limit_length(2.45)
		State.RECOVER:
			var phase:=1.-creature.timer/RECOVER
			# Plant the front feet, absorb momentum, then sidestep and reset.
			var reset:=side*1.17-toward*maxf(0.,1.52-distance)*1.7
			var pace:=smoothstep(.13,.38,phase)*(1.-smoothstep(.71,1.,phase))
			creature.velocity=creature.velocity.move_toward(reset*pace,delta*15.)
			_turn(creature,toward,delta,lerpf(1.3,8.,smoothstep(.08,.56,phase)))
			_step(creature,creature.velocity*delta)
			if creature.timer<=0.:
				creature.flank = -creature.flank
				creature.state=State.CHASE


func _turn(creature: Creature, direction: Vector3, delta: float, rate: float) -> void:
	if direction.length_squared() < 0.0001:
		return
	creature.rotation.y = rotate_toward(creature.rotation.y, atan2(-direction.x, -direction.z), delta * rate)


func _step(creature: Creature, amount: Vector3) -> void:
	# Limit the closing component before resolving walls, including at
	# takeoff and landing. A blocked leap stops instead of sliding sideways.
	for other in living:
		if other==creature: continue
		var away:=(creature.position-other.position).slide(Vector3.UP)
		var gap2:=away.length_squared()
		if gap2>2.56 or gap2<.000001: continue
		var gap:=sqrt(gap2)
		var normal:=away/gap
		var room:=(creature.length+other.length)*.245
		var closing:=-amount.dot(normal)
		var allowed:=maxf(0.,gap-room)
		if closing<=allowed: continue
		if creature.state==State.LUNGE:
			amount*=allowed/closing
		else:
			amount+=normal*(closing-allowed)
	var next := creature.position + amount
	if arena_step.is_valid():
		next = arena_step.call(creature.position, next)
	creature.position = next


# Speed and direction come from the displacement that survived wall collisions.
func _process(delta: float) -> void:
	for creature in living:
		creature.gait42.advance(creature,delta)


# Shots resolve against the animal's footprint: a tall ellipsoid standing on its outline, so a
# low animal is hit wherever the bullet crosses it, even fired from chest height at point blank.
# The front fifth of the body is the head.
func ray_hit(origin: Vector3, direction: Vector3, reach: float) -> Dictionary:
	var best := {}
	var nearest := reach
	for creature in living:
		var center := creature.position + Vector3.UP * 0.7
		if (center - origin).cross(direction).length_squared() > 6.0:
			continue
		var axes := creature.global_basis.orthonormalized().transposed()
		var span := ShotGeometry.ellipsoid_interval(axes * (origin - center), axes * direction,
			Vector3(creature.length * 0.24, 1.25, creature.length * 0.52))
		if span.x < nearest:
			nearest = span.x
			var entry := origin + direction * span.x
			var along := (entry - creature.position).dot(-creature.global_basis.z)
			best = {"creature": creature, "t": span.x, "exit": span.y, "head": along > creature.length * 0.30}
	return best


# Damage is a fraction of a walker's health; returns true when the hit killed it.
func hurt(creature: Creature, fraction: float, direction: Vector3, at: Vector3) -> bool:
	if creature.state == State.DEAD:
		return false
	var info: Dictionary = KINDS[creature.kind]
	creature.hp -= fraction / float(info.health)
	creature.stagger = 0.18
	creature.velocity += direction.slide(Vector3.UP) * 2.2
	if creature.state in [State.WINDUP, State.LUNGE] and creature.hp > 0.0:
		creature.state = State.RECOVER
		creature.timer = RECOVER * 0.6
	if ground_splash.is_valid():
		ground_splash.call(Vector3(at.x, 0.0, at.z), direction * 1.5)
	if creature.hp > 0.0:
		return false
	_die(creature, direction)
	return true


func blast(center: Vector3, radius: float) -> void:
	for creature: Creature in living.duplicate():
		var away := creature.position - center
		if Vector2(away.x, away.z).length() <= radius:
			if arena_clear.is_valid() and not arena_clear.call(center, creature.position):
				continue
			hurt(creature, 100.0, (away + Vector3.UP * 0.1).normalized(), creature.position)


func _die(creature: Creature, direction: Vector3) -> void:
	living.erase(creature)
	creature.state = State.DEAD
	creature.dead_time = 0.0
	creature.velocity = direction.slide(Vector3.UP) * 2.4
	creature.fall_side = 1.0 if direction.dot(creature.global_basis.x) >= 0.0 else -1.0
	creature.anim.pause()
	bodies.append(creature)
	if bodies.size() > BODY_LIMIT:
		var oldest: Creature = bodies.pop_front()
		oldest.queue_free()
	if creature_killed.is_valid():
		creature_killed.call(creature.kind, creature.position, float(KINDS[creature.kind].points))


# Topples onto its side, slides to a stop, lies there and finally sinks away.
func _rot(creature: Creature, delta: float, index: int) -> void:
	creature.dead_time += delta
	var fall := smoothstep(0.0, 0.32, creature.dead_time)
	creature.model.rotation.x = creature.fall_side * fall * PI * 0.5
	creature.model.position.y = lerpf(creature.model.position.y, creature.height * 0.12 * fall, 1.0 - exp(-delta * 12.0))
	if creature.velocity.length_squared() > 0.0004:
		_step(creature, creature.velocity * delta)
		creature.velocity = creature.velocity.move_toward(Vector3.ZERO, delta * 7.0)
	elif not creature.settled:
		creature.settled = true
		if body_settled.is_valid():
			body_settled.call(creature.position, -creature.global_basis.z)
	if creature.dead_time > LIFETIME:
		creature.position.y -= delta * 0.25
		if creature.dead_time > LIFETIME + 2.0:
			bodies.remove_at(index)
			creature.queue_free()
