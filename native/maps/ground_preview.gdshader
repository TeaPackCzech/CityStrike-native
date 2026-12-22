shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D mask_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D lawn : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_lawn : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tarmac : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pavers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_ao : filter_linear_mipmap, repeat_disable;
uniform sampler2D lawn_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D baked_visibility:filter_linear,repeat_disable;
varying vec3 world_pos;
vec2 source_uv(vec2 uv) { return vec2(uv.x,-uv.y); }
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
    vec2 gUV = vec2(world_pos.x,-world_pos.z) / 4.0;
    vec2 footprint_uv=source_uv(gUV/128.0)+0.5;
    vec4 shade_tex=texture(ground_ao,footprint_uv);
    if(shade_tex.a<.55) discard;
    vec3 layoutRGB = texture(mask_map,footprint_uv).rgb;
    float cover = clamp(dot(layoutRGB,vec3(1)),0.0,1.0);
    float stonePavement = layoutRGB.g;
    vec2 gX=dFdx(gUV),gY=dFdy(gUV);
    vec2 biasUV=mat2(vec2(.8,.6),vec2(-.6,.8))*gUV;
    vec2 biasX=mat2(vec2(.8,.6),vec2(-.6,.8))*gX;
    vec2 biasY=mat2(vec2(.8,.6),vec2(-.6,.8))*gY;
    vec2 sq=gUV*4.0-vec2(128.0,124.0);
    float plaza=1.0-smoothstep(0.0,1.5,max(abs(dot(sq,vec2(.967,-.255)))-38.0,abs(dot(sq,vec2(.255,.967)))-46.0));
    cover=max(cover,plaza);
    float delta=textureGrad(tarmac,source_uv(gUV*.11),source_uv(gX*.11),source_uv(gY*.11)).r;
    vec3 base=vec3(0.0),street=vec3(0.0),turf_normal=vec3(.5,.5,1.0),hard_normal=vec3(.5,.5,1.0);
    float wear=0.0;
    vec2 sn=gUV*4.0-vec2(108.245,121.496);
    vec2 qs=vec2(dot(sn,vec2(.9497,.3132)),dot(sn,vec2(-.3132,.9497)));
    vec2 qX=dFdx(qs),qY=dFdy(qs);
    float aa=max(.008,abs(qX.x)+abs(qY.x)+abs(qX.y)+abs(qY.y));
    float slab=qs.y/.354;
    vec2 grid=vec2(qs.x/.592+.5*mod(floor(slab),2.0),slab);
    vec2 st=abs(fract(grid)-.5);
    float proximity=(1.0-smoothstep(.032,.21,aa))*plaza;
    if(cover<1.0){
        vec3 turf=textureGrad(lawn,source_uv(gUV*.79),source_uv(gX*.79),source_uv(gY*.79)).rgb;
        vec3 largeTurf=textureGrad(macro_lawn,source_uv(gUV*.086),source_uv(gX*.086),source_uv(gY*.086)).rgb;
        vec3 closeLeaf=textureGrad(lawn,source_uv(biasUV*1.82),source_uv(biasX*1.82),source_uv(biasY*1.82)).rgb;
        float vigour=smoothstep(.047,.23,textureGrad(macro_lawn,source_uv(biasUV*.193),source_uv(biasX*.193),source_uv(biasY*.193)).g);
        vec3 moss=textureGrad(lawn,source_uv((biasUV+gUV*.72)*2.95),source_uv((biasX+gX*.72)*2.95),source_uv((biasY+gY*.72)*2.95)).rgb;
        float blades=dot(moss,vec3(.2126,.7152,.0722));
        vec3 sward=mix(mix(turf,closeLeaf,.41),largeTurf,.18)*clamp(.758+1.91*blades,.55,1.39);
        base=sward*mix(vec3(.76,.946,.65),vec3(.55,1.025,.8),vigour);
        float rootDry=1.0-smoothstep(.42,.925,shade_tex.r);
        base=mix(base,sward*vec3(1.33,.75,.66),rootDry*.81);
        turf_normal=textureGrad(lawn_normal,source_uv(gUV*.79),source_uv(gX*.79),source_uv(gY*.79)).rgb;
    }
    if(cover>0.0){
        // The layout mask uses exact endpoints on solid paving and asphalt.
        // Skip only zero-weight samples, keeping both gradients at every seam.
        vec3 c0=vec3(0.0),c1=vec3(0.0),c2=vec3(0.0);
        if(layoutRGB.b<1.0 && stonePavement<1.0) c0=textureGrad(pavers,source_uv(gUV),source_uv(gX),source_uv(gY)).rgb;
        if(layoutRGB.b<1.0 && stonePavement>0.0) c1=textureGrad(pavers,source_uv(gUV*1.96),source_uv(gX*1.96),source_uv(gY*1.96)).rgb;
        if(layoutRGB.b>0.0) c2=textureGrad(tarmac,source_uv(gUV*1.72),source_uv(gX*1.72),source_uv(gY*1.72)).rgb;
        vec3 lithic=mix(c0,c1,stonePavement);
        vec3 speckle=c2;
        float by=dot(lithic,vec3(.2126,.7152,.0722));
        lithic=mix(vec3(by),lithic,.18);
        lithic=max(vec3(.054),lithic*1.45-vec3(.102));
        street=mix(lithic*mix(vec3(1.23,1.22,1.19),vec3(.62,.67,.725),stonePavement),speckle,layoutRGB.b);
        wear=textureGrad(tarmac,source_uv(gUV*.322),source_uv(gX*.322),source_uv(gY*.322)).r;
        if(plaza>0.0){
            vec3 rock=textureGrad(pavers,source_uv(qs/3.3),source_uv(qX/3.3),source_uv(qY/3.3)).rgb;
            float mottling=dot(rock,vec3(.2126,.7152,.0722));
            street=mix(street,mix(street,vec3(mottling)*vec3(1.02,1.005,.96),.65),plaza);
            street*=mix(vec3(1.0),vec3(.87,.86,.84)*(1.0+wear*.86),plaza);
            float gap=max(st.x,st.y);
            float cell=fract(52.982*fract(dot(floor(grid),vec2(.06711,.00584))));
            float t=.84+.26*cell+.22*wear;
            float shade=1.0-.32*smoothstep(.467,.5,gap);
            vec3 gran=vec3(.86+.16*cell,.91+.11*cell,1.05-.026*cell);
            street*=mix(vec3(1.0),t*shade*gran,proximity*.82);
            vec2 apron=abs(qs);
            float walk=abs(max(apron.x-15.6,apron.y-19.4));
            float promenade=(1.0-smoothstep(3.12,3.12+aa,walk))*plaza;
            street*=mix(vec3(1.0),mix(vec3(.77,.82,.86),vec3(1.05,1.0,.96),smoothstep(.55,1.43,walk)),promenade);
        }
        float wh=max(abs(qs.x)-12.8,abs(qs.y)-18.9);
        float pl=length(qs-vec2(37.7,-.3))-6.64;
        float mark=min(abs(wh),abs(pl));
        for(int k=0;k<2;k++){
            vec2 b=qs-(k==0?vec2(21.28,22.34):vec2(21.90,-22.38));
            mark=min(mark,abs(max(abs(b.x),abs(b.y))-3.72));
        }
        float joint=1.0-smoothstep(.17,.17+aa,mark);
        float band=1.0-smoothstep(.086,.086+aa,mark);
        float sill=1.0-smoothstep(.022,.022+aa,abs(mark-.128));
        float edgeLines=(joint*.22+band*.26+sill*.29)*(1.0-smoothstep(.04,.31,aa));
        street*=1.0-edgeLines;
        // Reuse the same mask tests for the normal maps.
        vec3 n0=vec3(0.0),n1=vec3(0.0),n2=vec3(0.0);
        if(layoutRGB.b<1.0 && stonePavement<1.0) n0=textureGrad(paving_normal,source_uv(gUV),source_uv(gX),source_uv(gY)).rgb;
        if(layoutRGB.b<1.0 && stonePavement>0.0) n1=textureGrad(paving_normal,source_uv(gUV*1.96),source_uv(gX*1.96),source_uv(gY*1.96)).rgb;
        if(layoutRGB.b>0.0) n2=textureGrad(road_normal,source_uv(gUV*1.72),source_uv(gX*1.72),source_uv(gY*1.72)).rgb;
        hard_normal=mix(mix(n0,n1,stonePavement),n2,layoutRGB.b);
    }
    ALBEDO=mix(base*vec3(.56,.82,.65),street*vec3(.83,.94,1.09),cover)*(.74+.9*delta)*shade_tex.r;
    vec3 n=mix(turf_normal,hard_normal,cover)*2.0-1.0;
    n.xy*=mix(.51,.43,cover);
    vec4 fill=texture(baked_visibility,footprint_uv);
    float sky_factor=clamp(1.0-dot(fill.gba,vec3(.70,.384,.43)),.30,1.0);
    float dull=clamp(.45+delta*3.1,.38,1.0);
    ALBEDO*=mix(vec3(.81,.98,.79),mix(vec3(.99,.961,.896),vec3(.944,.973,1.04),dull),cover);
    ALBEDO*=.83+.17*sky_factor;
    AO=sky_factor;
    AO_LIGHT_AFFECT=.25;
    // Rounded curb of each block in the town square. Filter over a pixel at distance.
    vec2 inset=vec2(.5)-st;
    vec2 bevel=(vec2(1.)-smoothstep(vec2(.004),vec2(.032),inset))*sign(fract(grid)-.5);
    n.xy+=.32*bevel*proximity;
    NORMAL_MAP=normalize(n)*.5+.5;
    ROUGHNESS=mix(.88,clamp(.92-.19*dull+.14*wear,.54,.97),cover);
    SPECULAR=.29+.13*cover;
}
