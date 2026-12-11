extends Node
# Measures what _validate_links does to a falling split body.
# "pair": the same split twice, once untouched and once with a wrist velocity spike.
# "natural N": N varied splits, counting restores that happen without injection.
const WS := preload("res://game/waist_split.gd")
var out := ""
var corpse: Node3D
var tick := 0
var rows: Array = []
var inject_tick := -1
var inject_kind := ""
var prev_stable: Array = []

var pre: Node
var why: Array = []
var shots_at: Array = []
var shot_label := ""

class Pre extends Node:
	var probe
	func _physics_process(delta):
		var c = probe.corpse
		if not is_instance_valid(c) or c.is_queued_for_deletion() or c.last_stable.size() != c.links.size(): return
		var worst := ""
		var worst_v := 0.0
		for i in c.links.size():
			var xf: Transform3D = c.links[i].global_transform
			var jump: float = xf.origin.distance_to(c.last_stable[i].origin)
			var lim: float = 0.12 + 12.0 * delta
			if jump / lim > worst_v:
				worst_v = jump / lim
				worst = "jump link%d %.3f/%.3f y=%.3f" % [i, jump, lim, xf.origin.y]
			var p: int = probe.WS.PARENTS[i]
			if p >= 0:
				var gap: float = (xf * c.child_anchor[i]).distance_to(c.links[p].global_transform * c.parent_anchor[i])
				if gap / 0.18 > worst_v:
					worst_v = gap / 0.18
					worst = "gap link%d-%d %.3f/0.18" % [i, p, gap]
		probe.why.append([worst_v, worst])

func _ready():
	process_physics_priority = 1000
	pre = Pre.new()
	pre.probe = self
	pre.process_physics_priority = -1000
	add_child(pre)
	call_deferred("run")

func half_of(i: int) -> int:
	return 0 if i == 0 or (i >= 12 and i <= 17) else 1

func gaps() -> Vector2:
	var g := Vector2.ZERO
	for i in corpse.links.size():
		var p: int = WS.PARENTS[i]
		if p < 0: continue
		var d: float = (corpse.links[i].global_transform * corpse.child_anchor[i]).distance_to(corpse.links[p].global_transform * corpse.parent_anchor[i])
		if half_of(i) == 0: g.x = maxf(g.x, d)
		else: g.y = maxf(g.y, d)
	return g

func _physics_process(_delta):
	if not is_instance_valid(corpse) or corpse.is_queued_for_deletion(): return
	# Runs after the corpse validated this tick and before the physics step.
	var restored := [true, true]
	var moved := [false, false]
	var awake := [false, false]
	for i in corpse.links.size():
		var h := half_of(i)
		if not corpse.links[i].sleeping: awake[h] = true
		if prev_stable.size() == corpse.links.size() and not corpse.last_stable[i].is_equal_approx(prev_stable[i]): moved[h] = true
	# A half counts as restored only when it was frozen and pinned to its previous pose.
	for h in 2: restored[h] = not moved[h] and awake[h] and tick > 0 and why.size() > 0 and why.back()[0] > 1.0
	var g := gaps()
	var top := -INF
	var fastest := 0.0
	for rb in corpse.links:
		top = maxf(top, rb.global_position.y)
		fastest = maxf(fastest, rb.linear_velocity.length())
	rows.append({
		"top": top,
		"fastest": fastest,
		"t": tick / float(Engine.physics_ticks_per_second),
		"spine_v": corpse.links[1].linear_velocity,
		"hips_v": corpse.links[0].linear_velocity,
		"spine_p": corpse.links[1].global_position,
		"wrist_p": corpse.links[8].global_position,
		"gap": g,
		"restored": restored,
		"why": why.back() if why.size() > 0 else [0.0, ""],
	})

	prev_stable = corpse.last_stable.duplicate()
	if tick == inject_tick:
		if inject_kind == "spike":
			corpse.links[8].linear_velocity += Vector3(0, 24, 30)
		elif inject_kind == "offset":
			corpse.links[8].global_position += Vector3(0.0, 0.0, 0.26)
	tick += 1
	if (tick - 1) in shots_at:
		var label := "%s_%s_t%03d" % [shot_label, inject_kind if inject_kind != "" else "ref", tick - 1]
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, label])

