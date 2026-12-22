shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_lambert;
#include "res://maps/flora/wind.gdshaderinc"

uniform vec4 tint : source_color=vec4(1.0);

void vertex() {
    VERTEX += crown_bend(VERTEX,TIME);
}

void fragment() {
    ALBEDO=tint.rgb;
    ROUGHNESS=0.88;
    SPECULAR=0.17;
}
