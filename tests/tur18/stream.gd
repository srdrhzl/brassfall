extends Node
## Deterministic border-crossing benchmark and streaming safety checks.
## godot --headless --path . res://tests/tur18/stream.tscn
## Synthetic workload: three physics calls for each displayed frame.
## Timings cover follow() / movement queries only, never GPU or whole frames.
const World := preload("res://game/endless_world.gd")
# Only obstacle weights and density affect the seeded reference routes.
const FIXTURES := [
	{"id": "industrial", "style": 1, "features": {
		"container": 3.4, "crates": 1.4, "crane": 0.35, "lamp": 1.0, "barrier": 1.2,
		"tank": 0.4, "car": 0.4, "utility": 0.6, "junk": 0.6, "tyres": 0.4}},
	{"id": "orchard", "style": 6, "density": 2.2, "features": {
		"olive": 0.6, "shrub": 1.6, "wall": 0.3, "rock": 1.1, "deadwood": 0.7}},
]
const VIEW := 46.0
const STEPS := 18
const TICKS := 3
const BASE_SEED := 4242
var fails := 0
var completed := 0
var built := 0
var disposed := 0
var fingerprint := 0


func _ready() -> void:
	call_deferred("_start")


func _check(ok: bool, what: String) -> void:
	if not ok:
		push_error("FAIL " + what)
		fails += 1


func _start() -> void:
	for fixture: Dictionary in FIXTURES:
		await _measure(fixture)
	_check(completed == 2, "both streaming cases complete")
	print("STREAM_DONE maps=%d fails=%d" % [completed, fails])
	get_tree().quit(1 if fails else 0)


func _loaded(area: Rect2, rng: RandomNumberGenerator) -> void:
	built += 1
	fingerprint = hash([fingerprint, area, rng.state])


func _released(_area: Rect2) -> void:
	disposed += 1


func _measure(fixture: Dictionary) -> void:
	var id: String = fixture.id
	built = 0
	disposed = 0
	fingerprint = 0
	var world := World.new()
	add_child(world)
	world.setup(fixture, BASE_SEED, false)
	world.chunk_loaded = _loaded
	world.chunk_unloaded = _released
	world.prebuild(Vector3(23.9, 0, 9.0), VIEW)
	_check(world.chunks.size() == 25 and world.queue.is_empty(), id + " synchronous prebuild")
	var crossings: Array[int] = []
	var max_builds := 0
	var frame_cost: Array[int] = []
	var total_builds := built
	var routes := Vector3.ZERO
	var path_cost: Array[int] = []
	var previous := Vector3(23.9, 0, 9.0)
	for step in range(1, STEPS + 1):
		var at := Vector3(step * World.CHUNK + 0.05, 0, (step / 3) * World.CHUNK + 0.15)
		# Pre-position on the old side of a seam, then cross it by a small step.
		var edge := at - Vector3(0.10, 0.0, 0.30 if step % 3 == 0 else 0.0)
		world.follow(edge, VIEW)
		_check(world.queue.is_empty(), id + " drained before crossing")
		for frame in 12:
			await get_tree().process_frame
			var prior := built
			var start := Time.get_ticks_usec()
			for tick in TICKS:
				world.follow(at, VIEW)
			var elapsed := Time.get_ticks_usec() - start
			if frame == 0:
				crossings.append(elapsed)
			frame_cost.append(elapsed)
			max_builds = maxi(max_builds, built - prior)
			for near_x in range(step - 1, step + 2):
				for near_z in range(step / 3 - 1, step / 3 + 2):
					_check(world.chunks.has(Vector2i(near_x, near_z)), id + " nearby terrain kept")
		total_builds += 9 if step % 3 == 0 else 5
		_check(world.queue.is_empty() and built == total_builds, id + " full edge after bounded catch-up")
		_check(built - disposed == world.chunks.size(), id + " chunk accounting")
		# Dense movement sample. Repeated queries must not change obstacle state.
		var origin: Array[Vector3] = []
		for i in 70:
			origin.append(at + Vector3(0.0, 0.0, 12.0 + (i % 7)).rotated(Vector3.UP, i * TAU / 70.0))
		for rep in 10:
			var query_start := Time.get_ticks_usec()
			for p in origin:
				routes += world.detour(p, at, 0.4)
				routes += world.resolve(p, p + Vector3(0.05, 0.0, -0.03), 0.4) - p
			path_cost.append(Time.get_ticks_usec() - query_start)
		previous = at
	_check(max_builds <= 1, id + " at most one background chunk per render frame")
	# Tur 17b reference totals for the same map seeds, positions and obstacle queries.
	var reference := Vector3(4508.094, 0, -1128.519) if id == "industrial" else Vector3(1927.47, 0, -4772.757)
	_check(routes.distance_to(reference) < 0.1, id + " unchanged 70-actor paths")
	# Verify no dangling collision references after streamed unloads.
	var live := {}
	for chunk in world.chunks.values():
		for obstacle in chunk.obstacles:
			live[obstacle] = true
	for bucket in world.cells.values():
		_check(not bucket.is_empty(), id + " no empty buckets")
		for obstacle in bucket:
			_check(live.has(obstacle), id + " no stale collider")
	crossings.sort()
	frame_cost.sort()
	path_cost.sort()
	print("STREAM %s built=%d max_batch=%d signature=%s route=%s crossing_p50_us=%d crossing_p95_us=%d follow_p95_us=%d route70_p50_us=%d" % [
		id, built, max_builds, fingerprint, routes, crossings[crossings.size() / 2], crossings[floori((crossings.size() - 1) * 0.95)],
		frame_cost[floori((frame_cost.size() - 1) * 0.95)], path_cost[path_cost.size() / 2]])
	# A direct relocation must synchronously cover the target and immediate neighbors.
	world.follow(previous + Vector3(240.0, 0.0, -240.0), VIEW)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			_check(world.chunks.has(world._center + Vector2i(dx, dz)), id + " relocation has immediate collisions")
	world.prebuild(previous, VIEW)
	_check(world.queue.is_empty() and world.chunks.has(Vector2i(STEPS, STEPS / 3)), id + " prebuild after jump")
	# The camera is at the low corner of this chunk. The nearest newly
	# visible edge lies to the west, 48.05 m away, not on the far side.
	for frame in 24:
		await get_tree().process_frame
		var before := built
		for tick in TICKS:
			world.follow(previous, 69.0)
		_check(built - before <= 1, id + " zoom shares the frame budget")
		if frame == 0:
			_check(world.chunks.has(world._center + Vector2i(-3, 0)), id + " nearest zoom edge first")
	_check(world.queue.is_empty() and world.chunks.size() == 49, id + " expanded view complete")
	world.queue_free()
	await get_tree().process_frame
	completed += 1
