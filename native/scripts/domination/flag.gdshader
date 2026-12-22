shader_type spatial;
render_mode cull_disabled;
uniform vec3 cloth : source_color;
uniform float phase;
uniform float team;
void vertex() {
    float x = UV.x;
    float t = TIME*4.4 + phase;
    float gust = sin(6.7*x-t) + .36*sin(13.0*x-1.6*t+UV.y*1.7);
    VERTEX.z += x*(.23*gust+.06*sin(t*.4));
    VERTEX.y += x*(.067*sin(7.5*x-t+UV.y)-.10);
    VERTEX.x -= x*.065*(1.+cos(6.7*x-t));
    NORMAL = normalize(vec3(-.72*x*cos(6.7*x-t),0.,1.));
}
void fragment() {
    vec2 p = (UV-.5)*vec2(1.65,1.);
    float d = abs(p.x)+abs(p.y);
    float emblem = 1.-smoothstep(.030,.042,abs(d-.292));
    if (team > 2.5) {
        emblem = 1.-smoothstep(.037,.045,abs(abs(p.x)-.12+p.y*.46));
        emblem *= 1.-smoothstep(.21,.22,abs(p.y));
    }
    float hem = 1.-step(.038,min(UV.y,1.-UV.y));
    vec3 ink = team < 1. ? vec3(.045,.09,.13) : vec3(.98);
    vec3 color = mix(cloth,ink,max(hem,emblem));
    float weave = .96+.04*sin(UV.y*540.);
    ALBEDO = color*weave;
    EMISSION = color*.34;
    ROUGHNESS = .92;
    if (!FRONT_FACING) NORMAL = -NORMAL;
}
