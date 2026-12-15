shader_type spatial;
render_mode cull_disabled;
uniform vec2 walker = vec2(1000.);
varying vec3 leaf;
varying float height;
void vertex(){
	vec3 pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	vec2 anchor=MODEL_MATRIX[3].xz;
	height=UV.y;
	float flex=height*height;
	float phase=dot(anchor,vec2(.91,.57))-TIME*1.76;
	float gust=.55+.45*sin(phase*.57+.67*sin(anchor.y*.58-TIME*.84));
	float ripple=sin(phase+pos.y*1.2)+.36*sin(phase*2.36+anchor.y*2.1+TIME*.82);
	vec2 delta=pos.xz-walker;
	float push=1.-smoothstep(.06,.69,length(delta));
	vec2 bend=vec2(.92,.34)*(.021+.071*gust*ripple)+vec2(.013,-.017)*sin(phase*2.+pos.x*4.);
	bend+=delta*.64*push;
	vec3 shift=vec3(bend.x,-.44*push*VERTEX.y-.42*dot(bend,bend),bend.y)*flex;
	VERTEX+=inverse(mat3(MODEL_MATRIX))*shift;
	float sky=.83+.17*sin(anchor.x*1.1+sin(anchor.y*1.6)+anchor.y*.31);
	leaf=pow(max(COLOR.rgb,vec3(.0)),vec3(.77))*sky*(.59+.86*height);
	leaf+=COLOR.rgb*vec3(.28,.17,.035)*flex;
	NORMAL=normalize(NORMAL+vec3(0.,.54,0.));
}
void fragment(){
	NORMAL = normalize(NORMAL * (FRONT_FACING ? 1. : -1.));
	float rib=1.-smoothstep(.0,.14,abs(UV.x-.5));
	ALBEDO=leaf*(.94+.13*rib+.09*UV.x);
	EMISSION=leaf*(.13+.21*height*height);
	ROUGHNESS=.76;
	SPECULAR=.19;
}
