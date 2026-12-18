shader_type spatial;
render_mode cull_disabled;
uniform sampler2D marble : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gate : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D grit : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D drift : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool high=true;
varying vec3 pos;
varying vec3 axis;
void vertex(){
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	axis=NORMAL;
}

float rand_cell(vec2 cell){
	vec3 p=fract(cell.xyx*vec3(.1031,.1030,.0973));
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
float line(float d,float w){
	float aa=max(.005, fwidth(d)*.68);
	return 1.-smoothstep(w-aa,w+aa,abs(d));
}
void fragment(){
	int kind=int(UV2.x+.5);
	vec3 n=normalize(axis);
	float radius=length(pos.xz);
	vec2 p=abs(n.y)>.64?pos.xz:vec2(abs(n.z)>abs(n.x)?pos.x:pos.z,pos.y);
	vec4 rock=texture(grit,p*.34);
	vec4 snow=texture(drift,p*.27);
	vec4 streak=texture(grit,p*.086+vec2(.2,.37));
	vec3 surface=texture(marble, p*.183+.04*rock.ar).rgb;
	vec3 stone=mix(vec3(.746,.73,.688),surface,.71);
	float wear=.88+.22*rock.a+.26*(streak.a-.44)+.32*(rock.g-.34);
	stone*=clamp(wear,.68,1.22);
	float occ=1.;
	float frost=0.;
	float metal=0.;
	float edge=0.;
	vec2 slope=vec2(0.);
	vec3 lit=vec3(0.);
	if(kind==8){
		vec2 panes=UV*vec2(5.,14.);
		float fillet=line(fract(panes.x)-.5,.057)+line(fract(panes.y)-.5,.052);
		float frame=clamp(fillet+line(UV.x-.5,.032)+line(UV.y-.25,.022)+line(UV.y-.7,.019),0.,1.);
		float beam=rand_cell(floor(panes));
		float backlight=.28+.63*beam;
		float flame=smoothstep(.28,.98,UV.y)*(.65+.14*sin(TIME*1.69+pos.x));
		stone=mix(vec3(.055,.096,.149),vec3(.24,.203,.15)*wear,frame)*UV2.y;
		lit=mix(vec3(.033,.078,.11),vec3(.58,.244,.054),flame)*(1.-frame)*backlight;
		metal=.39;
	}else if(kind==9){
		vec2 tiles=vec2(atan(pos.x,pos.z)*15.278875,pos.y*2.95);
		tiles.x+=mod(floor(tiles.y),2.)*.5;
		float rim=smoothstep(.404,.496,max(abs(fract(tiles.x)-.5),abs(fract(tiles.y)-.5)));
		stone*=vec3(.233,.339,.405)*(.7+.41*rand_cell(floor(tiles)))*(1.-.43*rim);
		frost=smoothstep(.44,.59,snow.a*.45+streak.a*.57);
	}else if(kind==4){
		stone=texture(gate,UV,-.37).rgb*1.10;
		occ=.71+.29*smoothstep(.01,.31,pos.y);
		metal=.25*step(.052,stone.r-stone.b);
	}else if(kind==0){
		vec2 q=vec2(atan(pos.x,pos.z)*15.278875,pos.y*1.56);
		q.x+=.5*mod(floor(q.y),2.);
		q+=.035*(rock.ra-.405);
		float seed=rand_cell(floor(q));
		vec2 s=abs(fract(q)-.5);
		edge=smoothstep(.448,.503,max(s.x,s.y));
		slope=sign(fract(q)-.5)*smoothstep(vec2(.413),vec2(.494),s)*.18;
		stone*=.805+.25*seed;
		occ*=1.-.51*edge;
	}else if(kind==1 || kind==5){
		vec2 s=abs(UV-.5);
		float seam=max(s.y,s.x);
		edge=smoothstep(.451,.51,seam+.044*(rock.a-.40));
		slope=sign(UV-.5)*smoothstep(vec2(.416),vec2(.506),s)*.235;
		occ*=1.-.44*edge;
		stone*=.913+.19*(streak.a-.44)+.146*(snow.a-.44);
		if(kind==1){
			float bank=1.-smoothstep(.0,1.95,min(radius-10.,19.42-radius));
			occ*=.57+.43*smoothstep(-.05,1.08,min(radius-9.99,19.3-radius));
			float fracture=1.-smoothstep(.003,.024,abs(streak.a+.22*rock.a-.54));
			stone*=1.-.43*fracture*smoothstep(.48,.72,snow.a+.23*rock.a);
			frost=smoothstep(.44,.65,.21*snow.a+.38*streak.a+.35*bank+.133*edge+.14*rock.a);
			// Eight bronze compass inlays line up with the portal axes.
			float theta=atan(pos.x,pos.z);
			float a=mod(theta+.39269908,.78539816)-.39269908;
			vec2 local=vec2(sin(a)*radius,cos(a)*radius-14.54);
			float r=length(local);
			if(r<2.63){
				float m=atan(local.y,local.x);
				float petal=abs(mod(m+.392699,.785398)-.392699);
				float compass=abs(local.x)+abs(local.y);
				float star=abs(r*(.47+1.64*sin(petal)));
				float ring=max(line(r-2.414,.061),max(line(r-2.24,.028),line(r-.584,.042)));
				ring=max(ring,line(star-.965,.024));
				float bars=line(r-2.33,.102)*step(.92,cos(48.*m));
				float field=1.-smoothstep(2.41,2.48,r);
				stone=mix(stone,stone*vec3(.69,.771,.839),field*.54);
				stone=mix(stone,stone*vec3(.535,.484,.41),max(ring,bars)*.91);
				stone=mix(stone,vec3(.84,.673,.386)*wear,.68*max(line(r-2.42,.024),line(star-.966,.012)));
			}
		}else{
			frost=smoothstep(.39,.61,.37*streak.a+.25*rock.a+.22*snow.a+.17*edge);
		}
	}else if(kind==3){
		stone=vec3(.719,.509,.244)*clamp(wear,.54,1.17);
		metal=.62;
	}else if(kind==6){
		stone*=vec3(.38,.416,.44);
	}else{
		stone*=1.018;
		frost=step(.57,n.y)*smoothstep(.41,.655,streak.a*.62+snow.a*.47);
	}
	vec3 powder=vec3(.885,.916,.962)*(.88+.20*snow.a);
	stone=mix(stone,powder,frost);
	if(high && kind!=4){
		vec2 scuff=(texture(normal_tex,p*.33).xy-.5)*mix(.39,.21,frost);
		vec3 t=abs(n.y)>.6?vec3(1.,0.,0.):normalize(cross(vec3(0.,1.,0.),n));
		vec3 b=cross(n,t);
		vec2 vec=scuff+slope;
		NORMAL=normalize(mat3(VIEW_MATRIX)*(n+t*vec.x+b*vec.y));
	}
	float depth=1.-smoothstep(-20.,-1.3,pos.y);
	ALBEDO=stone*occ*UV2.y;
	ALBEDO*=1.-.58*depth;
	EMISSION=vec3(.285,.387,.50)*depth+lit;
	ROUGHNESS=.89-.44*metal-.23*frost;
	METALLIC=metal;
	SPECULAR=.25;
}
