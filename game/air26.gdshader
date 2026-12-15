shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
uniform bool winter;
varying vec4 hue;
varying float leaf;
varying float fold;
void vertex(){
	vec3 p=MODEL_MATRIX[3].xyz;
	vec4 s=INSTANCE_CUSTOM;
	float phase=s.y*6.283;
	float t=TIME*(.53+.63*s.z)+phase;
	vec2 q=VERTEX.xy;
	leaf=0.;
	fold=0.;
	if(winter){
		// Spin up only just above the causeway. Wrap each flurry independently.
		float a=fract(p.y+TIME*(.23+.06*s.x));
		float wind=sin(.28*p.x+.55*TIME);
		p.x+=a*10.-5.;
		p.y=.09+sin(a*3.14159)*(.14+s.w*s.w*1.55)*(.66+.34*wind);
		p.z+=.37*cos(a*6.28+phase);
		q*=vec2(.10+.15*s.z,.018+.036*s.y);
		q.y+=q.x*(.26-.52*a)*s.w;
		hue=vec4(.83,.93,1.,(.21+.46*s.z)*sin(a*3.14));
	}else{
		leaf=step(.876,s.w);
		float a=fract(p.y+TIME*(.054+s.z*.065));
		p.y=mix(.35+8.*p.y+.32*sin(t),9.*(1.-a)+.18,leaf);
		p.x+=1.31*sin(.71*t)+.35*sin(t*2.47)+leaf*(a-.5)*5.;
		p.z+=.61*cos(t)+.44*sin(p.x*.52+t);
		float flare=smoothstep(-.18,.98,sin(t*2.+p.z)*.45+.55*sin(p.x*.88+t*.21));
		float vis=mix(.24+.61*flare, .96*smoothstep(.0,.09,a)*(1.-smoothstep(.88,1.,a)),leaf);
		float roll=sin(t*3.+p.x)*1.4+phase;
		fold=sin(t*4.1);
		q*=mix(vec2(.038+.094*s.x*s.x),vec2(.13+.095*s.y,.115*(.1+.9*abs(fold))),leaf);
		q=mat2(vec2(cos(roll),sin(roll)),vec2(-sin(roll),cos(roll)))*q;
		vec3 tint=mix(vec3(.53,.68,.23),vec3(.99,.61,.12),s.x)*(.75+.25*fold);
		hue=vec4(mix(vec3(1.,.902,.58),tint,leaf),vis);
	}
	vec4 v=VIEW_MATRIX*vec4(p,1.);
	v.xy+=q;
	POSITION=PROJECTION_MATRIX*v;
}
void fragment(){
	vec2 x=UV*2.-1.;
	float r2=dot(x,x);
	float w=exp(-r2*4.)*.42+.58*(1.-smoothstep(.03,.15,r2));
	if(leaf>.5){
		x.y+=.23*(1.-x.x*x.x)*fold;
		w=1.-smoothstep(.78,1.,abs(x.y)+x.x*x.x);
		w*=.80+.20*step(0.,x.y);
	}
	ALBEDO=hue.rgb;
	ALPHA=w*hue.a;
}
