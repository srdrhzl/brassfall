extends RefCounted
## Eight swallowtail standards share a single surface. The pairs frame each
## cardinal direction, giving the player a landmark as the view rotates.
const RADIUS := 10.36
const TOP := 6.85
const LENGTH := 4.80
const HALF_WIDTH := .75
const LIVERY := [Color("#16564e"), Color("#145172"), Color("#8c1a28"), Color("#ac641a")]
const CLOTH := """
shader_type spatial;
render_mode cull_disabled;
varying float fold;

void vertex() {
	vec3 radial = NORMAL;
	vec3 across = vec3(radial.z,0.,-radial.x);
	float phase = dot(radial.xz,vec2(3.74,7.31));
	float u = UV.x * 2. - 1.;
	float v = UV.y;
	float free_edge = smoothstep(0.,.23,v);
	float swing = 1.74*TIME - v*6.9 + phase;
	float breeze = sin(swing+1.35*u) + .31*sin(2.3*swing-2.35*u);
	float pleat = u*10.7 + 1.24*v + .62*v*breeze + phase;
	fold = sin(pleat);
	float loft = (.092+.10*v+.055*fold)*free_edge + .129*breeze*v*v;
	VERTEX += radial*loft + across*(.104*v*v*breeze);
	VERTEX.y += v*(.043*fold+.051*v*breeze-.048*(1.-u*u));
	NORMAL = normalize(radial - across*free_edge*(.76*cos(pleat)+.19*v*cos(swing+1.35*u)) + vec3(0.,.051*v,0.));
}

float stitch(float d, float width, float aa) {
	return 1. - smoothstep(max(0.,width-aa),width+aa,abs(d));
}

void fragment() {
	vec2 p = vec2((UV.x-.5)*1.50,UV.y*4.80);
	float u = abs(p.x)/.75;
	// Keep the embroidery parallel to the hem, including both sides of the fork.
	float bottom = min(3.80+u*1.333333,6.48-1.68*u);
	float edge = min(.75-abs(p.x),min(p.y,(bottom-p.y)*.51));
	float aa = clamp(.5*fwidth(p.y)+.25*fwidth(p.x),.001,.048);
	float border = max(stitch(edge-.061,.022,aa),.86*stitch(edge-.130,.009,aa));
	float top_band = stitch(p.y-.28,.024,aa);
	float chevron = stitch(p.y-3.25+abs(p.x)*.77,.029,aa);
	chevron = max(chevron,.77*stitch(p.y-3.39+abs(p.x)*.77,.013,aa));
	float gold = max(border, max(top_band,chevron)*(1.-smoothstep(.59,.63,abs(p.x))));
	// A compass rose woven from four opposed long rays and four shorter ones.
	vec2 q = vec2(p.x,p.y-2.01);
	float r = length(q);
	vec2 a = abs(q);
	vec2 b = abs(vec2(q.x+q.y,q.x-q.y))*.707107;
	float arms = min(a.x+.122*a.y-.112,a.y+.208*a.x-.112);
	float points = min(b.x,b.y)+.232*max(b.x,b.y)-.113;
	float crest = 1.-smoothstep(-aa,aa,min(arms,points));
	crest = max(crest,stitch(r-.357,.019,aa));
	crest = max(crest,.84*stitch(r-.411,.008,aa));
	crest *= smoothstep(.061-aa,.061+aa,r);
	crest = max(crest,stitch(r-.118,.017,aa));
	float pendant = abs(p.x)+abs(abs(q.y)-1.076)*.59;
	crest = max(crest,stitch(pendant-.065,.023,aa));
	gold = max(gold,crest);
	float weave = sin(440.*p.x)*cos(464.*p.y)*(1.-smoothstep(.002,.008,aa));
	float tone = .91+.103*fold+.025*weave+.017*sin(71.*p.y+5.*p.x);
	vec3 wool = COLOR.rgb*(.88+.12*smoothstep(.0,.2,edge));
	vec3 brass = mix(vec3(.91,.58,.21),vec3(1.,.833,.48),.5+.5*fold);
	ALBEDO = mix(wool,brass,gold)*tone;
	ROUGHNESS = .92-.52*gold;
	SPECULAR = .17+.34*gold;
	EMISSION = ALBEDO*(.125+.22*gold);
	NORMAL = normalize(NORMAL*(FRONT_FACING?1.:-1.));
}
"""


static func build(root: Node3D, quality: int) -> void:
	var cloth := ShaderMaterial.new()
	cloth.shader = Shader.new()
	cloth.shader.code = CLOTH
	var columns := 24 if quality == 2 else 16
	var rows := 32 if quality == 2 else 20
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(cloth)
	for i in 8:
		var angle := TAU*(i+.5)/8.
		var radial := Vector3(sin(angle),0.,cos(angle))
		var tangent := Vector3(radial.z,0.,-radial.x)
		var tone: Color = LIVERY[((i+1)>>1)%4]
		var origin := radial*RADIUS + Vector3.UP*TOP
		var first := i*(columns+1)*(rows+1)
		for j in range(rows+1):
			var t := float(j)/rows
			for k in range(columns+1):
				var u := float(k)/columns
				var x := 2.*u-1.
				var hem := minf(3.8+absf(x)/.75,6.48-1.68*absf(x))
				# Only the lowest quarter tapers, leaving the rose undistorted.
				var drop := minf(t,.75)*LENGTH + maxf(0.,4.*t-3.)*(hem-.75*LENGTH)
				surface.set_color(tone)
				surface.set_normal(radial)
				surface.set_uv(Vector2(u,drop/LENGTH))
				surface.add_vertex(origin + tangent*(x*HALF_WIDTH) - Vector3.UP*drop)
				if j == 0 or k == 0:
					continue
				var corner := first+j*(columns+1)+k
				var above := corner-columns-1
				surface.add_index(above-1)
				surface.add_index(above)
				surface.add_index(corner-1)
				surface.add_index(above)
				surface.add_index(corner)
				surface.add_index(corner-1)
	var flags := MeshInstance3D.new()
	flags.name = "CardinalStandards"
	flags.mesh = surface.commit()
	flags.extra_cull_margin = .55
	flags.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if quality > 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flags)