func shoot(r, enemy, distance: float, direction: Vector3, salvo: int):
	var q = r.Projectile.new()
	q.loadout = r.Loadout.HEAVY_SHOTGUN
	q.salvo = salvo
	q.pellet_count = 8
	q.direction = direction
	q.shot_position = enemy.position - direction * distance
	var torso = enemy.zombie_rig.torso_segment()
	var belly = torso[0].lerp(torso[1], 0.26)
	r._projectile_impact(q, enemy, belly - direction * 0.15, r.HitRegion.TORSO, belly + direction * 0.18)
	return r.corpses.back()

func one_split(r, at: Vector3, yaw: float, distance: float, run_v: Vector3, salvo: int, kind: String, at_tick: int, seconds: float) -> Array:
	r.random.seed = 7
	seed(11)
	r._spawn_enemy()
	var enemy = r.enemies.back()
	enemy.position = at
	enemy.rotation.y = yaw
	enemy.motion_velocity = run_v
	enemy.zombie_rig.locomote(&"walk", 0.4, 0.2)
	r.camera.size = 6.0
	r.camera.global_position = at + Vector3(1.0, 0, 0) + r.camera_offset * (6.0 / 21.0)
	for k in 2: await get_tree().physics_frame
	var dir := Vector3(sin(yaw + PI * 0.5), 0, cos(yaw + PI * 0.5))
	rows = []
	why = []
	tick = 0
	prev_stable = []
	inject_kind = kind
	inject_tick = at_tick
	corpse = shoot(r, enemy, distance, dir, salvo)
	var frames := int(seconds * Engine.physics_ticks_per_second)
	for f in frames:
		await get_tree().physics_frame
	var result := rows
	corpse.retire()
	corpse = null
	for k in 3: await get_tree().physics_frame
	return result

func fmt(v: Vector3) -> String:
	return "%.2f,%.2f,%.2f" % [v.x, v.y, v.z]

func summarize(label: String, data: Array, ref: Array) -> void:
	var events := []
	for k in data.size():
		var row = data[k]
		if row.restored[0] or row.restored[1]: events.append(k)
	print("%s restores=%d ticks=%s" % [label, events.size(), str(events.slice(0, 12))])
	for k in events.slice(0, 6):
		var before = data[maxi(k - 1, 0)]
		var row = data[k]
		var nxt = data[mini(k + 6, data.size() - 1)]
		print("    cause: %s (ratio %.2f)" % [row.why[1], row.why[0]])
		print("  t=%.3f half=%s spine_v before=%.2f m/s (horiz %.2f) at=%.2f +0.1s=%.2f | gap before upper=%.3f lower=%.3f | gap at=%.3f" % [row.t, "U" if row.restored[1] else "L", before.spine_v.length(), Vector2(before.spine_v.x, before.spine_v.z).length(), row.spine_v.length(), nxt.spine_v.length(), before.gap.y, before.gap.x, row.gap.y])
	var run_len := 0
	var longest := 0
	for row in data:
		run_len = run_len + 1 if (row.restored[0] or row.restored[1]) else 0
		longest = maxi(longest, run_len)
	print("  longest consecutive restore run = %d ticks (%.2f s)" % [longest, longest / float(Engine.physics_ticks_per_second)])
	var last = data.back()
	var maxgap := Vector2.ZERO
	for row in data: maxgap = Vector2(maxf(maxgap.x, row.gap.x), maxf(maxgap.y, row.gap.y))
	var travel: Vector3 = last.spine_p - data[0].spine_p
	var line := "  end spine travel horiz=%.2f m, final y=%.2f, max gap upper=%.3f lower=%.3f" % [Vector2(travel.x, travel.z).length(), last.spine_p.y, maxgap.y, maxgap.x]
	if ref.size() > 0:
		var dev := 0.0
		for k in mini(ref.size(), data.size()):
			dev = maxf(dev, (data[k].spine_p - ref[k].spine_p).length())
		line += ", max spine deviation from reference=%.3f m" % dev
	print(line)

func write_csv(path: String, data: Array) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_line("t,spine_vx,spine_vy,spine_vz,spine_speed,spine_x,spine_y,spine_z,gap_upper,gap_lower,restored_upper,restored_lower")
	for row in data:
		f.store_line("%.4f,%s,%.3f,%s,%.4f,%.4f,%d,%d" % [row.t, fmt(row.spine_v), row.spine_v.length(), fmt(row.spine_p), row.gap.y, row.gap.x, int(row.restored[1]), int(row.restored[0])])

