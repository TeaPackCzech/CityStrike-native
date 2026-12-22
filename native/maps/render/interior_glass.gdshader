shader_type spatial;
render_mode cull_disabled;
uniform sampler2D room_map : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
void fragment(){
    vec3 n_world=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
    vec3 eye_dir=normalize((INV_VIEW_MATRIX*vec4(VIEW,0.0)).xyz);
    vec3 east=normalize(vec3(n_world.z,0.0,-n_world.x));
    vec2 slope=vec2(dot(east,eye_dir),eye_dir.y)/max(.37,dot(n_world,eye_dir));
    vec2 tile=floor(UV*4.0);
    vec2 near_uv=fract(UV*4.0);
    vec2 back_uv=clamp(near_uv-.104*slope,vec2(.045),vec2(.955));
    vec3 room=texture(room_map,(tile+back_uv)/4.0).rgb;
    vec2 rim=min(near_uv,1.0-near_uv);
    float shade=smoothstep(.015,.083,min(rim.x,rim.y));
    vec3 reflected=reflect(-eye_dir,n_world);
    float sky_band=smoothstep(-.26,.39,reflected.y);
    float fres=pow(1.0-clamp(dot(n_world,eye_dir),0.0,1.0),3.0);
    ALBEDO=COLOR.rgb*room*(.44+.43*shade);
    EMISSION=room*.32+mix(vec3(.012,.017,.021),vec3(.044,.075,.105),sky_band)*(.63+1.7*fres);
    // Slight waviness of period glazing. The room remains behind the reflected sky.
    float fold=sin((near_uv.x+tile.x)*45.0-0.1*slope.x)*sin(near_uv.y*5.2);
    float gleam=smoothstep(.04,.31,reflected.y+fold*.022);
    EMISSION*=mix(.74,1.0,shade);
    EMISSION+=vec3(.029,.033,.039)*(gleam+.14*fold)*shade;
    ALBEDO*=.76+.24*shade;
    ROUGHNESS=.116+fold*.028+.04*(1.0-shade);
    METALLIC=.25;
    SPECULAR=.65;
}
