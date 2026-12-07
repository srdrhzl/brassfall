shader_type spatial;
render_mode cull_disabled;
uniform sampler2D cloth : source_color, filter_linear_mipmap_anisotropic;
uniform bool upper;
uniform float fling=0.0;
varying float edge;
void vertex(){
    edge=UV2.x;
    float side=COLOR.b*2.0-1.0;
    VERTEX+=fling*(COLOR.r*vec3(0.16*side,-0.12,0.18*side)+COLOR.g*vec3(0.12*side,0.10,-0.24*side));
}
void fragment(){
    if ((upper && edge<0.0)||(!upper && edge>=0.0)) discard;
    vec3 fabric=texture(cloth,UV).rgb;
    float band=1.0-smoothstep(0.0,0.085,abs(edge));
    ALBEDO=mix(fabric,fabric*vec3(0.54,0.19,0.16),band);
    ROUGHNESS=mix(0.85,0.55,band);
}
