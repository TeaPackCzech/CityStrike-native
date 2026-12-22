shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_lambert;
#include "res://maps/flora/wind.gdshaderinc"

uniform sampler2D leaf_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D twig_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float cutoff=0.29;
uniform bool branch=false;
uniform bool shrub=false;
uniform bool world_space_shoot=false;
varying float young;

void vertex() {
    vec3 p=VERTEX;
    float stem_height=max(p.y-MODEL_MATRIX[3].y,0.0);
    float bend=shrub?0.235*smoothstep(0.02,0.60,stem_height):smoothstep(0.32,3.8,stem_height);
    if(world_space_shoot){bend=1.0;}
    VERTEX+=crown_bend(p,TIME)*bend;
    // The projected atlas rows run from the petiole up to each leaf tip.
    float tip=fract(UV.y*2.0);
    float ripple=sin(dot(p,vec3(4.15,1.97,-3.53))-TIME*7.26);
    VERTEX+=NORMAL*(ripple*tip*bend*0.010);
    NORMAL=normalize(NORMAL+vec3(0.115,0.17,-0.070)*(ripple*tip));
    float colour_wave=sin(dot(p,vec3(0.84,1.46,0.41)));
    float cool=sin(dot(p,vec3(-2.01,0.74,2.52)));
    young=clamp(0.2+0.52*tip+0.22*colour_wave+0.11*cool,0.0,1.0);
    COLOR.rgb*=mix(vec3(0.78,0.85,1.08),vec3(1.23,1.078,0.76),young);
}

void fragment() {
    vec4 spray=texture(leaf_map,UV);
    // Branch detail only reduces coverage. A transparent base texel can never
    // reach the cutoff, so don't shade it or sample the fine twig atlas.
    if(spray.a<cutoff)discard;
    if(branch) {
        // Keep the large branch outline but resolve each elongated crown card
        // into small leaflets with real gaps. The atlas has three twig tiles.
        vec2 cell=fract(2.0*UV);
        float tile=min(2.0,floor(UV.x*2.0)+2.0*(1.0-floor(UV.y*2.0)));
        vec2 skew=mat2(vec2(1.89,0.42),vec2(-0.31,4.27))*cell+vec2(0.42,0.17);
        vec2 fold=abs(2.0*fract(0.5*skew)-1.0);
        vec4 fine=texture(twig_map,vec2((tile+0.02+0.96*fold.x)/3.0,0.512+0.472*fold.y));
        float near_leaf=1.0-smoothstep(34.0,100.0,length(VERTEX));
        spray.a*=mix(0.42+0.58*fine.a,0.084+0.916*fine.a,near_leaf);
        spray.rgb=mix(spray.rgb,fine.rgb,0.60*fine.a);
    }
    if(spray.a<cutoff)discard;
    ALPHA=spray.a;
    ALPHA_SCISSOR_THRESHOLD=cutoff;
    float lum=dot(spray.rgb,vec3(0.216,0.712,0.072));
    vec3 pigment=mix(spray.rgb,vec3(lum),0.29)*COLOR.rgb*vec3(1.05,0.89,0.88);
    ALBEDO=pigment*vec3(0.92,0.93,0.86);
    float edge=1.0-clamp(abs(dot(VIEW,NORMAL)),0.0,1.0);
    float transmission=0.55+0.47*young+0.29*edge*edge;
    BACKLIGHT=pigment*vec3(0.43,0.34,0.10)*transmission;
    EMISSION=pigment*vec3(0.061,0.081,0.046)*(0.86+0.57*edge*edge);
    ROUGHNESS=0.83-young*0.21;
    SPECULAR=0.17+0.095*young;
}
