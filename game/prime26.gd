extends RefCounted
## Runs while the real map is opaque under the loading curtain. Exercise
## the same scene/shadow/material combinations as gameplay with no game ticks.
static func prepare(r, label:Label, title:String) -> void:
	var tree:SceneTree=r.get_tree()
	var saved_text:=label.text
	var initial_slot:int=r.selected_weapon
	var initial_loadout:int=r.loadout
	var at:Vector3=r.player.position+Vector3.UP*1.45
	var camera:Camera3D=r.camera
	var eye:=camera.position
	var start:=Time.get_ticks_msec()
	var fx=r.projectile_fx
	var gun=r.gun_vfx
	var weather=r.field_events
	var trails:=[]
	var air_seed:int=r.rocket_fx.breath_rng.state
	var impact_seed:int=fx.impacts.rng.state
	var smoke_seed:int=gun.smoke_random.state
	var rng_state:int=r.random.state
	label.text=title+"\nIşık ve gölgeler"
	await RenderingServer.frame_post_draw
	await tree.process_frame
	var home:=r.player.position as Vector3
	if r.grove:
		camera.position=home+r.camera_offset+Vector3(0,0,-3.1)
		r.Grove.Meadow.follow_walker(home)
	if r.frost or r.court != null:r._advance_terrain26(0.)
	# Use the same shadow flags, mesh resources and material variants as live casings.
	var samples:=Node3D.new()
	r.add_child(samples)
	# The spark's lit emissive surface and level-up geometry use different
	# shader variants with and without the blast light on the actual map.
	var spark: MeshInstance3D = r._mesh(samples,r.box_geometry,at,Vector3(.028,.028,.15),r._material(Color("#ffb965"),true))
	spark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tube:=CylinderMesh.new()
	tube.cap_top=false
	tube.cap_bottom=false
	var pillar: MeshInstance3D = r._mesh(samples,tube,at,Vector3.ONE,r._glow_material(Color("#ffc46a"),.32))
	pillar.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow:=OmniLight3D.new()
	glow.light_color=Color("#ffcf7a")
	glow.light_energy=2.6
	glow.omni_range=6.
	glow.position=at
	samples.add_child(glow)
	glow.hide()
	var dummy=r._create_fighter(false,false,1)
	dummy.position=home+Vector3.FORWARD
	dummy.reset_physics_interpolation()
	var body=r.DeathVisual.spawn(samples,dummy,camera,false,Vector3.RIGHT,dummy.position,-1,r.random,0,dummy.zombie_rig)
	body._process(.03)
	var pressure: float = r.combat_glow.get("_pressure")
	r.combat_glow.impact(home,Vector3.UP,&"stone")
	for mesh in [r.casings.shotgun_mesh,r.casings.rifle_mesh,r.casings.shadow_mesh]:
		var model:=MeshInstance3D.new()
		model.mesh=mesh
		model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		samples.add_child(model)
		model.global_position=at
		model.reset_physics_interpolation()
	var sample=r._create_fighter(true,false,1)
	sample.position=home+Vector3(2.5,0,0)
	sample.reset_physics_interpolation()
	if sample.zombie_rig!=null:
		sample.zombie_rig.locomote(&"walk",.5,.13)
		sample.zombie_rig.mark_entry(at+Vector3.RIGHT*2.5,Vector3.RIGHT,r.HitRegion.TORSO)
	# Late waves add animals, a leader and archived pose batches with different
	# materials. Show them under real lights without touching the live lists.
	if sample.zombie_rig!=null:
		var preview:=preload("res://game/boss19.gd").new()
		preview.role=5
		preview._ink=Color("#ff6d83")
		preview._carapace(sample.zombie_rig.skeleton)
		preview._circle(sample,preview._ink,.74,.055)
		var posed:=MultiMesh.new()
		posed.transform_format=MultiMesh.TRANSFORM_3D
		posed.mesh=BoxMesh.new()
		posed.instance_count=1
		posed.set_instance_transform(0,Transform3D.IDENTITY)
		var tile:=MultiMeshInstance3D.new()
		tile.multimesh=posed
		tile.material_override=sample.zombie_rig.outfit.mesh.surface_get_material(0)
		tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		samples.add_child(tile)
		tile.global_position=at
	# Prepare leaper attachments and the leaders' material variants before
	# a late-wave encounter. Their temporary instances never become targets.
	var jumper=r._create_fighter(false,false,0)
	jumper.position=home-Vector3.RIGHT*2.
	if jumper.zombie_rig!=null:
		jumper.zombie_rig.make_leaper()
		jumper.zombie_rig.detail(true)
	jumper.reparent(samples)
	jumper.reset_physics_interpolation()
	var animal_seed:int=r.creatures.random.state
	for kind in r.pack_kinds:
		var animal=r.creatures.spawn(kind,home+Vector3.RIGHT,Vector3.FORWARD)
		if animal!=null:
			r.creatures.living.erase(animal)
			animal.reparent(samples)
			animal.reset_physics_interpolation()
	r.creatures.random.state=animal_seed
	if is_instance_valid(weather.rig):
		# Use a temporary copy. A paused emitter cannot advance to its first visible particle.
		var breeze:=weather.gust.duplicate() as GPUParticles3D
		breeze.process_mode=Node.PROCESS_MODE_ALWAYS
		breeze.preprocess=0.32
		samples.add_child(breeze)
		breeze.global_position=home+Vector3.UP
		breeze.emitting=true
		breeze.restart()
	await RenderingServer.frame_post_draw
	await tree.process_frame
	print("PRIME scene ",Time.get_ticks_msec()-start)
	glow.show()
	label.text=title+"\nAtış efektleri"
	var direction:=Vector3.RIGHT
	var tip:=at+direction
	var marker:=Node3D.new()
	samples.add_child(marker)
	marker.global_position=tip
	marker.look_at(tip+direction)
	marker.reset_physics_interpolation()
	# Resolve both colour and transparent variants during the hidden render.
	if r.player.mocap!=null:r.player.mocap.held_mag.show()
	var spray:int=fx.spray_slot
	fx._show_impact(at,direction,1.)
	fx.spray_slot=spray
	# A crowd first uses the translucent footprint material when walking out of a stain.
	# Only show a temporary instance, never record an actual footprint or damage event.
	var batches:=[fx.stain_batch,fx.droplet_batch]
	if r.damaged_scene.enabled:
		batches.append(r.damaged_scene.marks)
		batches.append(r.damaged_scene.chips)
	var flame_node:MeshInstance3D
	var fire_state: int = r.fire_fx.random.state
	if r.fire_fx.ready_to_draw():
		# Compile the real on-map blast lighting, rolling smoke, scorch,
		# shell grid and shrapnel passes while still behind the curtain.
		# No actual _explode, audio, damage, scores or changes to inventory.
		var landing := home + Vector3.RIGHT * 2.
		r.fire_fx.explosion(landing, 4.0, r.FireFx.Blast.FUEL)
		r.fire_fx._process(.12)
		r.fire_fx._process(.05)
		r.rocket_fx.honeycomb(landing,4.0)
		r.fragments38.trails.set_instance_transform(0,Transform3D(Basis.IDENTITY,at))
		r.fragments38.trails.set_instance_custom_data(0,Color.WHITE)
		r.fragments38.trails.visible_instance_count=1
		var flame=r.fire_fx._card(r.fire_fx.flame,r.FireFx.Mode.UPRIGHT,2)
		r.fire_fx.sprites.erase(flame)
		flame_node=flame.node
		flame_node.global_position=at
		flame.material.set_shader_parameter("opacity",0.9)
	for batch in batches:
		batch.set_instance_transform(0,Transform3D(Basis.IDENTITY,at))
		batch.set_instance_color(0,Color.WHITE)
		batch.visible_instance_count=1
	for i in 18:
		var trail=fx.add_tracer(tip,false,i==0,i>=10,float(i))
		trail.tick=-1
		trail.draw_segment(tip,tip+direction*5.+Vector3.UP*(i*.06-.48))
		trails.append(trail)
	gun.fire_muzzle(tip,direction,false,marker,false)
	gun._process(.043)
	fx.surface_impact(home+Vector3.RIGHT*3.,Vector3.UP,&"stone",true,r.frost)
	fx.impacts.advance(.065,camera)
	await RenderingServer.frame_post_draw
	await tree.process_frame
	print("PRIME light ",Time.get_ticks_msec()-start)
	r._set_weapon(1)
	r._aim_weapon()
	gun._process(.18)
	gun.fire_muzzle(tip,direction,true,marker,false)
	r.rocket_fx.dragon_burst(tip,direction,camera)
	r.rocket_fx._process(.03)
	await RenderingServer.frame_post_draw
	await tree.process_frame
	label.text=title+"\nSahne hazırlanıyor"
	gun._process(.20)
	glow.hide()
	r.combat_glow.advance(1.)
	r.combat_glow.set("_pressure",pressure)
	for light in r.fire_fx.lights:light.hide()
	if r.player.mocap!=null:r.player.mocap.held_mag.show()
	r.rocket_fx.clear()
	await RenderingServer.frame_post_draw
	await tree.process_frame
	if r.player.mocap!=null:r.player.mocap.held_mag.show()
	await RenderingServer.frame_post_draw
	await tree.process_frame
	fx.impacts.advance(1.,camera)
	for batch in batches:batch.visible_instance_count=0
	if is_instance_valid(flame_node):flame_node.free()
	r.fragments38.trails.visible_instance_count=0
	r.fire_fx.clear()
	r.fire_fx.random.state=fire_state
	for light in r.fire_fx.lights:
		if not r.fire_fx._light_busy(light):light.hide()
	for item in fx.sprays:
		item.hide()
	samples.free()
	r._set_weapon(initial_slot,initial_loadout)
	r._aim_weapon()
	sample.free()
	for trail in trails:fx.release_tracer(trail)
	gun._process(3.)
	for flash in gun.spas_flash.shots:flash.sprite.queue_free()
	gun.spas_flash.shots.clear()
	r.rocket_fx.breath_rng.state=air_seed
	fx.impacts.rng.state=impact_seed
	gun.smoke_random.state=smoke_seed
	r.random.state=rng_state
	camera.position=eye
	r.player.reset_physics_interpolation()
	await RenderingServer.frame_post_draw
	await tree.process_frame
	await RenderingServer.frame_post_draw
	await tree.process_frame
	label.text=saved_text
	print("PRIME complete ",Time.get_ticks_msec()-start)
