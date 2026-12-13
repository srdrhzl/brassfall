extends Node
var output_dir := OS.get_environment("BRASSFALL_TEST_OUTPUT") if OS.has_environment("BRASSFALL_TEST_OUTPUT") else OS.get_user_data_dir()
var failures:=0
var results:=FileAccess.open(output_dir+"/v17-results.txt",FileAccess.WRITE)
func check(ok:bool,title:String):
	print(("PASS " if ok else "FAIL ")+title)
	results.store_line(("PASS " if ok else "FAIL ")+title)
	results.flush()
	if not ok: failures+=1
func _ready():call_deferred("capture")
func verify():
	var main=Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	var boxes=main.page.find_children("*","SpinBox",true,false)
	boxes[0].value=90
	check(boxes[0].value==30 and boxes[1].max_value==1,"menu limit")
	main.map_id = "classic"  # regression checks run on the bounded arena
	main._start()
	var r=main.run
	r.set_physics_process(false)
	# Round 14: the owner asked for the AK to fire at its recording's tempo (0.0936 s a round, was 1.6).
	check(is_equal_approx(r.RATE_FACTOR[r.Loadout.AR], 1.175),"AK rate matches its recording")
	check(r.final_wave==30,"last selectable wave")
	check(InputMap.has_action("crouch") and InputMap.action_get_events("crouch").size()>=2,"keyboard and controller crouch bindings")
	main._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(main.game_paused and get_tree().paused,"focus loss pauses run")
	main._resume()
	var hp=r.player.hp
	r._damage_player(4)
	r._damage_player(9)
	check(r.player.hp==hp-4,"overlapping damage respects immunity")
	r.player.hp=hp
	r.immunity=0
	for k in 90:r.casings.eject(Transform3D(Basis.IDENTITY,Vector3(1,1,1)),true,Vector3.ZERO)
	check(r.casings.rifle_pool.size()==72 and r.casings.archive.tiles.size()>0,"old brass persists without new rigid bodies")
	r.wave=30
	r._prepare_wave()
	r.wave_delay=0
	r._process_wave(60)
	check(r.wave_spawned==1,"spawn backlog spread across ticks")
	for tick in r.LIVE_LIMIT-1: r._process_wave(1.0/60)
	check(r.enemies.size()==r.LIVE_LIMIT and r.wave_spawned==r.LIVE_LIMIT,"final wave backpressure")
	for actor in r.enemies.duplicate():
		r.enemies.erase(actor)
		actor.free()
	for tick in r.LIVE_LIMIT: r._process_wave(1.0/60)
	check(r.wave_spawned==r.LIVE_LIMIT*2 and r.enemies.size()==r.LIVE_LIMIT,"deferred spawn quota retained")
	# Leave the next fixture's offscreen threat as the only living enemy.
	r.creatures.clear_all()
	for actor in r.enemies.duplicate():
		r.enemies.erase(actor)
		actor.free()
	r.wave=1
	r._prepare_wave()
	var hero=r.player.mocap
	hero.move(Vector3.ZERO,false,1.0/60,2.0)
	check(hero.turn_step and hero.clip==hero.TURN_L,"turn-in-place pack clip")
	for tick in 65: hero.move(Vector3.RIGHT*0.06,true,1.0/60)
	check(absf(hero.rotation.y)<=0.60,"running hips stay within 35 degrees")
	hero.play_shot(false)
	check(hero.kick>0.2,"animated shotgun recoil")
	r._set_weapon(1)
	r.ammo[r.loadout]=1
	r._start_reload()
	for tick in 42:
		hero.move(Vector3.ZERO,false,1.0/60)
		r._process_weapon(1.0/60)
	check(hero.reload_applied and hero.held_mag.visible,"visible reload hand and magazine")
	r._set_weapon(0)
	var water=Vector3(0,0,r.projectile_surfaces.shore_z-2.0)
	r.projectile_fx.ground_splash(water,Vector3.DOWN)
	check(r.projectile_fx.water_clouds.size()==1 and not r.projectile_fx.wet_at(water),"water disperses blood")
	for tick in 120:r.projectile_fx.advance(1.0/60)
	check(r.projectile_fx.water_clouds.is_empty(),"water clears")
	for n in 3:
		var wheel=InputEventMouseButton.new()
		wheel.pressed=true
		wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
		r._input(wheel)
	check(is_equal_approx(r.zoom_level,pow(r.ZOOM_STEP,3)),"fine zoom steps")
	r.zoom_level=1
	r._spawn_enemy()
	var coast=r.enemies.back()
	r._move_in_arena(coast,water-coast.position,0.4)
	check(coast.position.z>=r.projectile_surfaces.shore_z+0.39,"infected stays on land")
	r.enemies.erase(coast)
	coast.free()
	check(r.wagon != null,"3D wagon in arena")
	var car=r.wagon.position
	r.player.position=car+Vector3(0,0,3)
	r._move_in_arena(r.player,Vector3(0,0,-6),0.5)
	check(r.player.position.z>car.z+1.8,"player blocked")
	r.player.position=car+Vector3(0,0,4)
	r._spawn_enemy()
	var walker=r.enemies.back()
	walker.position=car+Vector3(0,0,-4)
	var clear=true
	for tick in 5400:
		r._move_enemies(1.0/60)
		clear=clear and not r._wagon_box(0.38).has_point(walker.position)
		if walker.position.distance_to(r.player.position)<1.6:break
	check(clear and walker.position.distance_to(r.player.position)<1.6,"zombie walks around wagon")
	r.enemies.erase(walker)
	walker.queue_free()
	check(r.player.mocap != null and r.player.mocap.skeleton.find_child("Orange survivor",true,false)!=null,"player outfit")
	r._spawn_enemy()
	var wounded=r.enemies.back()
	var bullet=r.Projectile.new()
	bullet.loadout=r.Loadout.AR
	bullet.salvo=20000
	bullet.pellet_count=1
	bullet.shot_position=wounded.position+Vector3.BACK*4
	bullet.direction=Vector3.FORWARD
	r._projectile_impact(bullet,wounded,r._hit_center(wounded),r.HitRegion.TORSO)
	var patch=wounded.zombie_rig.skeleton.find_child("Entry",true,false)
	check(wounded.hp>0 and patch!=null,"nonlethal shot marks survivor")
	if patch!=null:
		var before=patch.global_position
		for i in 120:
			wounded.zombie_rig.locomote(&"walk",0.4,1.0/60)
			r.projectile_fx.advance(1.0/60)
		wounded.position.x+=1.0
		check(is_instance_valid(patch) and patch.get_parent() is BoneAttachment3D and patch.global_position.distance_to(before)>0.5,"wound follows moving bone after two seconds")
	r.enemies.erase(wounded)
	wounded.queue_free()
	r.wave=15
	r._prepare_wave()
	var mutant=null
	var variants={}
	r.random.seed=815
	for k in 40:
		r._spawn_enemy()
		var actor=r.enemies.back()
		variants[actor.zombie_rig.gait_style]=true
		if actor.leaper and mutant==null:
			mutant=actor
		else:
			r.enemies.erase(actor)
			actor.free()
	check(variants.size()==5,"five mixed gait profiles")
	check(mutant!=null,"leapers mixed into wave 15")
	if mutant!=null:
		r.player.position=Vector3(2,0,4)
		mutant.position=r.player.position+Vector3(0,0,-4)
		mutant.rotation.y=PI
		r.camera.size=6.5
		r.camera.position=r.player.position+Vector3(5,4.8,4.8)
		r.camera.look_at(r.player.position+Vector3(0,0.95,-1.8))
		for layer in r.find_children("*","CanvasLayer",true,false):layer.hide()
		DirAccess.make_dir_recursive_absolute(output_dir+"/reel17")
		var locked=Vector3.ZERO
		var life=r.player.hp
		for k in 108:
			if k==12:
				check(mutant.leap_prep>0 and mutant.zombie_rig.position.y<0,"crouch warns before leap")
				locked=mutant.leap_heading
			if k>=24 and k<43:
				var step=Vector3.RIGHT*0.09
				r._move_in_arena(r.player,step,0.5)
				r.player.mocap.move(step,true,1.0/60)
			else:
				r.player.mocap.move(Vector3.ZERO,false,1.0/60)
			r._move_enemies(1.0/60)
			if k==38:
				check(mutant.zombie_rig.position.y>0.65 and mutant.leap_heading==locked,"airborne heading stays committed during dodge")
			if k==57:
				check(r.landing_fx.cursor==1 and r.player.hp==life,"landing bursts and a sidestep avoids damage")
			if k%2==0:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg(output_dir+"/reel17/%03d.jpg"%(k/2),0.82)
		r.wave_spawned=r.wave_quota
		mutant.position=r.player.position+Vector3(200,0,0)
		r._update_hunt_arrow()
		check(r.hunt_arrow.visible,"final offscreen threat points toward remaining enemy")
		mutant.position=r.player.position
		r._update_hunt_arrow()
		check(not r.hunt_arrow.visible,"marker clears when enemy returns to view")
		r.enemies.erase(mutant)
		mutant.free()
	r.wave=1
	r._prepare_wave()
	var types={}
	for k in 3:
		r._spawn_enemy()
		var e=r.enemies.back()
		var rig=e.zombie_rig
		var garment=rig.skeleton.get_child(-1)
		check(garment is MeshInstance3D and garment.mesh.get_surface_count()==1 and garment.mesh.surface_get_array_len(0)>15000 and garment.skin.get_bind_count()==20,"single skinned outfit "+str(garment.name))
		types[rig.body_type]=true
		rig.locomote(&"walk",0.4,0.1)
		rig.locomote(&"melee",0.2,0.1)
		check(rig.play_death(Vector3.FORWARD,false)>0,"outfit death animation")
		r.enemies.erase(e)
		e.queue_free()
	check(types.size()==3,"three zombie builds")
	var music=r.music
	check(music.streams.size()==4 and music.streams[0].get_length()>7 and music.streams[3].get_length()>14,"four decoded music cues")
	check(music.voices[0].volume_db<=-70 and music.active==0,"intro starts quietly")
	music.advance(0.4,1,r.player.position,[])
	check(music.gain>0 and music.target==1,"opening fade and quiet arena")
	music.voices[music.current].stop()
	music.advance(0.4,20,r.player.position,[])
	check(music.active==2 and music.voices[music.current].playing,"late wave riff transition")
	var crowd=[]
	for k in 13:crowd.append(r.player)
	music.voices[music.current].stop()
	music.advance(0.4,7,r.player.position,crowd)
	check(music.active==3 and music.target==3,"surrounded switches to intense riff")
	music.voices[music.current].stop()
	music.advance(0.4,1,r.player.position,[])
	check(music.active==1,"quiet arena returns to base riff")
	var expected=[Vector2i(10,0),Vector2i(15,0),Vector2i(25,5),Vector2i(35,10),Vector2i(50,15),Vector2i(70,30),Vector2i(80,50)]
	for num in [1,2,3,4,5,6,7,20,30]:
		r.wave=num
		r._prepare_wave()
		r.wave_delay=0
		var mix=expected[num-1] if num<=7 else Vector2i(80,50)+Vector2i(2,3)*(num-7)
		var total=mix.x+mix.y
		var counts=Vector2i.ZERO
		var paced=true
		for sec in range(1,61):
			for tick in 60: r._process_wave(1.0/60)
			paced=paced and r.wave_spawned==floori(sec*total/60.0)
			for e in r.enemies.duplicate():
				if e.sprinter:counts.y+=1
				else:counts.x+=1
				r.enemies.erase(e)
				e.queue_free()
			await get_tree().process_frame
		check(counts==mix and paced,"60 second schedule wave %d %s"%[num,counts])
	r.wave=1
	r._prepare_wave()
	r.player.position=Vector3.ZERO
	r.player.rotation.y=0
	r.aim=Vector3.FORWARD
	r._spawn_enemy()
	var front=r.enemies.back()
	front.position=Vector3(0,0,-14.0)
	r._spawn_enemy()
	var back=r.enemies.back()
	back.position=Vector3(0,0,-15)
	r._spawn_enemy()
	var side=r.enemies.back()
	side.position=Vector3(0.9,0,-14)
	r._spawn_enemy()
	var outside=r.enemies.back()
	outside.position=Vector3(0,0,-16.3)
	var q=r.Projectile.new()
	q.loadout=r.Loadout.HEAVY_SHOTGUN
	q.salvo=71
	q.pellet_count=8
	q.shot_position=Vector3.ZERO
	q.position=Vector3(0,r._hit_center(front).y,0)
	q.direction=Vector3.FORWARD
	q.segment_origin=q.position
	q.reach=30
	q.speed=100
	q.spread_applied=true
	r.projectiles.append(q)
	r._process_projectiles(0.20)
	check(not r.enemies.has(front) and not r.enemies.has(back),"shot through 14 and 15 grid")
	check(r.corpses.size()>=2,"two death visuals")
	check(r.enemies.has(side) and side.zombie_rig.missing_parts.size()>0,"adjacent limb")
	check(r.enemies.has(outside) and outside.hp>0,"outside full damage")
	for e in r.enemies.duplicate():
		r.enemies.erase(e)
		e.queue_free()
	# Infected animal packs from the earlier schedule checks are hostiles too.
	r.creatures.clear_all()
	r.score=87654321
	r.wave=30
	r._prepare_wave()
	r.wave_spawned=r.wave_quota
	r.packs_spawned=r.Survival.animal_packs(r.wave)
	r.wave_delay=0
	r.wave_clock=60
	r._process_wave(0.016)
	check(r.ended and r.wave==30,"finale")
	var story=Node.new()
	story.set_script(preload("res://game/main.gd"))
	add_child(story)
	story._brief("story",0)
	story.map_id = "classic"  # regression checks run on the bounded arena
	story._start()
	var campaign=story.run
	campaign.set_physics_process(false)
	check(not campaign.has_rifle,"story pickup starts locked")
	campaign._spawn_rifle(campaign.player.position)
	campaign._interact()
	check(campaign.has_rifle and campaign.selected_weapon==1,"interact picks up rifle")
	campaign.waiting_relay=true
	campaign.wave=int(campaign.chapter.waves)
	campaign.player.position=campaign._relay_for_wave()
	campaign._interact()
	check(campaign.extracting,"relay enables extraction")
	campaign.player.position=campaign.EXTRACTION
	campaign._interact()
	await get_tree().process_frame
	check(story.unlocked>=1 and FileAccess.file_exists(story.PROGRESS),"extraction persists progress")
	var saved=main.Survival.leaderboard()
	check(saved.any(func(entry): return int(entry.score)==87654321+main.Survival.wave_bonus(30) and int(entry.wave)==30),"finished survival score persisted")
	story.free()
	get_tree().quit(0 if failures==0 else 1)

