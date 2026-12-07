shader_type spatial;
render_mode cull_disabled;
uniform sampler2D cloth : source_color, filter_linear_mipmap_anisotropic;
uniform bool upper;
uniform float fling=0.0;
uniform float contact_bend = 0.0;
uniform vec3 root_l;
uniform vec3 hinge_l;
uniform vec3 root_r;
uniform vec3 hinge_r;
varying float edge;

vec3 rotate_joint(vec3 point, vec3 axis, float angle) {
    return point*cos(angle) + cross(axis,point)*sin(angle) + axis*dot(axis,point)*(1.0-cos(angle));
}

void vertex(){
    edge = UV2.x;
    float left = COLOR.b;
    float side = left*2.0-1.0;
    vec3 pivot = mix(root_r,root_l,left);
    vec3 hinge = mix(hinge_r,hinge_l,left);
    float swing = 1.0-exp(-4.0*fling)*cos((6.0+left)*fling);
    float lag = smoothstep(0.04+0.10*left,0.75,fling);
    float distal = UV2.y * ((upper ? -0.92 : 1.15)*lag + 0.32*contact_bend);
    float proximal = (upper ? COLOR.r : COLOR.g) * (swing+0.25*contact_bend);
    vec3 bend_axis = vec3(1.0,0.0,0.0);
    vec3 swing_axis = normalize(vec3(upper ? -0.6 : 0.9,0.16*side,side*(upper ? 0.8 : 0.24)));
    float angle = proximal * (upper ? 0.68 : -0.42) * (0.84+0.32*left);
    vec3 bent = hinge + rotate_joint(VERTEX-hinge,bend_axis,distal);
    VERTEX = pivot + rotate_joint(bent-pivot,swing_axis,angle);
    NORMAL = rotate_joint(rotate_joint(NORMAL,bend_axis,distal),swing_axis,angle);
}
void fragment(){
    if ((upper && edge<0.0)||(!upper && edge>=0.0)) discard;
    vec3 fabric=texture(cloth,UV).rgb;
    float band=1.0-smoothstep(0.0,0.085,abs(edge));
    ALBEDO=mix(fabric,fabric*vec3(0.54,0.19,0.16),band);
    ROUGHNESS=mix(0.85,0.55,band);
}
