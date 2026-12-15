shader_type spatial;
render_mode cull_disabled;

// The colour channels are per-stone exposure, dampness, random offset and kind.
uniform sampler2D cliff : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D turf : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 pos;
varying vec3 axis;

void vertex() {
	pos = VERTEX;
	axis = NORMAL;
}

void fragment() {
	if (COLOR.a < .5) {
		// Two-sided leaves and stems share the masonry draw call.
		ALBEDO = COLOR.rgb;
		ROUGHNESS = .83;
		EMISSION = COLOR.rgb * .11;
	} else {
		vec3 a = abs(axis);
		vec2 st = (a.y > max(a.x, a.z)) ? pos.xz : (a.x > a.z ? pos.zy : pos.xy);
		vec2 uv = st * vec2(.36, .43) + vec2(.56, .74) * COLOR.b;
		vec2 cut_uv = mat2(vec2(.81,.55),vec2(-.55,.81))*st + vec2(.23,.64)*COLOR.b;
		vec4 cut = texture(cliff, cut_uv, -.47);
		uv += .14 * texture(cliff, st*.17).rg + .08*(cut.ra-vec2(.33,.44));
		vec4 rock = texture(cliff, uv, -.36);
		vec4 silt = texture(cliff, st * vec2(.127, .073) + vec2(.41, .7));
		vec4 grass = texture(turf, st * .44);
		vec3 surface = texture(relief, uv, -.34).rgb;
		vec3 detail = texture(relief, cut_uv, -.44).rgb;
		vec2 slope = surface.xy - .5 + mat2(vec2(.81,-.55), vec2(.55,.81))*(detail.xy-.5)*.59;
		float height = .51*rock.a + .34*cut.a + .15*silt.a;
		float chips = clamp(.89 + 1.53*(rock.r-.33) + 2.22*(cut.r-.33) + .97*(height-.44), .51, 1.52);
		float stain = .76 + .40*smoothstep(.24, .65, silt.a);
		vec3 stone = mix(vec3(.39,.442,.443),vec3(.555,.53,.438),COLOR.b);
		stone *= chips * stain * mix(.58,1.,smoothstep(.21,.38,height));
		float lichen = smoothstep(.42,.53,cut.r+.36*rock.r-.10);
		stone += vec3(.22,.21,.185)*lichen*smoothstep(.11,.67,axis.y);
		float growth = COLOR.g * .69 + axis.y * .51 + (grass.a - .46) * .81
			+ (silt.a - .42) * 1.67 + (rock.a - .49) * .82;
		float moss = smoothstep(.53, .80, growth + .32*(cut.a-.44));
		vec3 green = mix(vec3(.12, .173, .094), vec3(.455, .508, .243),
			clamp((grass.g - .17) * 2.3 + (silt.r - .45), .0, 1.));
		float foot = .51 + .49 * smoothstep(.0, 1.6, pos.y + .43 * silt.a);
		float distance_tint = mix(.67, 1., smoothstep(-23., -8., pos.z));
		// Light falls off into the vault. Keep the threshold readable in shade.
		float porch = pos.z + 5.58 - (pos.x-11.)*.22;
		float recess = 1.-smoothstep(1.36,2.36,abs(pos.x-11.+porch*.22));
		float under_arch = 1.-smoothstep(3.76,7.,pos.y);
		foot *= 1. - .64 * recess * under_arch * (1.-smoothstep(-1.,.71,porch)) * smoothstep(-11.,-9.,pos.z);
		// Occlusion under the mouldings and between the engaged pillars.
		float width = abs(pos.x - 11.);
		float pier = (1.-smoothstep(.38,1.36,abs(width-3.56))) * smoothstep(-9.,-7.,pos.z);
		float hollow = 1.-smoothstep(-.47,.31,porch);
		foot *= 1.-.44 * pier * hollow;
		float patch = texture(cliff, pos.xy * .069 + vec2(.21,.12)).a;
		foot *= mix(.69,1.17,smoothstep(.43,.76,patch+.29*rock.a));
		// The broken south face shields the vault from direct sky light.
		float vault = 1.-smoothstep(1.39,3.44,width+.27*silt.a);
		float lit = smoothstep(-.23,.94,porch+.29*rock.a);
		foot *= mix(1.,mix(.56,1.18,lit),vault*smoothstep(-9.,-6.6,pos.z));
		float rim = smoothstep(.26,.87,axis.y-axis.x*.56);
		stone += vec3(.18,.18,.15)*rim*rim*rock.a;
		// Stronger sun on the torn east jamb, cool shade in the carved arch.
		float east = smoothstep(12.1,13.2,pos.x)*(1.-smoothstep(15.3,16.9,pos.x));
		float face = smoothstep(-6.28,-5.12,pos.z);
		foot *= mix(1.,.83+.45*east,face);
		foot *= 1.-.36*vault*smoothstep(5.,7.,pos.y)*smoothstep(-8.,-6.3,pos.z);
		ALBEDO = mix(stone, green * (.52 + .83 * rock.a), moss) * COLOR.r * foot * distance_tint;
		ROUGHNESS = mix(clamp(.74 + .50*(surface.b-.68) - rim*.10, .45, .94), .93, moss);
		// Rotate the relief with the chosen stone face and flatten it under moss.
		vec3 bump = a.y > max(a.x,a.z) ? vec3(slope.x,0.,slope.y) :
				(a.x > a.z ? vec3(0.,slope.y,slope.x) : vec3(slope,0.));
		vec3 v = mat3(VIEW_MATRIX) * bump;
		NORMAL = normalize(NORMAL + (v-NORMAL*dot(v,NORMAL)) * mix(1.87,.83,moss));
		EMISSION = ALBEDO * (.045 + .12 * rim) * (.47 + cut.a) * (1.-.64*moss);
		// Warm reflected light on the ribbed inner vault. The back wall remains
		// dark. Roll the bounce off with both distance and height.
		float inside = smoothstep(-4.63,-2.94,porch)*(1.-smoothstep(-.54,.24,porch));
		float bounce = inside * (1.-smoothstep(1.82,2.63,abs(pos.x-11.+porch*.22)));
		bounce *= 1.-smoothstep(3.74,6.85,pos.y);
		vec3 sunstone = mix(stone,green,moss) * (.41+.59*COLOR.r);
		EMISSION += sunstone * vec3(.65,.47,.27) * bounce * (.45+.55*rim);
		// Mineral crests catch broken skylight and roots stay damp.
		float gloss = smoothstep(.28,.68,height) * (1.-moss);
		ROUGHNESS = max(.37,ROUGHNESS-.17*gloss);
		float glint = smoothstep(.54,.87,dot(normalize(axis+bump),vec3(-.60,.76,.24)));
		EMISSION += vec3(.18,.154,.10) * glint * gloss * foot * distance_tint;
	}
	SPECULAR = .21;
}