func capture():
	var main=Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	main.map_id = "classic"  # regression checks run on the bounded arena
	main._start()
	var r=main.run
	r.set_physics_process(false)
	r.get_viewport().get_window().size=Vector2i(1100,620)
	r.camera.size=3.8
	r.camera.global_position=Vector3(0,2.6,6)
	r.camera.look_at(Vector3(0,1.24,0))
	r.player.position=Vector3(2.2,0,0)
	r.player.rotation.y=PI
	var sk=r.player.mocap.skeleton
	var skin=r.player.mocap.skeleton.find_child("Orange survivor",true,false).skin
	var transforms=[]
	for k in skin.get_bind_count():
		var t=sk.get_bone_global_pose(skin.get_bind_bone(k))*skin.get_bind_pose(k)
		transforms.append([t.basis.x.x,t.basis.x.y,t.basis.x.z,t.basis.y.x,t.basis.y.y,t.basis.y.z,t.basis.z.x,t.basis.z.y,t.basis.z.z,t.origin.x,t.origin.y,t.origin.z])
	var f=FileAccess.open(output_dir+"/pose16.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(transforms))
	f.close()
	for k in 3:
		r._spawn_enemy()
		var e=r.enemies.back()
		e.position=Vector3(-2.2+1.46*e.zombie_rig.body_type,0,0)
		e.rotation.y=PI
		e.zombie_rig.locomote(&"walk",0.18,0.32)
	for layer in r.find_children("*","CanvasLayer",true,false):layer.hide()
	for tag in r.find_children("*","Label3D",true,false):tag.hide()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output_dir+"/cast_v17.png")
	var target=r.enemies[0]
	var center=r._hit_center(target)
	r.camera.size=2.25
	r.camera.global_position=center+Vector3(0,0.65,5)
	r.camera.look_at(center)
	var shot=r.Projectile.new()
	shot.direction=Vector3.FORWARD
	shot.shot_position=center+Vector3.BACK*5
	shot.loadout=r.Loadout.AR
	shot.salvo=30000
	shot.pellet_count=1
	r._projectile_impact(shot,target,center+Vector3.BACK*0.25,r.HitRegion.TORSO)
	for tick in 180:
		target.zombie_rig.locomote(&"walk",0.4,1.0/60.0)
		r.projectile_fx.advance(1.0/60.0)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output_dir+"/wound16.png")
	# Capture the live player with the normal materials in a neutral studio.
	var landscape=r.find_child("Landscape",true,false)
	var sun=DirectionalLight3D.new()
	r.add_child(sun)
	sun.rotation_degrees=Vector3(-38,22,0)
	sun.light_energy=0.82
	var studio=Environment.new()
	studio.background_mode=Environment.BG_COLOR
	studio.background_color=Color("#eeeae8")
	studio.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	studio.ambient_light_color=Color.WHITE
	studio.ambient_light_energy=0.87
	r.camera.environment=studio
	r.camera.size=2.6
	r.camera.global_position=r.player.position+Vector3(0.22,1.34,5)
	r.camera.look_at(r.player.position+Vector3.UP*1.20)
	landscape.hide()
	for e in r.enemies:e.hide()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output_dir+"/cast_v17_studio.png")
	var specimen=MeshInstance3D.new()
	specimen.mesh=r.player.mocap.skeleton.find_child("Orange survivor",true,false).mesh
	specimen.skeleton=NodePath("")
	specimen.lod_bias=8
	r.add_child(specimen)
	specimen.position=r.player.position
	r.player.hide()
	r.camera.size=1.965
	r.camera.global_position=specimen.position+Vector3(0,0.91,5)
	r.camera.look_at(specimen.position+Vector3.UP*0.91)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output_dir+"/cast_v17_front.png")
	specimen.free()
	var hero=r.player.mocap
	var foot_min=INF
	var foot_max=-INF
	for tick in 120:
		hero.move(Vector3.FORWARD*0.021,false,1.0/60.0)
		for bone in hero.feet:
			var at=hero.skeleton.to_global(hero.skeleton.get_bone_global_pose(bone).origin)
			foot_min=minf(foot_min,at.y)
			foot_max=maxf(foot_max,at.y)
	check(is_finite(foot_min) and foot_max>foot_min+0.015,"walking ankles cycle")
	check(hero.weapon_mount.global_position.distance_to(hero.weapon_mount.get_parent().global_position)<1.0,"weapon attached during walk")
	r.player.show()
	for e in r.enemies:e.show()
	landscape.show()
	r.camera.environment=null
	sun.queue_free()
	r.camera.size=14.0
	r.camera.position=Vector3(8,12,14)
	r.camera.look_at(Vector3(0,0.65,0))
	r.player.position=Vector3(-2.0,0,3.1)
	r.player.rotation.y=0
	r.aim=Vector3.FORWARD
	r._aim_weapon()
	for e in r.enemies.duplicate(): e.position.z-=2.5
	for n in 8:
		r._spawn_enemy()
		var e=r.enemies.back()
		e.position=Vector3((n%4)*2.25-2.8,0,-3.9-float(n/4)*2.6)
	for n in 35: r._move_enemies(1.0/60.0)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output_dir+"/cast_v17_game.png")
	main.free()
	await verify()



