extends Node
## godot --headless --path . res://tests/tur18/blackout.tscn
const Event := preload("res://game/blackout.gd")
const World := preload("res://game/endless_world.gd")
const Maps := preload("res://game/world_maps.gd")
const DT := 1.0 / 60.0

class Session extends Node3D:
	var world := World.new()
	var player := Node3D.new()
	var relay_sound: AudioStreamPlayer
	var using_pad := false
	var mode := "survival"
	var map_id := "night"
	var wave := 3
	var wave_clock := 12.0
	var wave_delay := 0.0
	var ended := false
	var searches := 0
	var blocked := false
	var message := ""

	func _ready() -> void:
		add_child(player)
		add_child(world)
		world.setup(Maps.find("night"), 4242, false)
		world.prebuild(player.position, 12.0)
		world._update_lamps(0.0)

	func _show_feedback(note: String) -> void:
		message = note

	func can_reach_pickup(goal: Vector3) -> bool:
		searches += 1
		if blocked or searches == 1:
			return false
		var steps := ceili(player.position.distance_to(goal) / 0.4)
		for i in range(1, steps + 1):
			if not world.clear_at(player.position.lerp(goal, float(i) / steps), 0.5):
				return false
		return true

var checks := 0
var failures := 0

func _ready() -> void:
	call_deferred("_run")

func _check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL " + title)

func _run() -> void:
	_check(_sample(), "Scenario completed")
	await get_tree().process_frame
	print("BLACKOUT_DONE checks=%d fails=%d" % [checks, failures])
	get_tree().quit(1 if failures else 0)

func _sample() -> bool:
	var run := Session.new()
	add_child(run)
	var grid := run.world
	var event := Event.new()
	event.advance(run, DT)
	_check(not event.active and event.generator == null, "Disabled by default")
	event.enabled = true
	run.mode = "story"
	event.advance(run, DT)
	_check(not event.active, "Never in story")
	run.mode = "survival"
	run.map_id = "harbor"
	event.advance(run, DT)
	_check(not event.active, "Never on other maps")
	run.map_id = "night"
	run.wave = 2
	event.advance(run, DT)
	_check(not event.active, "Never on wave two")
	run.wave = 3
	run.wave_clock = 11.99
	event.advance(run, DT)
	_check(not event.active and not grid.blackout_active, "No premature outage")
	var lit := grid.lamp_lights.any(func(lamp): return lamp.visible)
	_check(lit, "Fixture starts with lit street lamps")
	run.wave_clock = 12.0
	event.advance(run, DT)
	var generator := event.generator
	_check(event.active and generator.visible and grid.blackout_active, "Outage and generator at twelve seconds")
	_check(run.searches >= 2 and run.can_reach_pickup(generator.position), "Blocked first route retried")
	_check(grid.ground_material.get_shader_parameter("grid_power") == 0.0, "Road light off")
	grid._update_lamps(2.0)
	_check(grid.lamp_lights.all(func(lamp): return not lamp.visible), "Lamp refresh stays dark")
	_check(not event.interact(run) and event.active, "No remote restore")
	run.player.position = generator.position + Vector3.RIGHT * 0.3
	run.blocked = true
	_check(not event.interact(run), "Cannot interact through obstruction")
	run.blocked = false
	_check(event.interact(run), "Close interaction restores power")
	_check(not generator.visible and not grid.blackout_active and grid.lamp_lights.any(func(lamp): return lamp.visible), "Street lamps restored")
	_check(grid.ground_material.get_shader_parameter("grid_power") == 1.0, "Road light restored")
	event.advance(run, DT)
	_check(not event.active and not event.interact(run), "Only once per wave")
	run.player.position = Vector3.ZERO
	run.wave = 6
	run.using_pad = true
	event.advance(run, DT)
	_check(event.active and generator == event.generator and event._label.text.contains("Çarpı"), "Generator reused with pad prompt")
	event.advance(run, 10.9)
	_check(event.active, "Still active before timeout")
	event.advance(run, 0.1)
	_check(not event.active and not grid.blackout_active and not generator.visible, "Automatic restoration after eleven seconds")
	run.wave = 9
	run.blocked = true
	var before := run.searches
	event.advance(run, DT)
	event.advance(run, DT)
	_check(not event.active and run.searches - before == 16, "Blocked area skips event without retrying every frame")
	run.blocked = false
	run.wave = 12
	event.advance(run, DT)
	event.enabled = false
	_check(not grid.blackout_active and not generator.visible, "Opt-out immediately restores lighting")
	event.enabled = true
	run.wave = 15
	event.advance(run, DT)
	run.ended = true
	event.advance(run, DT)
	_check(not grid.blackout_active and not generator.visible, "Run end clears the outage")
	run.ended = false
	run.wave = 18
	event.advance(run, DT)
	_check(event.active, "Leaving an active outage")
	remove_child(run)
	event.clear()
	_check(not grid.blackout_active and grid.lamp_lights.all(func(lamp): return not lamp.visible),
		"Detached world resets without trying to place lights")
	run.queue_free()
	return true
