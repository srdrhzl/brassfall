extends RefCounted
## Short-lived perceptual memory. Each fighter owns its own Track, so despawning
## releases all its state. The storm and the plane can affect a whole group.
const Surfaces = preload("res://game/projectile_surfaces.gd")
enum Cue { APPROACH, VISION, HEARING, LURE, SEARCH, REGROUP }

class Track:
	var next := -1.0
	var until := -1.0
	var goal := Vector3.INF
	var last := Vector3.INF
	var cue := Cue.APPROACH
	var tracking := false

var enabled := false
var lure := Vector3.INF
var clarity := 1.0
var lit := false
var night := false
var report := Vector3.INF
var report_until := -1.0
var previous_shots := 0
var footsteps := 0.0
var scans := 0
var rays := 0

func advance(run) -> void:
	if not enabled: return
	night = run.flashlight != null
	lit = night and run.world.flash > 0.22 and not run.world.blackout_active
	lure = run.encounters19.lure_point()
	clarity = run.encounters19.visibility()
	if run.shots_fired > previous_shots and run.loadout != run.Loadout.SCOUT:
		report = run.player.position
		report_until = run.age + 0.48
	previous_shots = run.shots_fired
	footsteps = hearing(run.player_velocity.length(), Input.is_action_pressed("crouch"), run.player_jogging)

static func hearing(speed: float, crouch: bool, jogging: bool) -> float:
	if speed < 0.15: return 0.0
	if crouch: return 1.65
	return 14.5 if jogging else 5.2

func _visible(run, enemy, here: Vector3, leader: bool) -> bool:
	var offset: Vector3 = here - enemy.position
	var d := offset.length()
	var beam: bool = night and leader and run.flashlight.visible and run.aim.dot(-offset.normalized()) > 0.82
	var reach := (17.5 if lit or beam else (6.5 if night else 13.5)) * clarity
	if d > reach: return false
	if d > 2.1 and -enemy.basis.z.dot(offset.normalized()) < (0.05 if beam else 0.28): return false
	if d < 1.3: return true
	var eye := Vector3.UP * (0.52 if enemy.crawling else 1.33)
	var ray := PhysicsRayQueryParameters3D.create(enemy.global_position + eye, here + Vector3.UP * 1.12, Surfaces.LAYER)
	rays += 1
	return run.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func goal(run, enemy, here: Vector3) -> Vector3:
	var now: float = run.age
	var t: Track = enemy.sense
	if t == null:
		t = Track.new()
		enemy.sense = t
		t.last = here
		t.goal = here
		t.next = now + 0.012 * (enemy.pose_phase % 12)
	if now < t.next:
		return here if t.tracking else t.goal
	t.next = now + 0.17 + 0.007 * (enemy.pose_phase % 5)
	scans += 1
	t.tracking = false
	var d2: float = here.distance_squared_to(enemy.position)
	var leader := here.is_equal_approx(run.player.position)
	var noise := footsteps if leader else 4.0
	# A nearby player or the last stragglers take precedence over distractions.
	if d2 < 1.44 or (run.wave_clock >= 60.0 and run.enemies.size() <= 4):
		t.cue = Cue.REGROUP
		t.tracking = true
	elif lure.is_finite() and d2 > 9.0 and enemy.position.distance_squared_to(lure) < 19.0 * 19.0:
		t.cue = Cue.LURE
		t.goal = lure
		t.last = lure
		t.until = now + 1.7
		return t.goal
	elif _visible(run, enemy, here, leader):
		t.cue = Cue.VISION
		t.tracking = true
	elif d2 <= noise * noise or (now < report_until and enemy.position.distance_squared_to(report) < 484.0):
		t.cue = Cue.HEARING
		t.last = here if d2 <= noise * noise else report
		t.goal = t.last
		t.until = now + 3.1
		return t.goal
	elif now < t.until:
		t.cue = Cue.SEARCH
		if t.goal.distance_squared_to(enemy.position) < 1.1:
			t.goal = t.last + Vector3.RIGHT.rotated(Vector3.UP, enemy.gait + now * 1.9) * 2.3
		return t.goal
	else:
		# Resume the horde's slow approach in broad sectors, not exact tracking.
		# A full spawn budget must never leave the last unseen actors stranded.
		t.cue = Cue.APPROACH
		t.goal = here.snapped(Vector3(5, 1, 5))
		if d2 < 18.0 or run.wave_clock > 58.0:
			t.goal = here
		t.next = now + 0.46
		return t.goal
	t.last = here
	t.goal = here
	t.until = now + 3.1
	return here
