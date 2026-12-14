extends Node
## Run with --headless --audio-driver Dummy res://tests/tur19/m4_audio.tscn.
## Set BRASSFALL_M4_SET to recorded or fallback to require that specific set.
const Run := preload("res://game/run.gd")
const STEP := 1.0 / 60.0
var checks := 0
var failures := 0


func _ready() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func _run() -> void:
	var main = preload("res://game/main.gd").new()
	main._bind_inputs()
	main.add_child(main.interface)
	main.add_child(main.curtain)
	main.free()
	var r := Run.new()
	r.mode = "survival"
	r.map_id = "harbor"
	add_child(r)
	r.set_physics_process(false)
	r.power_ups.auto_spawn = false
	r._take_rifle(r.CarrierGear.Kind.M4A1)
	r.fire_lock = false
	r.fire_delay = 0
	var bank := r.m4_audio
	var expected := OS.get_environment("BRASSFALL_M4_SET")
	var loaded := "recorded" if bank.recorded else "fallback"
	print("M4_SET ", loaded)
	check(expected.is_empty() or expected == loaded, "requested audio loaded")
	check(bank.voices.size() == 2 and bank.tap != null, "bounded voice pool")
	if bank.recorded:
		check(bank.variants.size() == 4, "four burst variants")
		var hashes := {}
		for clip in [bank.tap] + bank.variants:
			check(clip is AudioStreamWAV and clip.loop_mode == AudioStreamWAV.LOOP_DISABLED
				and clip.get_length() > 0.39 and clip.get_length() < 0.48, "single non-looping event")
			hashes[hash(clip.data)] = true
		check(hashes.size() == 5, "five distinct samples")
	else:
		check(bank.tap is AudioStreamRandomizer and bank.variants.size() == 1, "complete fallback")
	await get_tree().create_timer(0.15).timeout
	if await call("_exercise", r) != true:
		check(false, "audio scenario aborted")
	Input.action_release("fire")
	r.queue_free()
	await get_tree().process_frame
	await get_tree().create_timer(0.25).timeout
	print("M4_AUDIO_DONE checks=%d fails=%d" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _exercise(r: Run) -> bool:
	var bank := r.m4_audio
	for count in [1, 2, 12]:
		var start := r.shots_fired
		var variant := bank.next_variant
		Input.action_press("fire")
		for tick in 100:
			await get_tree().physics_frame
			var before := r.shots_fired
			var cursor := bank.current
			r._process_weapon(STEP)
			if before == r.shots_fired:
				check(cursor == bank.current, "no audio between events")
				continue
			var voice := bank.voices[bank.current]
			check(cursor != bank.current and voice.playing, "exactly one new voice per event")
			if before == start:
				check(voice.stream == bank.tap, "each new press begins with the tap")
			else:
				check(voice.stream == bank.variants[variant], "held input advances variants")
				variant = (variant + 1) % bank.variants.size()
			if r.shots_fired - start == count:
				break
		Input.action_release("fire")
		var last := bank.current
		await get_tree().physics_frame
		r._process_weapon(STEP)
		check(not bank.held and bank.voices[last].playing, "release keeps the existing decay")
		await get_tree().create_timer(0.11).timeout
		check(not bank.voices[1 - last].playing, "previous decay faded")
		await get_tree().create_timer(0.55).timeout
		check(not bank.voices[last].playing and last == bank.current, "no loop or extra stop event")
		check(r.shots_fired == start + count, "correct count after release")
		check(not r.ak_auto_voice.playing and not r.t40_voice.playing, "no other report")
		r.fire_delay = 0.0
		print("M4_SEQUENCE events=", count)
	Input.action_press("fire")
	await get_tree().physics_frame
	r._process_weapon(STEP)
	r._start_reload()
	await get_tree().physics_frame
	r._process_weapon(STEP)
	check(not bank.held, "reload ends the current sequence")
	r.reload_delay = 0.0
	r.fire_delay = 0.0
	await get_tree().physics_frame
	r._process_weapon(STEP)
	check(bank.held and bank.voices[bank.current].stream == bank.tap, "restart after reload")
	r.rifle_loadout = r.Loadout.AR
	r._set_weapon(1)
	check(not bank.held and not bank.voices[0].playing and not bank.voices[1].playing, "same-slot replacement")
	r._take_rifle(r.CarrierGear.Kind.M4A1)
	r.fire_delay = 0.0
	r._process_weapon(STEP)
	r._set_weapon(0)
	check(not bank.held and not bank.voices[0].playing and not bank.voices[1].playing, "slot switch")
	return true
