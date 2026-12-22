shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float age = 0.0;
uniform float phase = 0.0;

float random_value(vec2 p) {
    vec3 a = fract(p.xyx * vec3(0.1031,0.1099,0.0973));
    a += dot(a,a.yzx+33.33);
    return fract((a.x+a.y)*a.z);
}

float noise_at(vec2 p) {
    vec2 grid = floor(p);
    vec2 u = smoothstep(vec2(0.0), vec2(1.0), fract(p));
    return mix(mix(random_value(grid),random_value(grid+vec2(1,0)),u.x),
               mix(random_value(grid+vec2(0,1)),random_value(grid+vec2(1,1)),u.x),u.y);
}

void vertex() {
    vec4 center = MODELVIEW_MATRIX * vec4(0,0,0,1);
    center.xy += VERTEX.xy * length(MODEL_MATRIX[0].xyz);
    POSITION = PROJECTION_MATRIX * center;
}

void fragment() {
    vec2 p = (UV-.5)*2.0;
    vec2 flow = p*2.7 + vec2(phase,age*2.4);
    float n = noise_at(flow)*.55 + noise_at(flow*2.16)*.26 + noise_at(flow*4.74)*.13 + noise_at(flow*9.5)*.06;
    float density = 1.0 - length(p) + .82*(n-.5);
    float fire = smoothstep(.1,.77,density + n*.52 - age*2.8);
    vec3 smoke = mix(vec3(.026,.019,.016),vec3(.31,.255,.21),n);
    vec3 flame = mix(vec3(1.0,.085,.003),vec3(3.1,1.56,.33),fire);
    ALBEDO = mix(smoke,flame,fire);
    ALPHA = smoothstep(.04,.48,density)*(1.0-smoothstep(.35,1.0,age))*(1.0-smoothstep(.69,1.0,length(p)));
}
