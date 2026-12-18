shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D alps : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool wind;
varying vec3 terrain;
void vertex(){
	terrain=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	vec2 q=terrain.xz*.0094+.5;
	float h=textureLod(alps,q,3.).g;
	VERTEX.y+=2.6*(h-.55)+1.22*cos(terrain.x*.25)*sin(terrain.z*.18);
}
void fragment(){
	vec2 uv=terrain.xz*.0094+.5;
	vec3 valley=texture(alps,uv).rgb;
	float t=wind?TIME*.06:0.;
	float gust=sin(.23*terrain.x+sin(terrain.z*.47)-t)+sin(.59*terrain.z+.29*terrain.x-t*2.5);
	float f=smoothstep(-.8,1.74,gust);
	vec3 ice=mix(valley,vec3(.705,.796,.898),.135+.184*f);
	ALBEDO=ice*(.876+.119*smoothstep(12.,27.,length(terrain.xz)));
}
