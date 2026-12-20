extends Node3D

const Hero := preload("res://game/mocap_hero.gd")
const DURATION := .46
const IMPACT := .175
const TRAIL_TIME := .104
const STEEL := Color("#9ab1bc")
const BEVEL := Color("#e6f3fa")
const EDGE := Color("#f7fcff")
const RIDGE := Color("#526475")

var actor: Node3D
var rig: Hero
var knife := MeshInstance3D.new()
var trail := MeshInstance3D.new()
var ribbons := ImmediateMesh.new()
var ink := StandardMaterial3D.new()
var masked := {}
var _t := PackedFloat32Array()
var _tips := PackedVector3Array()
var _heels := PackedVector3Array()
static var steel: ArrayMesh


func setup(player: Node3D) -> void:
	actor = player
	rig = player.get("mocap") as Hero
	if steel == null: steel = _forge()
	knife.name = "Field knife"
	knife.mesh = steel
	add_child(knife)
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.vertex_color_use_as_albedo = true
	ink.vertex_color_is_srgb = true
	trail.name = "Edge glint"
	trail.mesh = ribbons
	trail.material_override = ink
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(trail)
	hide()


func _mask(n: Node3D) -> void:
	if not is_instance_valid(n) or masked.has(n): return
	masked[n] = true
	# Preserve weapon selection and reload state, hiding only the render layers.
	if n is VisualInstance3D:
		masked[n] = n.layers
		n.layers = 0
	for child in n.get_children():
		if child is Node3D: _mask(child)


func pose(elapsed: float, direction: Vector3) -> void:
	if not is_instance_valid(actor): return
	var first := not visible
	if first: show()
	var forward := direction.slide(Vector3.UP).normalized()
	if forward.is_zero_approx(): forward = -actor.global_basis.z.normalized()
	var swing := smoothstep(.057, .293, elapsed)
	var load := smoothstep(0., .082, elapsed)
	var release := smoothstep(.264, DURATION, elapsed)
	var drive := smoothstep(.038,.178,elapsed)*(1.-smoothstep(.219,.443,elapsed))
	var turn := (-.51*load+1.34*swing)*(1.-release)
	var angle := (-.21-.94*load+2.28*swing)*(1.-release)
	var arc := forward.rotated(Vector3.UP,angle)
	var lift := lerpf(-.13,.21,load)-.99*smoothstep(.083,.223,elapsed)+.58*release
	var tangent := arc.cross(Vector3.UP)
	var down := (.11+.53*drive+.21*swing)*(1.-release)
	var edge := Basis(tangent,Vector3.UP,-arc)*Basis(Vector3.RIGHT,-down)*Basis(Vector3.FORWARD,1.06-.32*swing)
	var wrist := actor.global_position + Vector3.UP*(1.55+lift) + arc*.75
	if is_instance_valid(rig):
		_mask(rig.weapon_mount)
		_mask(rig.launcher)
		_mask(rig.held_mag)
		for gun in rig.dual_guns: _mask(gun)
		wrist = rig.cut_pose(forward,arc,drive,turn,lift,edge)
	knife.global_transform = Transform3D(edge,wrist)
	if first: knife.reset_physics_interpolation()
	if elapsed >= .06 and elapsed <= .272 and (_t.is_empty() or elapsed > _t[-1]+.001):
		_t.append(elapsed)
		_tips.append(to_local(knife.to_global(Vector3(0,.013,-.725))))
		_heels.append(to_local(knife.to_global(Vector3(0,-.015,-.285))))
	while not _t.is_empty() and _t[0] < elapsed - TRAIL_TIME:
		_t.remove_at(0)
		_tips.remove_at(0)
		_heels.remove_at(0)
	_paint(elapsed)


func finish() -> void:
	if not visible: return
	hide()
	if is_instance_valid(rig): rig.release_cut()
	for part in masked:
		if is_instance_valid(part) and part is VisualInstance3D:
			part.layers = masked[part]
	masked.clear()
	_t.clear()
	_tips.clear()
	_heels.clear()
	ribbons.clear_surfaces()


