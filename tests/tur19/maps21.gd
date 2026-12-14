extends Node
func _ready():
	call_deferred("_go")

func _go():
	var variant = OS.get_environment("MODE21")
	var wide = variant in ["wide", "grove", "frost"]
	var hud = variant == "hud"
	var main = load("res://game/main.gd").new()
	main._bind_inputs()
	main.add_child(main.interface)
	main.add_child(main.curtain)
	main.free()
	var maps = ["grove"] if hud else (["grove","frost"] if wide else load("res://game/world_maps.gd").ids())
	if variant in ["grove", "frost"]:
		maps = [variant]
	var output = OS.get_environment("OUT21")
	for id in maps:
		var run = load("res://game/run.gd").new()
		run.mode = "survival"
		run.map_id = id
		run.cinema.quality = 2 if wide or hud else 1
		get_tree().root.add_child(run)
		if run.map_info.id != id or not run.camera.is_current():
			print("FAIL21 map or camera ",id)
			get_tree().quit(2)
			return
		if hud:
			run.random.seed = 71021
			var start = run.player.position
			var before = run.camera.position
			Input.action_press("move_left")
			for i in 31: await get_tree().physics_frame
			Input.action_release("move_left")
			for i in 810: await get_tree().physics_frame
			print("MOVED21 hero ", start, " -> ",run.player.position," camera ",before," -> ",run.camera.position," active ",run.enemies.size())
			if run.player.position.distance_to(start)<0.2 or before.distance_to(run.camera.position)<0.5 or run.enemies.is_empty():
				print("FAIL21 gameplay")
		else:
			run.wave_delay=200.0
			run.set_physics_process(false)
			if id=="grove":
				run.player.rotation.y = -0.6
				run.player.mocap.move(Vector3.ZERO,false,1.0/60)
			for item in run.find_children("*","CanvasLayer",true,false):
				if item.name != "Film":item.hide()
		for i in 9: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var frame = get_tree().root.get_texture().get_image()
		if variant in ["grove", "frost"]:
			var expected = Vector2i(1798,707 if variant == "grove" else 695)
			if frame.get_size() != expected:
				print("FAIL21 wrong frame size ",frame.get_size())
			var hero = run.camera.unproject_position(run.player.position) / get_viewport().get_visible_rect().size
			var target = Vector2(.706, .924) if variant == "grove" else Vector2(.313, .523)
			if hero.distance_to(target) > .035:
				print("FAIL21 hero framing ",hero)
			print("FRAMING ",variant," normalized player ",hero)
		var result = frame.save_png(output+"/"+id+".png")
		print("SAVED21 ",id," ",frame.get_size(), " result ",result)
		if result != OK: print("FAIL21 writing image")
		run.queue_free()
		await get_tree().process_frame
	await get_tree().create_timer(0.55).timeout
	print("OK21 ",ProjectSettings.get_setting("application/config/version"))
	get_tree().quit()
