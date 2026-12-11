extends Node
# Tour of every survival map: start a run on it, let the world stream, walk the player
# a long way through it, take screenshots, and log frame times and chunk counts.
var out := ""
var ids: PackedStringArray
var index := -1
var main
var r
var frames := 0
var worst := 0.0
var total := 0.0
var last := 0
var walked := 0.0
var heading := Vector3(0.09, 0, -0.035)

func _ready():
	# The game pauses itself when its window loses focus (main.gd, FOCUS_OUT). A test window
	# opened behind another one would stop there, so the harness keeps running and resumes.
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var only := OS.get_environment("MAPS")
	ids = preload("res://game/world_maps.gd").ids() if only == "" else PackedStringArray(only.split(","))
	call_deferred("next_map")

func next_map():
	if main != null:
		print("MAP %s frames %d avg %.2f ms worst %.1f ms chunks %d props %d walked %.0f m enemies %d" % [ids[index], frames, total / maxi(frames, 1), worst, (r.world.chunks.size() if r.world else 0), r.props.props.size(), walked, r.enemies.size()])
		main.free()
		main = null
	index += 1
	if index >= ids.size():
		print("MAPS_DONE")
		get_tree().quit(0)
		return
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	main.map_id = ids[index]
	var t0 := Time.get_ticks_usec()
	main._start()
	r = main.run
	print("MAP %s start %.0f ms" % [ids[index], (Time.get_ticks_usec() - t0) / 1000.0])
	r.immunity = 0.0
	r.wave_delay = 999.0
	frames = 0
	worst = 0.0
	total = 0.0
	walked = 0.0
	heading = Vector3(0.09, 0, -0.035)
	last = Time.get_ticks_usec()

func _process(_d):
	if main != null and main.game_paused:
		main._resume()
		print("FOCUS_PAUSE resumed")
	if r == null: return
	var now := Time.get_ticks_usec()
	var ms := (now - last) / 1000.0
	last = now
	frames += 1
	if frames < 6 or frames % 100 == 0: print("FRAME ", frames, " ", ms)
	if frames > 20:
		worst = maxf(worst, ms)
		total += ms
	r.immunity = 0.0
	r.wave_delay = 999.0
	r.player.hp = 100
	# Walk east-north-east through the world, steering with the player's own movement.
	if frames > 30 and frames < 560:
		var before: Vector3 = r.player.position
		r._move_in_arena(r.player, heading, 0.5)
		var step: float = r.player.position.distance_to(before)
		walked += step
		# Blocked by a car or a fence: turn and keep walking, like a player would.
		if step < heading.length() * 0.3:
			heading = heading.rotated(Vector3.UP, 1.1)
		r.player.reset_physics_interpolation()
	if frames == 25: snap("a")
	if frames == 300: snap("b")
	if frames == 560: snap("c")
	if frames == 640:
		# A borderless map must have let the player walk well past the old arena edge.
		if r.world != null and walked < 30.0:
			print("FAIL %s walk blocked at %.0f m" % [ids[index], walked])
		next_map()

func snap(tag: String):
	if OS.get_environment("NOSNAP") == "1": return
	print("SNAP ", tag)
	if r != null:
		get_viewport().get_texture().get_image().save_png(out + "/" + ids[index] + "_" + tag + ".png")
