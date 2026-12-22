shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
#include "res://maps/flora/wind.gdshaderinc"

uniform sampler2D bark_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color=vec4(1.0);
uniform bool shrub=false;
varying float foot;

void vertex() {
    float stem_height=max(VERTEX.y-MODEL_MATRIX[3].y,0.0);
    float bend=shrub?0.235*smoothstep(0.02,0.60,stem_height):smoothstep(0.32,3.8,stem_height);
    VERTEX+=crown_bend(VERTEX,TIME)*bend;
    foot=shrub?0.0:1.0-smoothstep(0.09,1.35,stem_height);
}

void fragment() {
    float seam=smoothstep(0.22,0.423,abs(fract(UV.x)-0.5));
    vec3 wide=mix(texture(bark_map,UV).rgb,texture(bark_map,UV+vec2(0.5,0.317)).rgb,seam);
    vec3 grain=texture(bark_map,UV*vec2(2.0,2.83)+vec2(0.153,0.06)).rgb;
    float ridge=dot(grain,vec3(0.24,0.63,0.13));
    // Damp wood and an irregular cool lichen band around the root flare.
    float lichen=foot*smoothstep(0.072,0.315,ridge);
    vec3 wood=mix(wide,grain,0.24)*COLOR.rgb*tint.rgb;
    ALBEDO=mix(wood,wood*vec3(0.72,1.17,0.74)+vec3(0.012,0.017,0.004),lichen)*(1.0-0.26*foot);
    // Physical height gradients from the actual grain, scaled to millimetres.
    // VERTEX and NORMAL are both in view space in the fragment stage.
    vec3 dpdx=dFdx(VERTEX),dpdy=dFdy(VERTEX);
    vec3 bx=cross(dpdy,NORMAL),by=cross(NORMAL,dpdx);
    float det=dot(dpdx,bx);
    float relief=0.008*(dot(wide,vec3(0.25,0.65,0.10))+0.55*ridge);
    vec3 grad=sign(det)*(dFdx(relief)*bx+dFdy(relief)*by);
    NORMAL=normalize(max(1.0e-8,abs(det))*NORMAL-grad);
    ROUGHNESS=clamp(0.94-0.17*foot-0.24*ridge,0.58,0.94);
    SPECULAR=0.22;
    EMISSION=ALBEDO*vec3(0.08,0.067,0.054);
}
