shader_type sky;
uniform sampler2D horizon : filter_linear, repeat_enable, source_color;
uniform sampler2D reflections : filter_linear, repeat_enable, source_color;
vec3 turn_y(vec3 d,float angle){float c=cos(angle),s=sin(angle);return vec3(c*d.x+s*d.z,d.y,-s*d.x+c*d.z);}
vec3 turn_x(vec3 d,float angle){float c=cos(angle),s=sin(angle);return vec3(d.x,c*d.y-s*d.z,s*d.y+c*d.z);}
vec2 latlong(vec3 d){return vec2(fract(atan(d.z,d.x)/TAU+.5),.5-asin(clamp(d.y,-1.0,1.0))/PI);}
void sky() {
    vec3 dir=normalize(EYEDIR);
    if (AT_CUBEMAP_PASS) {
        COLOR=texture(reflections,latlong(turn_y(dir,.83))).rgb*.445;
    } else {
        vec3 rotated=turn_x(turn_y(dir,-2.61),-.105);
        vec3 col=texture(horizon,latlong(rotated)).rgb*.64;
        vec3 sun=normalize(vec3(-.84,.46,-.64));
        float dot_sun=clamp(dot(dir,sun),0.0,1.0);
        float angular=acos(dot_sun);
        float disk=1.0-smoothstep(.005,.010,angular);
        float halo=exp(-angular*10.0)+.20*exp(-angular*3.4);
        col+=vec3(1.0,.56,.27)*(disk*12.0+halo*.92);
        col+=vec3(.15,.08,.025)*pow(dot_sun,12.0);
        COLOR=col;
    }
}
