extends Node

# Reflect the actual city geometry about the level of the water. A dedicated
# render layer prevents the mirrored view from drawing the pond recursively.
const WATER_LAYER := 1 << 18
const WIDTH := 1024
const DETAIL_LAYER := 1 << 17
var pond:MeshInstance3D
var material:ShaderMaterial
var mirror:SubViewport
var camera:Camera3D
var level:float
var bounds:AABB
var update_time:=0.0
var sight_time:=1.0
var viewing_water:=false
var keep_visible:=0.0
var check_origin:=Vector3.INF
var check_direction:=Vector3.ZERO
var water_samples:PackedVector3Array=[]
var last_eye:=Vector3.INF
var last_dir:=Vector3.ZERO
var last_fov:=-1.0
var check_fov:=-1.0
var check_size:=Vector2.ZERO
var check_basis:=Basis.IDENTITY
var last_wet:=false

func setup(surface:MeshInstance3D, water:ShaderMaterial, environment:Environment) -> void:
    process_priority=40
    pond=surface
    material=water
    bounds=pond.global_transform*pond.get_aabb()
    level=bounds.get_center().y
    var faces=pond.mesh.get_faces()
    for i in range(0,faces.size(),3):
        var center=(faces[i]+faces[i+1]+faces[i+2])/3.0
        water_samples.append(pond.global_transform*center+Vector3.UP*.11)
        for corner in 3:
            water_samples.append(pond.global_transform*center.lerp(faces[i+corner],.95)+Vector3.UP*.11)
    
    pond.layers=WATER_LAYER
    mirror=SubViewport.new()
    mirror.name="WaterReflection"
    mirror.use_occlusion_culling=true
    mirror.size=Vector2i(WIDTH,432)
    mirror.world_3d=pond.get_world_3d()
    mirror.render_target_update_mode=SubViewport.UPDATE_DISABLED
    mirror.msaa_3d=Viewport.MSAA_DISABLED
    add_child(mirror)
    camera=Camera3D.new()
    camera.cull_mask=0xfffff & ~WATER_LAYER & ~DETAIL_LAYER
    camera.environment=environment.duplicate()
    camera.environment.ssao_enabled=false
    camera.environment.ssil_enabled=false
    camera.environment.ssr_enabled=false
    camera.environment.glow_enabled=false
    mirror.add_child(camera)
    camera.make_current()
    material.set_shader_parameter("reflection_map",mirror.get_texture())
    set_process(true)

func set_reflections(enabled:bool) -> void:
    if enabled==is_processing(): return
    set_process(enabled)
    mirror.render_target_update_mode=SubViewport.UPDATE_DISABLED
    material.set_shader_parameter("reflection_available",false)
    sight_time=1.0
    update_time=0.0
    keep_visible=0.0
    viewing_water=false
    last_eye=Vector3.INF
    check_fov=-1.0
    last_wet=false

