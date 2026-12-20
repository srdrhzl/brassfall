shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D asphalt:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D asphalt_n:repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D paving:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D paving_n:repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D lawn:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D dirt:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
varying vec2 ground;
void vertex(){
	ground=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
float hash(vec2 a){
	vec3 v=fract(a.xyx*vec3(.1031,.11369,.13787));
	v+=dot(v,v.yzx+19.19);
	return fract((v.x+v.y)*v.z);
}
float fog(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.)),f.x),f.y);
}
float band(float t,float c,float w,float aa){
	return 1.-smoothstep(w-aa,w+aa,abs(t-c));
}
float seam(float t,float size){
	return abs(fract(t/size+.5)-.5)*size;
}
float span(float t,float l,float r,float aa){
	return smoothstep(l-aa,l+aa,t)*(1.-smoothstep(r-aa,r+aa,t));
}
void fragment(){
	vec2 p=ground;
	vec2 ap=abs(p);
	float aa=clamp(length(fwidth(p))*.37,.006,.055);
	float x=min(ap.x,ap.y);
	float z=max(ap.x,ap.y);
	vec2 q=ap.x>ap.y?p.yx:p;
	float side=x;
	if(z<7.5) side=7.5-length(max(vec2(7.5)-ap,vec2(0.)));
	float pavement=smoothstep(6.19-aa,6.19+aa,side);
	float verge=smoothstep(8.72-aa,8.72+aa,side);
	float m=fog(p*.27), n=fog(p*1.24), detail=fog(p*4.17),grain=fog(p*17.45);
	vec2 coord=mat2(vec2(.940,.342),vec2(-.342,.940))*p;
	vec2 uv=coord/3.96;
	vec3 an=texture(asphalt_n,uv,-.3).rgb;
	vec3 a=texture(asphalt,uv,-.40).rgb;
	vec3 b=texture(asphalt,vec2(-coord.y,coord.x)*.121+vec2(.123,.23),-.32).rgb;
	vec3 soil=texture(dirt,p*.26).rgb;
	vec3 c=texture(paving,p*.241,-.53).rgb;
	vec3 cn=texture(paving_n,p*.241,-.25).rgb;
	vec3 grass=texture(lawn,p*.209,-.3).rgb;
	vec3 col=(a*1.06+b*.53)*vec3(.245,.259,.275);
	col*=mix(.71,1.26,m)*mix(.78,1.18,n);
	float wet=smoothstep(1.17,1.41,m*.82+n*.54+detail*.21+grain*.052);
	float crack=band(fog(p*.63+detail*.15+grain*.044),.5,.003,.025)*smoothstep(.47,.67,n);
	col*=1.-.57*crack;
	float groove=band(seam(x-1.57,3.03),.82,.28,.16);
	col*=1.-.16*groove*smoothstep(6.,10.,z);
	float gutter=band(side,5.94,.22,.13);
	col=mix(col,col*.45+soil*.22,gutter);
	// Distressed lane dividers, crossings and a staggered stop line on each approach.
	float zebra=span(z,6.61,8.32,aa)*band(seam(x-.365,.73),0.,.213,aa)*(1.-smoothstep(5.52,5.65,x));
	float stop=band(z,9.17,.16,aa)*span(x,.15,5.6,aa)*step(.0,q.y*q.x);
	float split=band(x,3.02,.052,aa)*step(9.68,z)*band(seam(z-.2,5.4),0.,1.36,aa);
	float edge=band(side,5.68,.058,aa)*step(8.4,z);
	float median=band(x,.136,.055,aa)*smoothstep(8.78,8.84,z);
	float wear=clamp(.62+detail*.42+(grain-.64)*.52-.47*wet-.59*crack,0.,1.);
	wear*=smoothstep(.36,.68,n*.36+detail*.5+grain*.48);
	col=mix(col,vec3(.696,.686,.585)*(.76+.53*grain),max(max(zebra,stop),max(edge,split))*wear);
	col=mix(col,vec3(.94,.51,.075),median*wear);
	// Two distinct curved sets of braking marks across the junction.
	float skid=band(abs(length(p-vec2(-8.3,-9.4))-13.3),.81,.118,aa+.027)*span(p.x,-9.,6.,.6)*span(p.y,-8.,6.,1.5);
	skid+=band(abs(p.x-.19*p.y-.013*p.y*p.y+2.74),.8,.128,.052)*span(p.y,-9.,10.,2.);
	col*=1.-min(1.,skid)*(.38+.31*n)*(.82+.18*grain);
	float cover=length(vec2(q.x-3.9,seam(q.y-2.1,18.3)));
	float grate=span(cover,0.,.435,aa);
	float ribs=band(seam(p.x+p.y,.089),.0,.018,aa)*band(seam(p.x-p.y,.089),.0,.018,aa);
	col=mix(col,vec3(.103,.094,.083)*(.61+.57*ribs+.51*grain-.67*band(cover,.345,.029,aa)),grate);
	// Travertine slabs, shadowed joints and chipped curb stones.
	vec2 block=vec2(q.x/.566,q.y/.84+mod(floor(q.x/.566),2.)*.50);
	vec2 d=abs(fract(block+.5)-.5)*vec2(.566,.84);
	float grooves=min(d.x,d.y);
	float curb=span(side,6.18,6.48,aa);
	float curbjoint=seam(q.y,.82);
	grooves=mix(grooves,min(curbjoint,min(abs(side-6.19),abs(side-6.48))),curb);
	float joint=1.-smoothstep(.007,.022+aa*.56,grooves+grain*.009);
	float highlight=band(grooves,.031,.009,aa*.66);
	vec3 tile=c*vec3(.75,.705,.69)*(.76+.26*hash(floor(block))+.21*m);
	tile*=vec3(1.-.71*joint+.18*highlight+.21*curb);
	float paint=step(.5,fract((q.y+.005)/1.64));
	tile=mix(tile,mix(vec3(.058,.052,.048),vec3(.84,.505,.071),paint),curb*wear*.92*(1.-joint));
	col=mix(col,tile,pavement);
	vec3 park=mix(grass*vec3(.83,.74,.57),soil,smoothstep(.44,.79,m*.5+n*.47+detail*.27));
	col=mix(col,park,verge);
	col*=1.-.43*band(side,6.12,.064,.092)-.22*band(side,8.72,.03,.12);
	float puddle=wet*(1.-pavement);
	col=mix(col,col*.63+vec3(.046,.052,.065),puddle);
	ALBEDO=clamp(col,vec3(.007),vec3(.92));
	ROUGHNESS=mix(.83,.245,puddle);
	SPECULAR=mix(.24,.75,puddle);
	NORMAL_MAP=vec3(mix(an.xy,cn.xy,pavement),1.);
	NORMAL_MAP_DEPTH=.84-.54*puddle;
}