func _paint(now: float) -> void:
	ribbons.clear_surfaces()
	if _t.size() < 2: return
	# A short glint along the fine edge, behind it a translucent wake.
	for layer in 3:
		ribbons.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in _t.size():
			var width := clampf(1.-(now-_t[i])/TRAIL_TIME,0.,1.)
			var gain := width*smoothstep(.06,.112,_t[i])*(1.-smoothstep(.225,.28,_t[i]))
			var end := _tips[i]
			var root := _heels[i]
			match layer:
				0:
					ribbons.surface_set_color(Color(.62,.79,.90,0.))
					ribbons.surface_add_vertex(end.lerp(root,width*.97))
					ribbons.surface_set_color(Color(.83,.94,1.,.55*gain))
					ribbons.surface_add_vertex(end)
				1:
					ribbons.surface_set_color(Color(.98,.99,1.,.9*gain))
					ribbons.surface_add_vertex(end.lerp(root,.087*width))
					ribbons.surface_add_vertex(end)
				2:
					ribbons.surface_set_color(Color(.99,.93,.71,.74*gain*gain))
					ribbons.surface_add_vertex(end.lerp(root,.40+.025*width))
					ribbons.surface_add_vertex(end.lerp(root,.40))
		ribbons.surface_end()


# Axial positions measured from the wrist. The blade has a thick spine,
# two bevels, a clipped point and a brighter cutting edge.
static func _forge() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steelwork := StandardMaterial3D.new()
	steelwork.vertex_color_use_as_albedo = true
	steelwork.cull_mode = BaseMaterial3D.CULL_DISABLED
	steelwork.metallic = .46
	steelwork.roughness = .34
	st.set_material(steelwork)
	var sections := [[.232,.049,.003,-.057],[.50,.046,.004,-.053],[.60,.042,.011,-.029],[.725,.013,.013,.013]]
	for side in [-1.,1.]:
		var prev := PackedVector3Array()
		for section in sections:
			var tip := float(section[0])
			var w := float(side)*(.001 if tip>.7 else .018)
			var bevel := float(section[3])
			var pts := PackedVector3Array([Vector3(w*.6,section[1],-tip),Vector3(w,section[2],-tip),Vector3(w*.36,lerpf(bevel,section[2],.19),-tip),Vector3(0,bevel,-tip),Vector3(0,section[1],-tip)])
			if not prev.is_empty():
				for strip in 4:
					var k := strip if strip<3 else 4
					var j := strip+1 if strip<3 else 0
					_quad(st,prev[k],pts[k],pts[j],prev[j],[RIDGE,STEEL,EDGE,BEVEL][strip],side)
			prev = pts
	# Stacked black rubber scales, bronze pommel and a finger guard.
	for i in 10:
		var size := .037+.005*sin(PI*float(i)/10.)
		var start := -.018+.0235*i
		_ring(st,start,start+.021,size,size*1.19,Color("#384143") if i%2 else Color("#262829"))
	_ring(st,-.039,-.012,.044,.056,Color("#92704b"))
	_ring(st,.211,.236,.046,.094,Color("#baa070"))
	st.set_smooth_group(-1)
	st.generate_normals()
	return st.commit()


static func _quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color,side: float) -> void:
	st.set_color(tint)
	for v in ([a,b,c,a,c,d] if side>0 else [a,c,b,a,d,c]): st.add_vertex(v)


static func _ring(st: SurfaceTool,a: float,b: float,rx: float,ry: float,tint: Color) -> void:
	for i in 10:
		var p := Vector3(rx*cos(TAU*i/10.),ry*sin(TAU*i/10.),0.)
		var q := Vector3(rx*cos(TAU*(i+1)/10.),ry*sin(TAU*(i+1)/10.),0.)
		var from := Vector3.FORWARD*a
		var to := Vector3.FORWARD*b
		_quad(st,from+p,from+q,to+q,to+p,tint,1.)
		_quad(st,from,from+q,from+p,from,tint,1.)
		_quad(st,to,to+p,to+q,to,tint,1.)

