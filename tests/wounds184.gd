extends Node
func _ready(): call_deferred("verify")
var failures := 0
func expect(condition: bool, title: String):
	print(("PASS " if condition else "FAIL ")+title)
	if not condition: failures+=1
func verify():
	var main=load("res://game/main.tscn").instantiate()
	add_child(main)
	main.map_id = "classic"  # regression checks run on the bounded arena
	main._start()
	var r=main.run
	r.set_physics_process(false)
	r.random.seed=19
	var fx=r.projectile_fx
	fx.random.seed=41
	fx.blood_spray(Vector3(2,1,1),Vector3.FORWARD,36,0.7)
	for tick in 240: fx.advance(1.0/120.0)
	var marks := 0
	for tile in fx.stain_tiles.values(): marks+=tile.mesh.visible_instance_count
	expect(fx.droplets.is_empty() and marks>=36,"36 airborne drops reach soil (%d marks including secondary splashes)"%marks)
	fx._grow_pool(Vector3(2,0,1),0.04)
	var pool_key=Vector2i(4,2)
	var before=fx.pools[pool_key].area
	for j in 30: fx._grow_pool(Vector3(2,0,1),0.04)
	expect(fx.pools.size()==1 and fx.pools[pool_key].area>before*4,"repeated drips expand the same pool")
	var q=r.Projectile.new()
	q.loadout=r.Loadout.HEAVY_SHOTGUN
	q.salvo=741
	q.pellet_count=8
	q.direction=Vector3.FORWARD
	r._spawn_enemy()
	var enemy=r.enemies.back()
	enemy.position=Vector3(2,0,-2)
	enemy.motion_velocity=Vector3.RIGHT*2.0
	var torso=enemy.zombie_rig.torso_segment()
	var belly=torso[0].lerp(torso[1],0.26)
	var chest=torso[0].lerp(torso[1],0.85)
	expect(r._abdominal_hit(enemy,belly) and not r._abdominal_hit(enemy,chest),"abdomen distinct from chest")
	q.shot_position=enemy.position+Vector3.BACK*15
	var entry=belly+Vector3.BACK*0.15
	var exit=belly+Vector3.FORWARD*0.18
	r._projectile_impact(q,enemy,entry,r.HitRegion.TORSO,exit)
	var corpse=r.corpses.back()
	expect(corpse.get_script()==preload("res://game/waist_split.gd"),"15 tile belly split")
	expect(corpse.halves.size()==2 and fx.wounds.size()==2,"both halves emit from waist")
	expect(fx.droplets.size()==528,"two directional sprays with amplified split volume")
	expect(fx.droplets[0].velocity.dot(q.direction)<0 and fx.droplets.back().velocity.dot(q.direction)>0,"entry and exit spray in opposite directions")
	var initial=fx.droplets.size()
	fx.advance(0.05)
	expect(fx.droplets.size()>initial,"death continues bleeding after impact")
	var legs=corpse.halves[0].get_parent()
	var top=corpse.halves[1].get_parent()
	expect(absf(top.linear_velocity.x-2.0)<0.01 and absf(legs.linear_velocity.x-2.0)<0.01,"both pieces retain the running velocity")
	var last_hand: Transform3D = corpse.links[8].global_transform
	corpse.links[8].global_position += Vector3(12,7,0)
	corpse._physics_process(1.0/60.0)
	expect(corpse.links[8].global_transform.is_equal_approx(last_hand),"runaway wrist restored before skinning")
	var moving_joints := {}
	var max_reach := 0.0
	for frame in 45:
		await get_tree().physics_frame
		for j in [2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19]:
			var parent_link: int = corpse.PARENTS[j]
			var anchor := 0 if j >= 12 and j <= 17 else 1
			max_reach=maxf(max_reach,corpse.links[j].position.distance_to(corpse.links[anchor].position))
			var start_joint: Basis = corpse.original[parent_link].basis.inverse()*corpse.original[j].basis
			var current_joint: Basis = corpse.links[parent_link].global_basis.inverse()*corpse.links[j].global_basis
			if start_joint.get_rotation_quaternion().angle_to(current_joint.get_rotation_quaternion())>0.025:
				moving_joints[j] = true
	expect(max_reach<1.65,"limbs remain attached during the fall")
	expect(moving_joints.size()==18,"all 18 joints changed relative angle during fall (%d)"%moving_joints.size())
	var ticks := 0
	while ticks<240 and corpse.quiet_time < 0.18:
		await get_tree().physics_frame
		ticks+=1
	expect(corpse.settled and corpse.quiet_time >= 0.18,"independent floor contacts and rest")
	corpse.retire()
	expect(r.remains.tiles.size()>=4,"both halves and cut surfaces archived")
	r._spawn_enemy()
	enemy=r.enemies.back()
	enemy.position=Vector3(3,0,-2)
	torso=enemy.zombie_rig.torso_segment()
	belly=torso[0].lerp(torso[1],0.26)
	q.shot_position=enemy.position+Vector3.BACK*15.1
	q.salvo+=1
	enemy.hp=1
	r._projectile_impact(q,enemy,belly,r.HitRegion.TORSO,belly+Vector3.FORWARD*0.18)
	expect(r.corpses.back().get_script()!=preload("res://game/waist_split.gd"),"outside 15 normal death")
	expect(fx.wounds.back().anchor.get_ref().get_parent() is BoneAttachment3D,"fatal wound follows skeleton")
	for profile in [r.Loadout.DOUBLE_BARREL,r.Loadout.AR,r.Loadout.PUMP]:
		r._spawn_enemy()
		enemy=r.enemies.back()
		enemy.hp=1
		torso=enemy.zombie_rig.torso_segment()
		belly=torso[0].lerp(torso[1],0.26)
		q.shot_position=enemy.position+Vector3.BACK*5
		q.salvo+=1
		q.loadout=profile
		r._projectile_impact(q,enemy,belly,r.HitRegion.TORSO,belly+Vector3.FORWARD*0.18)
		var separated=r.corpses.back().get_script()==preload("res://game/waist_split.gd")
		expect(separated==(profile==r.Loadout.PUMP),"close fatal abdomen profile "+str(r.LOADOUT_NAMES[profile]))
	main.free()
	get_tree().quit(failures)