func run():
	var args := OS.get_cmdline_user_args()
	out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main._start()
	var r = main.run
	r.set_physics_process(false)
	for layer in r.find_children("*", "CanvasLayer", true, false): layer.hide()
	print("PHYSICS_ENGINE ", ProjectSettings.get_setting("physics/3d/physics_engine"))
	var mode: String = args[2] if args.size() > 2 else "pair"
	var at := Vector3(-2.2, 0, 2.5)
	if mode == "pair":
		var inj := 18  # 0.30 s after the split, while both halves are still airborne
		shots_at = [17, 19, 24, 30, 54, 90, 148]
		shot_label = "a"
		var ref = await one_split(r, at, 0.0, 3.0, Vector3.ZERO, 9001, "", -1, 2.5)
		shot_label = "b"
		var ref2 = await one_split(r, at, 0.0, 3.0, Vector3.ZERO, 9002, "", -1, 2.5)
		shot_label = "c"
		var spike = await one_split(r, at, 0.0, 3.0, Vector3.ZERO, 9003, "spike", inj, 2.5)
		shots_at = []
		var offset = await one_split(r, at, 0.0, 3.0, Vector3.ZERO, 9004, "offset", inj, 2.5)
		shots_at = [17, 19, 24, 30, 60]
		shot_label = "e"
		var runner = await one_split(r, at, 0.0, 3.0, Vector3(3.5, 0, 0), 9005, "", -1, 2.5)
		shots_at = [17, 19, 24, 30, 60]
		shot_label = "d"
		var runner_spike = await one_split(r, at, 0.0, 3.0, Vector3(3.5, 0, 0), 9006, "spike", inj, 2.5)
		summarize("REFERENCE", ref, [])
		summarize("REFERENCE_REPEAT", ref2, ref)
		summarize("WRIST_SPIKE@0.30s", spike, ref)
		summarize("WRIST_OFFSET_0.26m@0.30s", offset, ref)
		summarize("RUNNING_REFERENCE", runner, [])
		summarize("RUNNING_WRIST_SPIKE@0.30s", runner_spike, runner)
		write_csv(out + "/reference.csv", ref)
		write_csv(out + "/wrist_spike.csv", spike)
		write_csv(out + "/wrist_offset.csv", offset)
		write_csv(out + "/running_reference.csv", runner)
		write_csv(out + "/running_wrist_spike.csv", runner_spike)
	else:
		var n := int(args[3]) if args.size() > 3 else 24
		var total := 0
		var airborne_fast := 0
		var trials_with := 0
		for trial in n:
			var rng := RandomNumberGenerator.new()
			rng.seed = 1000 + trial
			var dist := rng.randf_range(2.0, 15.0)
			var yaw := rng.randf_range(-PI, PI)
			var run_v := Vector3.ZERO
			if trial % 2 == 1:
				run_v = Vector3(cos(yaw), 0, -sin(yaw)) * rng.randf_range(1.5, 4.5)
			var only := int(args[4]) if args.size() > 4 else -1
			if only >= 0 and trial != only: continue
			shots_at = [24, 36, 42, 60, 120, 170] if only >= 0 else []
			shot_label = "trial%02d" % trial
			if only >= 0:
				r.camera.size = 6.0
			var data = await one_split(r, at, yaw, dist, run_v, 9100 + trial, "", -1, 3.0)
			var count := 0
			var top := -INF
			var fastest := 0.0
			var first_cause := ""
			for row in data:
				top = maxf(top, row.top)
				fastest = maxf(fastest, row.fastest)
			for k in data.size():
				var row = data[k]
				if row.restored[0] or row.restored[1]:
					count += 1
					if count > 1: continue
					first_cause = row.why[1]
					var before = data[maxi(k - 1, 0)]
					if before.spine_v.length() > 1.0: airborne_fast += 1
					print("TRIAL %d dist=%.1f run=%.1f restore t=%.3f half=%s spine_v_before=%.2f gap_before U=%.3f L=%.3f" % [trial, dist, run_v.length(), row.t, ("U" if row.restored[1] else "") + ("L" if row.restored[0] else ""), before.spine_v.length(), before.gap.y, before.gap.x])
			print("SUMMARY %d restores=%d top_link_y=%.2f fastest_link=%.1f first_cause=%s" % [trial, count, top, fastest, first_cause])
			total += count
			if count > 0: trials_with += 1
		print("NATURAL trials=%d trials_with_restore=%d restores=%d restores_while_spine_faster_than_1ms=%d" % [n, trials_with, total, airborne_fast])
	get_tree().quit()
