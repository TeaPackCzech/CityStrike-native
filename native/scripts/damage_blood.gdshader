shader_type canvas_item;
render_mode unshaded;

// Independent fading pulses in left/right/front/rear order.
uniform vec4 edges = vec4(0.0);

float hash21(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
               mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}

float blood_edge(float distance, float along, float pulse, float seed) {
    if (pulse < 0.001 || distance > 0.24) {
        return 0.0;
    }
    float broad = noise2(vec2(along * 16.0 + seed, distance * 19.0));
    float detail = noise2(vec2(along * 71.0, distance * 81.0 + seed));
    float width = 0.035 + broad * broad * 0.115 + detail * 0.018;
    float smear = 1.0 - smoothstep(width * 0.58, width, distance);
    float stain = smear * mix(0.58, 1.0, detail);

    // Scattered small droplets taper into the unobstructed center.
    vec2 cells = vec2(along, distance) * 55.0 + vec2(seed, seed * 0.37);
    vec2 cell = floor(cells);
    vec2 offset = vec2(hash21(cell), hash21(cell + 29.0)) * 0.56 + 0.22;
    float radius = mix(0.07, 0.24, hash21(cell + 17.0));
    float droplet = 1.0 - smoothstep(radius * 0.60, radius, length(fract(cells) - offset));
    droplet *= step(0.61, hash21(cell + 53.0)) * (1.0 - smoothstep(0.055, 0.22, distance));
    float glow = (1.0 - smoothstep(0.0, 0.21, distance)) * 0.23;
    return max(stain, droplet * 0.85) * pulse * 0.77 + glow * pulse;
}

void fragment() {
    // Scale edge thickness with the shorter screen dimension.
    vec2 dimensions = 1.0 / SCREEN_PIXEL_SIZE;
    vec2 scale = dimensions / min(dimensions.x, dimensions.y);
    vec2 pos = UV * scale;
    vec2 opposite = (1.0 - UV) * scale;
    float alpha = max(max(blood_edge(pos.x, pos.y, edges.x, 11.0),
                          blood_edge(opposite.x, pos.y, edges.y, 37.0)),
                      max(blood_edge(pos.y, pos.x, edges.z, 65.0),
                          blood_edge(opposite.y, pos.x, edges.w, 91.0)));
    if (alpha > 0.0) {
        float texture_noise = noise2(pos * 135.0);
        vec3 blood = mix(vec3(0.24, 0.005, 0.014), vec3(0.65, 0.021, 0.035), texture_noise);
        COLOR = vec4(blood, clamp(alpha, 0.0, 0.88));
    } else {
        COLOR = vec4(0.0);
    }
}
