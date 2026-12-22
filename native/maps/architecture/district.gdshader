shader_type spatial;
render_mode cull_disabled, diffuse_burley;
float boxmask(vec2 v, vec2 ext, float fw) {
    vec2 d=abs(v)-ext;
    return 1.0-smoothstep(-fw,fw,max(d.x,d.y));
}
void fragment(){
    vec2 cell=fract(UV)-vec2(.5,.485);
    vec2 id=floor(UV);
    float vary=fract(sin(dot(id+COLOR.rb,vec2(67.57,24.09)))*711.1);
    float seed=COLOR.g;
    vec3 stucco=mix(vec3(.48,.422,.348),vec3(.39,.448,.46),smoothstep(.15,.83,seed));
    stucco=mix(stucco,vec3(.51,.32,.227),smoothstep(.46,.93,COLOR.r));
    stucco*=.755+.36*COLOR.r;
    float aa=clamp(.65*max(fwidth(UV.x),fwidth(UV.y)),.002,.11);
    float corner=min(UV.x,UV2.x-UV.x);
    float top=1.0-smoothstep(.04-aa,.066+aa,UV.y);
    float plinth=smoothstep(UV2.y-.21-aa,UV2.y-.21+aa,UV.y);
    vec3 finish=stucco*(.68+.29*smoothstep(.0,.63,UV2.y-UV.y))*(1.0-.27*plinth);
    finish=mix(finish,vec3(.56,.51,.437),.67*top);
    if(UV2.x>.5 && id.y<UV2.y && id.y>=0.0) {
        float w=.189+.043*seed;
        bool door=(id.y>UV2.y-1.5 && abs(id.x-floor(UV2.x*COLOR.b))<.2 && UV2.x>=3.0);
        if(door) {cell.y-=.151;w=.253;}
        float h=door?.326:.241;
        float fascia=boxmask(cell,vec2(w+.054,h+.044),aa);
        float glass=boxmask(cell,vec2(w,h),aa);
        vec3 recess=mix(vec3(.019,.032,.052),vec3(.132,.162,.179),vary);
        recess*=.62+.5*smoothstep(-h,.14,cell.y);
        vec3 frame=vec3(.602,.563,.493);
        if(door){recess=vec3(.081,.053,.042);frame=vec3(.291,.214,.149);}
        float pane=min(abs(cell.x),abs(cell.y+.093));
        float bar=(1.0-smoothstep(.006-aa,.014+aa,pane))*(1.0-smoothstep(.022,.067,aa));
        vec3 sill=mix(frame,vec3(.14,.124,.11),smoothstep(h+.012,h+.04,-cell.y));
        finish=mix(finish,sill,fascia);
        finish=mix(finish,mix(recess,frame,bar*.64),glass);
        finish*=.80+.20*smoothstep(.0,.09,corner);
        ROUGHNESS=mix(.88,.264,glass);
        SPECULAR=mix(.26,.39,glass);
    }else{ROUGHNESS=.88;}
    ALBEDO=finish;
}
