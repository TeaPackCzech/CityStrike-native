shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D reflection_map : source_color, filter_linear_mipmap,repeat_disable;
uniform bool reflection_available=false;
varying vec3 world_pos;
void vertex() { world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
// Same periodic normal pattern and four overlapping scales as the source lake.
vec2 source_ripple(vec2 uv){
    vec2 p=fract(uv)*TAU;
    return vec2(24.0*sin(p.x*7.0+p.y*9.0)+32.0*cos(p.y*13.0+p.x*4.0+cos(p.y*9.0)*1.5),
        21.0*cos(p.x*14.0-p.y*7.0)+32.0*sin(p.y*35.0+p.x*3.0+sin(p.x*12.0)*2.0))/255.0;
}
void fragment() {
    vec2 p=world_pos.xz*5.8;
    float t=13.0+TIME*.32;
    vec2 ripple=.5*(source_ripple(p/103.0+vec2(t/17.0,t/29.0))+
        source_ripple(p/107.0-vec2(t/-19.0,t/31.0))+
        source_ripple(p/vec2(234.0,94.0)+vec2(t/101.0,t/97.0))+
        source_ripple(p/vec2(58.0,156.0)-vec2(t/109.0,t/-113.0)));
    vec3 surface_normal=normalize(vec3(ripple.x*.25,.87,ripple.y*.38));
    vec3 eye_world=normalize(CAMERA_POSITION_WORLD-world_pos);
    float fresnel=.15+.85*pow(1.0-clamp(dot(eye_world,surface_normal),0.0,1.0),5.0);
    float distance_to_eye=length(CAMERA_POSITION_WORLD-world_pos);
    vec2 distortion=surface_normal.xz*(.001+1.0/max(2.0,distance_to_eye))*1.04;
    vec2 coords=vec2(SCREEN_UV.x,1.0-SCREEN_UV.y)+distortion*vec2(1.0,-1.0);
    vec3 mirrored=texture(reflection_map,clamp(coords,vec2(.002),vec2(.998))).rgb;
    vec3 water=vec3(.013,.041,.044);
    NORMAL_MAP=vec3(.5+ripple*.16,1.0);
    NORMAL_MAP_DEPTH=.48;
    ALBEDO=water;
    ROUGHNESS=clamp(.096+length(ripple)*.21,.09,.19);
    METALLIC=.12;
    SPECULAR=.65;
    if(reflection_available){
        ALBEDO*=.27;
        METALLIC=.018;
        SPECULAR=.165;
        vec3 reflected=vec3(.005,.012,.014)+mirrored*vec3(.51,.62,.68);
        EMISSION=mix(water,reflected,clamp(.29+fresnel*.71,0.0,1.0));
    }
}
