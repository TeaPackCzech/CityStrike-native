shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
uniform sampler2D leaf_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D twig_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float cutoff=.29;
uniform bool branch=false;
void fragment() {
    vec4 bough=texture(leaf_map,UV);
    if(branch) {
        float distance=length(VERTEX);
        float detail=.54*(1.0-smoothstep(12.0,44.0,distance));
        vec2 cell=fract(UV*2.0);
        float tile=floor(UV.x*2.0)+2.0*(1.0-floor(UV.y*2.0));
        vec4 tip=texture(twig_map,vec2((tile+cell.x)/3.0,.5+.5*cell.y));
        tip.rgb*=mix(vec3(.87,.86,1.08),vec3(.79,.87,.79),step(1.5,tile));
        vec2 pair_uv=mat2(vec2(1.71,.32),vec2(-.23,3.83))*cell+vec2(.42,.17);
        vec2 fold_uv=abs(2.0*fract(.5*pair_uv)-1.0);
        vec4 fine=texture(twig_map,vec2((tile+.02+.96*fold_uv.x)/3.0,.512+.472*fold_uv.y));
        float coverage=clamp(bough.a+.24*tip.a,0.0,1.0);
        float a=mix(bough.a,tip.a,detail);
        float close=1.0-smoothstep(18.0,52.0,distance);
        a=mix(a,coverage*mix(.28,1.0,smoothstep(.085,.61,fine.a)),.62*close);
        float soft=a+.115*detail*bough.a*(1.0-tip.a);
        vec3 broad=mix(bough.rgb*bough.a,tip.rgb*tip.a,detail);
        vec3 leaf=mix(broad/max(.04,mix(bough.a,tip.a,detail)),fine.rgb,.45*close*fine.a);
        bough=vec4(leaf*a*mix(1.0,.82+.31*fine.a,close)/max(.02,a),soft);
    }
    float y=dot(bough.rgb,vec3(.216,.712,.072));
    vec3 col=mix(bough.rgb,vec3(y),.263)*vec3(1.075,.939,1.08)*COLOR.rgb;
    ALBEDO=col*vec3(.83,.88,.81);
    ALPHA=bough.a;
    ALPHA_SCISSOR_THRESHOLD=cutoff;
    ROUGHNESS=.82;
    SPECULAR=.24;
    EMISSION=col*vec3(.13,.16,.10)*(.82+.61*pow(1.0-abs(dot(VIEW,NORMAL)),2.0));
    BACKLIGHT=col*vec3(.22,.18,.07);
}
