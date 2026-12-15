shader_type spatial;
render_mode cull_disabled;
uniform sampler2D cloth : source_color, filter_linear_mipmap_anisotropic;
uniform bool upper;
varying float edge;
void vertex(){
    // Model-space bound, independent of the world scale of large enemies.
    if (any(isnan(VERTEX)) || any(isinf(VERTEX)) || dot(VERTEX,VERTEX)>16.0) VERTEX=vec3(0.0);
    edge=UV2.x;
}
void fragment(){
    if ((upper && edge<0.0)||(!upper && edge>=0.0)) discard;
    vec3 fabric=texture(cloth,UV).rgb;
    float band=1.0-smoothstep(0.0,0.085,abs(edge));
    ALBEDO=mix(fabric,fabric*vec3(0.54,0.19,0.16),band);
    ROUGHNESS=mix(0.85,0.55,band);
}
