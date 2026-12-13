extends Node
const Events := preload("res://game/field_events.gd")
const Maps := preload("res://game/world_maps.gd")

class Example extends Node3D:
	var player := Node3D.new()
	var camera := Camera3D.new()
	var world = {"seed_value": 7654}
	var random := RandomNumberGenerator.new()
	var ended := false
	var mode := "survival"
	var map_id := "dust"
	func _ready() -> void:
		add_child(player)
		add_child(camera)

var checks := 0
var failures := 0

func _ready() -> void:
	call_deferred("_start")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL " + label)

func _start() -> void:
	for id in Maps.ids():
		_check(_run(id), id + " completed")
		await get_tree().process_frame
	# Allow the audio mixer to release voices from the accelerated event cycles.
	await get_tree().create_timer(0.28).timeout
	print("FIELD_EVENTS_DONE checks=%d fails=%d" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)

func _run(id: String) -> bool:
	var run := Example.new()
	add_child(run)
	run.player.position = Vector3(-4, 0, 30)
	run.map_id = id
	if id == "classic":
		run.world = null
	var fx := Events.new()
	fx.setup(run, false)
	_check(fx.rig == null, id + " effect opt-out")
	run.mode = "story"
	fx.setup(run)
	_check(fx.rig == null, id + " story unaffected")
	run.mode = "survival"
	var state := run.random.state
	fx.setup(run)
	if id == "night":
		_check(fx.rig == null, "blackout independent")
		run.queue_free()
		return true
	_check(not fx.rig.visible and fx.wait > 7, id + " starts inactive")
	var count := run.get_child_count()
	var original := fx.gust
	fx.advance(run, fx.wait + 0.05)
	_check(fx.elapsed >= 0.0 and fx.rig.visible and fx.gust.emitting, id + " event plays")
	_check(fx.motor.playing and fx.gust.amount <= 160, id + " budget and audio")
	_check((fx.shadow != null) == (id == "harbor"), id + " cargo only in harbor")
	var start := fx.rig.position
	fx.advance(run, 2.2)
	_check(fx.rig.position.distance_to(start) > 10.0, id + " sweep moves")
	if id == "harbor":
		_check(fx.shadow.multimesh.instance_count == 3 and fx.shadow_ink.albedo_color.a > 0.3, "harbor cargo fades in")
	fx.advance(run, 1.6)
	_check(not fx.gust.emitting and fx.rig.visible, id + " trail clears before end")
	fx.advance(run, 3.0)
	_check(fx.elapsed < 0.0 and not fx.rig.visible and not fx.motor.playing, id + " idle again")
	for cycle in 5:
		fx.wait = 0
		fx.advance(run, 0.1)
		fx.advance(run, 5.0)
	_check(fx.gust == original and run.get_child_count() == count, id + " reuses nodes")
	_check(run.random.state == state and run.player.position == Vector3(-4,0,30), id + " gameplay unaffected")
	fx.wait = 0
	fx.advance(run, 0.1)
	run.ended = true
	fx.advance(run, 0.1)
	_check(not fx.rig.visible and not fx.motor.playing, id + " end cleanup")
	fx.setup(run, false)
	_check(fx.rig == null and fx.motor == null, id + " can disable after setup")
	run.queue_free()
	return true
