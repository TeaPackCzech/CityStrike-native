shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_lambert;
#include "res://maps/flora/wind.gdshaderinc"

uniform bool fine=false;
uniform bool edging=false;
varying float tip_light;

void vertex(){
    vec3 root=MODEL_MATRIX[3].xyz;
    vec3 p=VERTEX;
    // The shoreline and path edging meshes encode root/tip in vertex green,
    // the other eleven meshes have a true per-tuft root at the instance origin.
    float h=edging?0.175*smoothstep(0.175,0.285,COLOR.g):clamp(p.y-root.y,0.0,0.56);
    float camera_distance=fine?length(root-CAMERA_POSITION_WORLD):0.0;
    // The existing smoothstep collapses every vertex to the same point at
    // 51 m. Skip wind and lighting only for these zero-area triangles.
    if(fine && camera_distance>=51.0){
        VERTEX=root;
        tip_light=0.0;
    }else{
        float gust=pressure_front(p,TIME);
        float bend=sin(dot(p.xz,vec2(3.42,-1.62))-6.38*TIME);
        float wind=h*gust*(0.14+0.19*bend);
        VERTEX+=vec3(wind,-wind*wind/(0.08+2.0*h),wind*0.56);
        if(fine){
            VERTEX=mix(VERTEX,root,smoothstep(20.0,51.0,camera_distance));
        }
        float colour_wave=sin(dot(p.xz,vec2(1.57,0.43))) * sin(dot(p.xz,vec2(-0.74,2.18)));
        tip_light=smoothstep(0.0,0.11,h);
        COLOR.rgb*=vec3(1.0+0.14*colour_wave,1.0+0.038*colour_wave,1.0-0.085*colour_wave)*(0.80+0.22*tip_light);
        NORMAL.xz+=vec2(0.29,0.13)*gust*bend*tip_light;
    }
}
void fragment(){
    vec3 sky_normal=VIEW_MATRIX[1].xyz;
    NORMAL=normalize(NORMAL*0.43+sky_normal*0.83);
    ALBEDO=COLOR.rgb;
    ROUGHNESS=0.85;
    BACKLIGHT=COLOR.rgb*vec3(0.22,0.235,0.074)*tip_light;
    EMISSION=COLOR.rgb*(0.060+0.06*tip_light);
    SPECULAR=0.12;
}
