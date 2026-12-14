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
		uv += texture(cliff, st*.17).rg * .33;
		vec4 rock = texture(cliff, uv);
		vec4 silt = texture(cliff, st * vec2(.127, .073) + vec2(.41, .7));
		vec4 grass = texture(turf, st * .44);
		vec2 slope = texture(relief, uv).rg - .5;
		vec4 granules = texture(cliff, st * 1.27);
		slope += .71 * (texture(relief, st*1.27).rg - .5);
		float chips = clamp(1.04 + 2.21 * (rock.r - .42) + .83 * (rock.a - .5), .41, 1.56);
		float stain = clamp(.91 + .73 * (silt.a - .36) + .68*(granules.r-.405), .45, 1.32);
		vec3 stone = mix(vec3(.425,.458,.451), vec3(.59,.57,.47), COLOR.b);
		stone *= chips * stain;
		// Pale lichen on exposed cuts.
		float lichen = smoothstep(.41,.51,granules.r + .38 * rock.r - .15);
		stone += vec3(.215,.204,.17) * lichen * smoothstep(.22,.75,axis.y);
		float growth = COLOR.g * .69 + axis.y * .51 + (grass.a - .46) * .81
			+ (silt.a - .42) * 1.67 + (rock.a - .49) * .82;
		float moss = smoothstep(.52, .83, growth);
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
		ROUGHNESS = .83 + moss*.13;
		vec3 right = normalize(dFdx(VERTEX));
		vec3 down = normalize(dFdy(VERTEX));
		NORMAL = normalize(NORMAL + (right*slope.x - down*slope.y) * 1.83);
	}
	SPECULAR = .16;
}
