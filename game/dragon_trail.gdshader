shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float visibility_weight = 1.0;
uniform float phase = 0.;
varying float span;
void vertex() {
	span = length(MODEL_MATRIX[1].xyz);
}
void fragment() {
	float x=abs(UV.x*2.-1.);
	float behind=UV.y*span;
	float path=(1.-UV.y)*span;
	float heat=smoothstep(.01,.99,visibility_weight);
	float head=exp(-behind*4.7);
	float shape=exp(-x*x*64.);
	float bloom=exp(-x*x*5.7);
	float grain=.5+.5*sin(path*14.7+phase+.8*sin(path*6.9));
	float glitter=pow(grain,7.)*smoothstep(.3,2.,behind);
	float decay=mix(.35,1.,exp(-behind*.091));
	float envelope=smoothstep(.0,.24,path)*mix(.68,1.,smoothstep(.0,.025,behind));
	float sparkle=.45+.89*glitter+.7*head;
	vec3 amber=vec3(1.,.45,.067);
	vec3 white=vec3(1.,.948,.71);
	vec3 tint=mix(amber,white,heat*(.39+.61*decay));
	vec3 core=tint*shape*(1.08+sparkle)*(.50+.50*heat);
	vec3 halo=vec3(1.,.62,.18)*bloom*(.14+.16*glitter+.77*head);
	ALBEDO=(core+halo)*envelope*decay;
	ALPHA=visibility_weight;
}
