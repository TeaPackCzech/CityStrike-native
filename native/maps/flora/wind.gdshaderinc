// Shared travelling pressure front in map metres. A leaf card, the separate
// supporting shoot, its shadow and its reflection share the same world field.
float pressure_front(vec3 p,float t) {
    return 0.53 + 0.32*sin(dot(p.xz,vec2(0.277,0.153))-1.19*t)
                + 0.15*sin(dot(p.xz,vec2(0.64,-0.21))-2.63*t+0.12*p.y);
}

vec3 crown_bend(vec3 p,float t) {
    float gust=pressure_front(p,t);
    float wave=sin(dot(p,vec3(0.36,-0.21,0.174))-2.04*t);
    float flutter=sin(dot(p,vec3(2.84,1.35,-1.44))-5.13*t);
    float push=(0.019+gust*0.058)*(0.40+wave);
    float tip=gust*flutter;
    return vec3(push+0.010*tip,-0.005*tip-0.007*wave,0.42*push-0.013*tip);
}
