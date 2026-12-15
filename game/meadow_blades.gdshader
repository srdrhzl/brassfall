shader_type spatial;
render_mode cull_disabled;
uniform vec2 walker = vec2(1000.);
uniform vec4 wake = vec4(1000.);
uniform vec4 disturbance = vec4(1000.);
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
	float push=1.-smoothstep(.01,.54,dot(delta,delta));
	vec2 aft=pos.xz-wake.xy;
	vec2 far_aft=pos.xz-wake.zw;
	float trail=max(.8*(1.-smoothstep(.0,.43,dot(aft,aft))),.46*(1.-smoothstep(.0,.40,dot(far_aft,far_aft))));
	vec2 one=pos.xz-disturbance.xy;
	vec2 two=pos.xz-disturbance.zw;
	vec2 other=dot(one,one)<dot(two,two)?one:two;
	float infected=1.-smoothstep(.015,.42,dot(other,other));
	float press=max(push,max(infected,trail));
	vec2 bend=vec2(.92,.34)*(.021+.124*gust*ripple)+vec2(.017,-.024)*sin(phase*2.+pos.x*4.);
	bend*=1.-press*.82;
	bend+=((infected>push)?other*infected:delta*push)*.55 + aft*trail*.16;
	float rise=pos.y-MODEL_MATRIX[3].y;
	vec3 shift=vec3(bend.x*flex,-.69*press*rise-.52*dot(bend,bend)*flex,bend.y*flex);
	// Tuft instances use orthogonal scaled axes. Project the world bend
	// onto each axis instead of evaluating a full matrix inverse per blade.
	mat3 basis=mat3(MODEL_MATRIX);
	VERTEX+=(shift*basis)/max(vec3(.0001),vec3(dot(basis[0],basis[0]),dot(basis[1],basis[1]),dot(basis[2],basis[2])));
	float sky=.83+.17*sin(anchor.x*1.1+sin(anchor.y*1.6)+anchor.y*.31);
	leaf=pow(max(COLOR.rgb,vec3(.0)),vec3(.77))*sky*(.44+1.03*height);
	leaf+=COLOR.rgb*vec3(.33,.195,.035)*flex;
	leaf*=mix(vec3(.84,.90,.97),vec3(1.13,1.08,.95),gust)* (1.-.26*press);
	vec3 tilt=vec3(bend.x,0.,bend.y)*basis;
	NORMAL=normalize(NORMAL+vec3(0.,.54,0.)+tilt*1.23);
}
void fragment(){
	NORMAL = normalize(NORMAL * (FRONT_FACING ? 1. : -1.));
	float rib=1.-smoothstep(.0,.14,abs(UV.x-.5));
	ALBEDO=leaf*(.94+.13*rib+.09*UV.x);
	float glint=pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),3.);
	EMISSION=leaf*(.074+.20*height*height)+leaf*vec3(.48,.38,.13)*height*glint;
	ROUGHNESS=.66;
	SPECULAR=.23;
}
