extends Node
var r
var enemy
var frame := 0
var ready_to_record := false
var title := Label.new()
func _ready(): call_deferred("setup")
func setup():
	var main=load("res://game/main.tscn").instantiate()
	add_child(main)
	main.map_id = "classic"  # regression checks run on the bounded arena
	main._start()
	r=main.run
	r.set_physics_process(false)
	r.random.seed=52
	r.player.position=Vector3(2,0,4)
	r.player.rotation.y=0.0
	r._spawn_enemy()
	enemy=r.enemies.back()
	enemy.position=Vector3(2,0,-1.3)
	enemy.rotation.y=PI
	for label in enemy.find_children("*","Label3D",true,false):label.hide()
	r.camera.size=5.8
	var center=Vector3(2,0.85,1.2)
	r.camera.position=center+Vector3(8,5,3)
	r.camera.look_at(center)
	for layer in r.find_children("*","CanvasLayer",true,false):layer.hide()
	var overlay:=CanvasLayer.new()
	overlay.layer=20
	add_child(overlay)
	overlay.add_child(title)
	title.position=Vector2(22,18)
	title.add_theme_font_size_override("font_size",18)
	title.add_theme_constant_override("outline_size",5)
	title.text="AK-47  /  Mermi izi"
	r._set_weapon(1)
	ready_to_record=true
func _process(delta):
	if not ready_to_record:return
	frame+=1
	if is_instance_valid(enemy) and r.enemies.has(enemy):
		var torso=enemy.zombie_rig.torso_segment()
		var at=torso[0].lerp(torso[1],0.12)
		r.aiming_at_cursor=true
		r.aiming_at_empty_space=false
		r.aim=Vector3.FORWARD
		r.cursor_target=at
		r.player.mocap.move(Vector3.ZERO,false,delta)
		r._aim_weapon()
		if frame in [32,109]:
			r._fire()
			print("SHOT ",frame," aim ",r.projectiles[0].direction," enemy ",at," origin ",r._weapon_muzzle())
	if frame==76:
		r._set_weapon(0)
		title.text="Pompalı  /  Saçma izleri"
	if frame>=110:
		var target=Vector3(2,0.52,-1.35)
		var weight=clampf((frame-110)/38.0,0,1)
		weight=smoothstep(0,1,weight)
		var focus=Vector3(2,0.85,1.2).lerp(target,weight)
		r.camera.size=lerpf(5.8,3.7,weight)
		r.camera.position=focus+Vector3(8,5,3)
		r.camera.look_at(focus)
	if frame==151:title.text="Yaradan akış  /  Atış sonrası"
	r._process_projectiles(delta)
	r._advance_shotgun_cycle(delta)
	r._process_effects(delta)
	r.projectile_fx.advance(delta)
	if frame==210:
		print("MOVIE corpses=",r.corpses.size()," splits=",r.corpses.filter(func(c):return c.get_script()==preload("res://game/waist_split.gd")).size()," kills=",r.kill_count)
	if frame>=225:get_tree().quit()
