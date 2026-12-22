shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
uniform bool fine=false;
void vertex(){
    if(fine){
        vec3 base=(MODEL_MATRIX*vec4(0.0,0.0,0.0,1.0)).xyz;
        VERTEX*=1.0-smoothstep(20.0,51.0,length(base-CAMERA_POSITION_WORLD));
    }
}
void fragment(){
    vec3 sky_normal=normalize((VIEW_MATRIX*vec4(0.0,1.0,0.0,0.0)).xyz);
    NORMAL=normalize(NORMAL*.36+sky_normal*.83);
    ALBEDO=COLOR.rgb;
    ROUGHNESS=.89;
    EMISSION=COLOR.rgb*.17;
    SPECULAR=.12;
}
