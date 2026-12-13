extends Node
# AK-47 sound: the owner's two recordings, untouched. A tap plays the single shot; held fire runs
# the full-auto take, looping its middle; letting go jumps to the take's own ending.
var main
var r
var out := ""
var clock := 0.0
var started := false
var fails := 0
var events := {}
var max_hold_position := 0.0
var tail_seen := false
var hold_shots := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1000
	call_deferred("go")

func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func go() -> void:
	out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main.mode = "survival"
	main.map_id = "dust"
	main._start()
	r = main.run
	r.wave_delay = 999.0
	r.power_ups.auto_spawn = false
	r._set_weapon(1)
	for path in [r.AK_SINGLE, r.AK_AUTO]:
		var stream := load(path) as AudioStreamMP3 if ResourceLoader.exists(path) else AudioStreamMP3.load_from_file(path)
		check(stream != null and stream.data == FileAccess.get_file_as_bytes(path), "%s plays the file byte for byte" % path)
	check((r.shot_voices[1].stream as AudioStreamMP3).data == FileAccess.get_file_as_bytes(r.AK_SINGLE), "the rifle voice holds the single shot")
	check((r.ak_auto_voice.stream as AudioStreamMP3).data == FileAccess.get_file_as_bytes(r.AK_AUTO), "the auto voice holds the full-auto take")
	check(r.shot_voices[1].volume_db == 0.0 and r.ak_auto_voice.volume_db == 0.0 and r.shot_voices[1].pitch_scale == 1.0 and r.ak_auto_voice.pitch_scale == 1.0, "no gain or pitch on either")
	check(r.shot_voices[1].bus == &"Master" and r.ak_auto_voice.bus == &"Master" and AudioServer.get_bus_effect_count(0) == 0, "no bus effects")
	started = true

func _once(name: String, when: float) -> bool:
	if clock >= when and not events.has(name):
		events[name] = true
		return true
	return false

func _process(delta: float) -> void:
	if not started:
		return
	clock += delta
	r.player.hp = 100
	r.ammo[r.loadout] = 30
	get_viewport().warp_mouse(r.camera.unproject_position(r.player.position + Vector3(0, 1, -8)))
	if _once("tap", 0.8):
		Input.action_press("fire")
	if _once("tap_up", 0.82):
		Input.action_release("fire")
	if _once("tap_check", 1.0):
		check(r.shots_fired == 1, "a tap fires one round (%d)" % r.shots_fired)
		check(r.shot_voices[1].playing and not r.ak_auto_voice.playing, "a tap plays the single shot only")
	if _once("hold", 2.0):
		Input.action_press("fire")
	if clock > 2.3 and clock < 4.5 and r.ak_auto_voice.playing:
		max_hold_position = maxf(max_hold_position, r.ak_auto_voice.get_playback_position())
	if _once("rate_a", 2.5):
		hold_shots = r.shots_fired
	if _once("rate_b", 4.0):
		var per_round := 1.5 / float(r.shots_fired - hold_shots)
		check(absf(per_round - 0.0936) < 0.006, "the AK fires at the recording's tempo (%.4f s a round)" % per_round)
	if _once("hold_check", 2.4):
		check(r.ak_auto_voice.playing, "held fire runs the full-auto take")
	if _once("release", 4.5):
		Input.action_release("fire")
		check(max_hold_position < r.AK_TAIL, "held fire loops the middle of the take (max %.2f s)" % max_hold_position)
	if clock > 4.5 and r.ak_auto_voice.playing and r.ak_auto_voice.get_playback_position() >= r.AK_TAIL:
		tail_seen = true
	if _once("end_check", 6.6):
		check(tail_seen, "letting go plays the take's own ending")
		check(not r.ak_auto_voice.playing, "the take ends by itself")
	if clock > 7.0:
		print("AK done fails=", fails, " shots ", r.shots_fired)
		get_tree().quit()
