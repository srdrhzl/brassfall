extends Node
func _ready(): call_deferred("check_motion")
func check_motion():
	var main=load("res://game/main.tscn").instantiate()
	add_child(main)
	main.map_id = "classic"  # regression checks run on the bounded arena
	main._start()
	var r=main.run
	r.set_physics_process(false)
	r.wave=15
	r._prepare_wave()
	r.random.seed=1205
	for i in 42:
		r._spawn_enemy()
		r.enemies.back().position=Vector3(35+i,0,20)
	r.player.position=Vector3(-18,0,0)
	var target=r.enemies[0]
	target.position=Vector3(-18,0,-18)
	target.rotation.y=PI
	target.sprinter=true
	target.leaper=false
	var rig=target.zombie_rig
	if not rig.leaping_form: rig.make_leaper()
	r.camera.size=12
	r.camera.position=target.position+Vector3(0,8,8)
	r.camera.look_at(target.position+Vector3.UP)
	var hand=rig.skeleton.find_bone("RightHand")
	var previous=Vector3.ZERO
	var held=0
	var peak=0.0
	var frames=0
	var type=rig.animation.get_animation("chase_fast")
	for track in type.get_track_count():
		if str(type.track_get_path(track)).contains("RightArm"):
			print("Arm interpolation ",type.track_get_interpolation_type(track)," keys ",type.track_get_key_count(track))
	for tick in 100:
		await RenderingServer.frame_post_draw
		r._move_enemies(1.0/60.0)
		var wrist=rig.skeleton.get_bone_global_pose(hand).origin
		var change=wrist.distance_to(previous)
		if tick>=40:
			frames+=1
			if change<0.00001: held+=1
			peak=maxf(peak,change)
		previous=wrist
	print("WRIST visible=",r.camera.is_position_in_frustum(target.position+Vector3.UP)," clip=",rig.clip," held=",held,"/",frames," peak=",peak)
	main.free()
	get_tree().quit(0 if held==0 and peak<0.25 and frames==60 else 1)
