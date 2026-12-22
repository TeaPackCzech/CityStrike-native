shader_type spatial;
varying vec3 world_p;
varying float facet;

void vertex() {
    world_p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
    facet = abs((MODEL_NORMAL_MATRIX * NORMAL).y);
}

float grain(vec3 p) {
    vec3 cell = fract(floor(p) * vec3(.1031,.1030,.0973));
    cell += dot(cell, cell.yzx + 33.33);
    return fract((cell.x + cell.y) * cell.z);
}

void fragment() {
    float flecks = grain(world_p * 84.);
    float tone = .86 + .21 * flecks + .08 * grain(world_p * 18.);
    float dry = smoothstep(2.54, 2.80, world_p.y + flecks * .021);
    float moss = smoothstep(.5,.91,facet) * smoothstep(.05,.46,sin(dot(world_p,vec3(3.2,5.0,6.1)))+.44*flecks);
    ALBEDO = mix(vec3(.203,.167,.135),vec3(.116,.126,.055),moss*.62)*tone*(.44+.56*dry);
    ROUGHNESS = mix(.29, .91, dry);
}
