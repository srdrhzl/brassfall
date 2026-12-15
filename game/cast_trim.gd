extends RefCounted
static var kit: ArrayMesh
var st := SurfaceTool.new()
const STRAP := Color(.099,.098,.084)
const EDGE := Color(.51,.42,.27)

static func attach(sk: Skeleton3D, skin: Skin) -> void:
	if kit == null:
		kit = new().build()
	var layer := MeshInstance3D.new()
	layer.name = "Trail roll and collar"
	layer.skin=skin
	layer.mesh=kit
	sk.add_child(layer)
	layer.skeleton=NodePath("..")

func put(p: Vector3,n: Vector3,c: Color,b: int) -> void:
	st.set_normal(n)
	st.set_color(c)
	st.set_bones(PackedInt32Array([b,0,0,0]))
	st.set_weights(PackedFloat32Array([1.,0.,0.,0.]))
	st.add_vertex(p)

func box(center: Vector3, extent: Vector3, c: Color,b: int) -> void:
	var mesh := BoxMesh.new()
	mesh.size=extent
	var a:=mesh.get_mesh_arrays()
	for i: int in a[Mesh.ARRAY_INDEX]:
		put(center+a[Mesh.ARRAY_VERTEX][i],a[Mesh.ARRAY_NORMAL][i],c,b)

func roll(x: float, length: float,radius: float,c: Color) -> void:
	var tube:=CylinderMesh.new()
	tube.radial_segments=32
	tube.rings=2
	tube.height=length
	tube.top_radius=radius
	tube.bottom_radius=radius
	var a:=tube.get_mesh_arrays()
	var turn:=Basis(Vector3.BACK,PI*.5)
	for i: int in a[Mesh.ARRAY_INDEX]:
		var v: Vector3=turn*a[Mesh.ARRAY_VERTEX][i]
		var wrinkle:=.0014*sin(v.x*98.+v.z*90.)
		v.y+=wrinkle
		put(Vector3(x,1.488,-.393)+v,turn*a[Mesh.ARRAY_NORMAL][i],c,3)

func build() -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	roll(0.,.45,.076,Color(.29,.31,.25))
	for side: float in [-1.,1.]:
		roll(side*.131,.032,.080,STRAP)
		roll(side*.211,.007,.078,EDGE)
		roll(side*.226,.003,.059,STRAP)
		roll(side*.229,.003,.052,Color(.36,.36,.29))
		roll(side*.231,.003,.036,STRAP)
		roll(side*.233,.003,.030,Color(.32,.33,.26))
		box(Vector3(side*.13,1.478,-.475),Vector3(.043,.034,.009),EDGE,3)
		box(Vector3(side*.13,1.478,-.481),Vector3(.030,.020,.007),STRAP,3)
	# Reinforced canvas pocket and an embroidered mountain emblem.
	box(Vector3(0,1.286,-.472),Vector3(.181,.154,.055),Color(.156,.18,.164),2)
	box(Vector3(0,1.329,-.504),Vector3(.187,.066,.017),Color(.22,.247,.207),2)
	box(Vector3(0,1.312,-.516),Vector3(.036,.045,.009),STRAP,2)
	box(Vector3(0,1.303,-.523),Vector3(.026,.019,.008),EDGE,2)
	box(Vector3(0,1.735,-.008),Vector3(.054,.033,.022),Color(.42,.21,.08),5)
	for p: Vector3 in [Vector3(-.018,1.726,.004),Vector3(.0,1.746,.004),Vector3(.018,1.726,.004)]:
		put(p,Vector3.BACK,Color(.97,.77,.39),5)
	# Curved rib-knit collar. Split the weight at the neck rather than
	# moving the whole garment with the chest.
	for j in 8:
		for i in 40:
			for ij: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
				var a: float=(i+ij.x)*TAU/40.
				var t: float=(j+ij.y)/8.
				var front := maxf(0.,cos(a))
				var radius:=.108+.009*sin(16.*t+sin(a*3.))-.022*t
				var p:=Vector3(sin(a)*radius,1.492+t*.111+.013*front*t-.062*front*(1.-t)+.006*sin(a*3.+t*3.),-.112+cos(a)*(.142-.010*t+.007*sin(16.*t+a)))
				var c:=Color(.135,.181,.188)*(.83+.16*sin(16.*t))
				if j==7: c=Color(.26,.302,.264)
				c.a=1.
				put(p,Vector3(sin(a),.18,cos(a)).normalized(),c,4)
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.cull_mode=BaseMaterial3D.CULL_DISABLED
	material.roughness=.83
	st.set_material(material)
	return st.commit()
