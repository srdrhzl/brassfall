shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

// A single bounded receiver for the orthographic maps. The depth prepass
// supplies the surface under the flame, including grass and chipped paving.
uniform sampler2D floor_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 firelights[32]; // xz, inverse squared reach, heat
uniform int sources = 0;
uniform float reflectance = 1.;
uniform float walk_edge = 0.;
uniform vec2 paving = vec2(0.);

void fragment() {
	float d = textureLod(floor_depth,SCREEN_UV,0.).r;
	float z = mix(CLIP_SPACE_FAR,1.,d);
	vec3 p = (INV_VIEW_MATRIX*INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,z,1.)).xyz;
	float floor_mask = smoothstep(-.24,-.05,p.y)*(1.-smoothstep(.38,.91,p.y));
	if (walk_edge>0.) floor_mask *= 1.-smoothstep(walk_edge-.18,walk_edge,abs(p.z));
	if (paving.y>0.) {
		float rad=length(p.xz);
		floor_mask *= smoothstep(paving.x,paving.x+.12,rad)*(1.-smoothstep(paving.y-.16,paving.y,rad));
	}
	float peak=0.;
	float sum=0.;
	if (floor_mask>0.) {
		for(int i=0;i<sources;i++){
			vec4 hot=firelights[i];
			vec2 r=p.xz-hot.xy;
			float u=max(0.,1.-dot(r,r)*hot.z);
			float irradiance=u*u*u*hot.w;
			peak=max(peak,irradiance);
			sum+=irradiance;
		}
	}
	// Peak preserves moving slices. The soft shoulder on the added energy
	// prevents a ray hitting a nearby wall from blowing out the floor.
	float light=.59*peak+.58*sum/(2.25+sum);
	ALBEDO=mix(vec3(1.,.39,.096),vec3(1.,.706,.292),min(1.,1.22*light));
	ALPHA=floor_mask*light*reflectance;
}
