shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D surface_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_strength : hint_range(0.0,1.0) = 0.68;
void fragment() {
    vec3 surface = texture(surface_map, UV).rgb;
    vec3 detail = texture(detail_map, UV * 150.0).rgb;
    ALBEDO = surface * mix(vec3(1.0), detail * 2.0, detail_strength);
    ROUGHNESS = 0.9;
}
