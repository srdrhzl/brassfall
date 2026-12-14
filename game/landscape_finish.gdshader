shader_type spatial;
uniform sampler2D stain : repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform bool rain = false;
varying vec3 p;
varying vec3 axis;
void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	axis = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	// World-scale wear keeps the relief consistent on stretched walls, posts and planks.
	vec3 dir = abs(axis);
	vec2 plane = dir.y > max(dir.x,dir.z) ? p.xz : (dir.x>dir.z ? p.zy : p.xy);
	vec4 broad = texture(stain,plane*.16);
	vec4 dust = texture(stain,plane*.73+vec2(.24,.55));
	vec3 micro = texture(grain,plane*.73).rgb;
	float bleach = clamp(.96+.56*(broad.r-.5)+.85*(dust.r-.51),.61,1.22);
	float earth = 1.-smoothstep(.03,.61,p.y+(.53-broad.a)*.55);
	float chip = smoothstep(.67,.83,dust.a*.57+broad.a*.18+dust.r*.25);
	vec3 paint = mix(COLOR.rgb,vec3(.36,.298,.218),.4*chip);
	paint *= bleach*(1.-.42*earth);
	ALBEDO = paint;
	ROUGHNESS = rain ? .32+micro.b*.19 : .58+micro.b*.3;
	SPECULAR = rain ? .48 : .22;
	vec2 bump = micro.xy-vec2(.5);
	vec3 t = abs(axis.y)>.88 ? vec3(1.,0.,0.) : normalize(cross(axis,vec3(0.,1.,0.)));
	vec3 n = normalize(axis + (t*bump.x+cross(axis,t)*bump.y)*.43);
	NORMAL = normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
}