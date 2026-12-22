shader_type spatial;
render_mode cull_disabled;
uniform sampler2D plate_map : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
void fragment(){
    float r=UV2.x;
    float m=UV2.y;
    vec3 col=COLOR.rgb*texture(plate_map,UV).rgb;
    float fres=pow(1.0-clamp(dot(VIEW,NORMAL),0.0,1.0),3.0);
    bool glass=(r>.102&&r<.115&&m>.6)||abs(r-.088)<.001;
    ALBEDO=col;
    ROUGHNESS=clamp(r,.045,1.0);
    METALLIC=clamp(m,0.0,1.0);
    CLEARCOAT=.58;
    CLEARCOAT_ROUGHNESS=.144;
    SPECULAR=.5;
    if(glass){
        EMISSION=mix(vec3(.023,.028,.034),vec3(.046,.065,.085),fres);
        METALLIC=mix(METALLIC,.41,(1.0-fres)*.66);
    }
    if(col.r>.55&&col.g<.08&&col.b<.045) EMISSION+=vec3(.08,.003,.001);
}