func _process(delta:float) -> void:
    if not is_instance_valid(pond) or not is_instance_valid(camera): return
    var main:Camera3D=get_viewport().get_camera_3d()
    if not is_instance_valid(main): return
    var p=main.global_position
    var closest=Vector3(clampf(p.x,bounds.position.x,bounds.end.x),level,clampf(p.z,bounds.position.z,bounds.end.z))
    # Frustum corners of the entire pond AABB used to trigger an expensive
    # reflection even from behind multiple closed buildings in the city.
    # Trace the actual wet triangles, retain the previous frame at narrow gaps.
    sight_time+=delta
    keep_visible=maxf(0.0,keep_visible-delta)
    var direction=-main.global_basis.z
    var viewport_size=get_viewport().get_visible_rect().size
    var projection_changed:bool=main.fov!=check_fov or viewport_size!=check_size
    # The wet-triangle queries use only the static level collision layer.
    # A stationary camera sees the same samples. Keep the 0.65 s grace
    # period advancing normally even while reusing the last visibility test.
    var changed:bool=projection_changed or check_origin!=p or check_basis!=main.global_basis
    if changed and (projection_changed or sight_time>=.15 or check_origin.distance_squared_to(p)>1.0 or check_direction.dot(direction)<.992):
        check_fov=main.fov
        check_size=viewport_size
        check_basis=main.global_basis
        sight_time=0.0
        check_origin=p
        check_direction=direction
        var wet=false
        if p.distance_to(closest)<175.0 and p.y>=level:
            var space=pond.get_world_3d().direct_space_state
            var query=PhysicsRayQueryParameters3D.create(p,p+Vector3.UP,1)
            # Camera3D.is_position_in_frustum() constructs the six projection
            # planes on every call. Reuse an identical frustum across all 180
            # samples of this query. Sample order and the ray tests are unchanged.
            var planes:=main.get_frustum()
            var near_plane:Plane=planes[0]
            var far_plane:Plane=planes[1]
            var left:Plane=planes[2]
            var top:Plane=planes[3]
            var right:Plane=planes[4]
            var bottom:Plane=planes[5]
            for point:Vector3 in water_samples:
                if near_plane.is_point_over(point) or far_plane.is_point_over(point):continue
                if left.is_point_over(point) or top.is_point_over(point):continue
                if right.is_point_over(point) or bottom.is_point_over(point):continue
                query.to=point
                # Exterior views can cross an invisible play-area wall. The
                # shore is still visible from beyond the playable polygon.
                if p.y>level+10.0 or p.z+.32*p.x>65.0 or space.intersect_ray(query).is_empty():
                    wet=true
                    break
        last_wet=wet
    if last_wet:keep_visible=.65
    viewing_water=last_wet or keep_visible>0.0
    if not viewing_water or p.distance_to(closest)>175.0 or p.y<level:
        if mirror.render_target_update_mode!=SubViewport.UPDATE_DISABLED:
            mirror.render_target_update_mode=SubViewport.UPDATE_DISABLED
        if material.get_shader_parameter("reflection_available"):
            material.set_shader_parameter("reflection_available",false)
        return
    var height=maxi(256,roundi(WIDTH*viewport_size.y/maxf(1.0,viewport_size.x)))
    var resized:=mirror.size!=Vector2i(WIDTH,height)
    if resized: mirror.size=Vector2i(WIDTH,height)
    if camera.fov!=main.fov:camera.fov=main.fov
    if camera.keep_aspect!=main.keep_aspect:camera.keep_aspect=main.keep_aspect
    if camera.near!=main.near:camera.near=main.near
    if camera.far!=main.far:camera.far=main.far
    var forward=-main.global_basis.z
    var up=main.global_basis.y
    forward.y=-forward.y
    # Reflected up is negated to keep the camera's basis right-handed.
    up=Vector3(-up.x,up.y,-up.z)
    camera.position=Vector3(p.x,2.0*level-p.y,p.z)
    camera.look_at(camera.position+forward,up)
    update_time+=delta
    var moved=last_eye.distance_to(p)>.025 or last_dir.dot(forward)<.9999
    var available:bool=material.get_shader_parameter("reflection_available")==true
    if resized or last_fov!=main.fov or (update_time>=.085 and moved) or not available:
        last_fov=main.fov
        mirror.render_target_update_mode=SubViewport.UPDATE_ONCE
        update_time=0.0
        last_eye=p
        last_dir=forward
    if not available:material.set_shader_parameter("reflection_available",true)

# A parked arena has no active viewport or texture reference. Keep the
# original water samples and mirrored camera for the next attachment.
func resume()->void:
    mirror.world_3d=pond.get_world_3d()
    camera.make_current()
    material.set_shader_parameter("reflection_map",mirror.get_texture())
    last_eye=Vector3.INF
    check_fov=-1.0
    check_origin=Vector3.INF
    sight_time=1.0
    update_time=0.0
    keep_visible=0.0
    viewing_water=false
    last_wet=false

func _exit_tree() -> void:
    set_process(false)
    if is_instance_valid(material):
        material.set_shader_parameter("reflection_available",false)
        material.set_shader_parameter("reflection_map",null)
    if is_instance_valid(mirror):
        mirror.render_target_update_mode=SubViewport.UPDATE_DISABLED
        mirror.world_3d=null
