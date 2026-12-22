shader_type spatial;
render_mode cull_disabled;
uniform sampler2D bark_map : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform vec4 tint : source_color=vec4(1.0);
void fragment(){
    float az=abs(fract(UV.x)-.5);
    float blend=smoothstep(.22,.423,az);
    vec3 bark=mix(texture(bark_map,UV).rgb,texture(bark_map,UV+vec2(.5,.317)).rgb,blend);
    vec3 grain=texture(bark_map,UV*vec2(2.0,2.83)+vec2(.153,.06)).rgb;
    ALBEDO=COLOR.rgb*tint.rgb*mix(bark,grain,.195);
    EMISSION=ALBEDO*vec3(.17,.135,.118);
    ROUGHNESS=.92;
}
