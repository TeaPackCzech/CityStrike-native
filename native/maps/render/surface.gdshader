shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D surface_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float bump_strength=.25;
uniform float roughness=.85;
uniform float tint=.012;
uniform int family=0;
uniform sampler2D baked_visibility: filter_linear,repeat_disable;
varying vec3 world_p;
void vertex() { world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment() {
    vec3 ptx=texture(surface_map,UV).rgb;
    float y=dot(ptx,vec3(.2126,.7152,.0722));
    float stain=texture(surface_map,UV*vec2(.351,.683)).r;
    float weather=clamp(.895+stain*.37,.905,1.064);
    float value=clamp(.51+sqrt(y)*1.16,.52,1.43);
    if(family==1) value=clamp(.895+(sqrt(y)-.38)*.36,.74,1.08);
    else if(family==2) value=clamp(.52+sqrt(y)*1.23,.56,1.42);
    else if(family==3) value=clamp(.50+sqrt(y)*1.25,.48,1.33);
    else if(family==4) value=clamp(.58+sqrt(y)*.88,.5,1.28);
    vec3 treatment=vec3(1.0);
    if(family==5) {
        vec2 planks=UV*2.6;
        float course=planks.y/.145;
        float row=floor(course),q=abs(fract(course)-.5);
        float random_tone=fract(37.4*fract(row*.73143));
        float pixel=max(.005,fwidth(course));
        float seam=smoothstep(.467-pixel*.49,.486+pixel*.27,q);
        float cut=smoothstep(.401,.435,q)*(1.0-seam);
        float pins=length(vec2(abs(abs(planks.x)-1.114),q*.145));
        float rivet=1.0-smoothstep(.006,.011+pixel*.017,pins);
        float wear=.88+.236*random_tone;
        treatment=vec3(1.0,.927,.823)*wear*(1.0-.81*seam+.086*cut-.57*rivet);
        treatment=mix(vec3(.91,.855,.793),treatment,1.0-smoothstep(.14,.55,pixel));
    }
    vec3 hue=family==1?vec3(1.075,1.025,.91):vec3(1.0);
    ALBEDO=COLOR.rgb*hue*weather*value*mix(vec3(1.0),ptx/max(.09,y),tint)*treatment;
    NORMAL_MAP=texture(normal_map,UV).rgb;
    float cavity=clamp(.65+1.6*y,.62,1.0);
    float sheen=roughness+clamp((stain-y)*.34,-.13,.1);
    float detail=bump_strength;
    if(family==1||family==2) {
        vec4 irradiance=texture(baked_visibility,world_p.xz/512.0+0.5);
        float height=max(0.0,world_p.y-irradiance.r*(255.0/14.0));
        float near_ground=1.0-smoothstep(.03,.46+stain*2.7,height);
        float damp=1.0-smoothstep(.025,.20+stain*.14,height);
        float facing=abs((INV_VIEW_MATRIX * vec4(NORMAL,0.0)).y);
        float occluded=mix(.22,.38,irradiance.a)*(1.0-smoothstep(.5,11.0,height));
        float fleck=texture(surface_map, UV*vec2(2.07,1.94)+vec2(.36,.11)).r;
        float patina=clamp(.905+fleck*.42+stain*.13,.87,1.127);
        if(family==2) {
            patina*=clamp(.76+sqrt(y)*.61,.71,1.22);
            vec3 moss=mix(vec3(.44,.49,.25),vec3(.69,.78,.47),patina-.6);
            ALBEDO*=mix(vec3(1.),moss,near_ground*smoothstep(.034,.32,stain)*.88);
            detail*=1.24;
        }else{
            float downpour=texture(surface_map,UV*vec2(2.32,.219)).r;
            patina*=clamp(.968+downpour*.20,.936,1.05);
            ALBEDO*=mix(vec3(1.),vec3(.77,.71,.64),near_ground*(.52+downpour));
            detail=max(.26,detail*1.14);
        }
        ALBEDO*=patina*(1.0-.18*damp);
        AO=(1.0-occluded*(1.0-facing*.77))*(1.0-.40*damp)*mix(1.0,cavity,.68);
        AO_LIGHT_AFFECT=.28;
        sheen-=.17*damp;
    } else if(family==3) {
        detail*=1.32;
        ALBEDO*=.91+clamp(stain*.73,0.0,.22);
        AO=mix(.55,1.0,cavity);
        sheen-=.095;
    } else if(family==5) {
        detail*=1.18;
        sheen-=.12;
    }
    NORMAL_MAP_DEPTH=detail;
    ROUGHNESS=clamp(sheen,.19,.99);
}
