extends SceneTree

# Audit all loaded points and connections against Godot's actual physics world.
# --collision-only uses the identical exported collision and terrain meshes
# without loading the decorative camera scene while diagnosing physics.
var arena:CityArena
var out:String
var collider_root:Node3D
var issues:Array=[]

func _initialize() -> void:run.call_deferred()

func report_issue(kind:String,details:Dictionary) -> void:
    details["kind"]=kind
    issues.append(details)

func prepare_collision_only() -> void:
    var packed=load("res://maps/policka_collision.glb") as PackedScene
    collider_root=packed.instantiate() as Node3D
    arena.add_child(collider_root)
    for child in collider_root.get_children():
        if child is MeshInstance3D:
            var layer:=1
            if child.name=="COLLISION_GROUND":layer=4
            elif child.name=="COLLISION_PLAYER_WATER":layer=8
            arena.mesh_collider(child,layer)
            child.hide()
    var visual=(load("res://maps/render/policka_render.glb") as PackedScene).instantiate()
    var terrain=visual.find_child("ART_mesh_0",true,false) as MeshInstance3D
    var mesh=terrain.mesh
    var terrain_collision=MeshInstance3D.new()
    terrain_collision.mesh=mesh
    arena.add_child(terrain_collision)
    arena.mesh_collider(terrain_collision,4)
    terrain_collision.hide()
    visual.free()
    arena.lane_data=JSON.parse_string(FileAccess.get_file_as_string("res://data/policka_lanes.json"))

func clear_capsule(point:Vector3) -> bool:
    var shape:=CapsuleShape3D.new()
    shape.radius=.34
    shape.height=1.82
    var q=PhysicsShapeQueryParameters3D.new()
    q.shape=shape
    q.transform=Transform3D(Basis.IDENTITY,point+Vector3.UP*.94)
    q.collision_mask=1|8
    return arena.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()

func check_perimeter(region:Dictionary) -> int:
    var count:=0
    var points:Array[Vector2]=[]
    for p in region.en:points.append(Vector2(p[0],-p[1]))
    var center:=Vector2.ZERO
    for p in points:center+=p
    center/=points.size()
    var state=arena.get_world_3d().direct_space_state
    for i in points.size():
        var a=points[i]
        var b=points[(i+1)%points.size()]
        var side=(b-a).normalized()
        var inward=Vector2(-side.y,side.x)
        if inward.dot(center-a)<0.0:inward=-inward
        var samples=maxi(1,ceili(a.distance_to(b)/3.0))
        for k in samples:
            var border=a.lerp(b,(k+.5)/samples)
            var start=border+inward*1.1
            var end=border-inward*1.1
            var floor_point=arena.ground_at(start.x,start.y)
            var h=maxf(3.0,floor_point.y+1.0)
            var query=PhysicsRayQueryParameters3D.create(Vector3(start.x,h,start.y),Vector3(end.x,h,end.y),1)
            query.hit_back_faces=true
            if state.intersect_ray(query).is_empty():report_issue("perimeter_gap",{"edge":i,"x":border.x,"z":border.y})
            count+=1
    return count

func check_water(mesh:MeshInstance3D) -> int:
    var triangles=mesh.mesh.get_faces()
    var count:=0
    var state=arena.get_world_3d().direct_space_state
    for i in range(0,triangles.size(),3):
        var bottom:Array[Vector3]=[]
        for j in 3:
            if triangles[i+j].y<0.0:bottom.append(triangles[i+j])
        if bottom.size()!=2:continue
        var edge=bottom[1]-bottom[0]
        var across=Vector3.UP.cross(edge).normalized()
        var point=(bottom[0]+bottom[1])*.5
        point.y=5.0
        var a=point+across*.9
        var b=point-across*.9
        for pair in [[a,b],[b,a]]:
            var query=PhysicsRayQueryParameters3D.create(pair[0],pair[1],8)
            query.hit_back_faces=true
            if state.intersect_ray(query).is_empty():report_issue("water_gap",{"x":point.x,"z":point.z})
            count+=1
    return count

func walk_route(body:CharacterBody3D,from:Vector3,to:Vector3) -> Dictionary:
    body.global_position=from+Vector3.UP*.08
    body.velocity=Vector3.ZERO
    for i in 8:
        await physics_frame
        body.velocity.y-=9.8/60.0
        body.move_and_slide()
    var path=arena.path_between(body.global_position,to)
    if path.is_empty():return {"reached":false,"reason":"no_path"}
    var length:=body.global_position.distance_to(path[0])
    for i in range(1,path.size()):length+=path[i-1].distance_to(path[i])
    var limit=maxi(180,ceili(length/4.0*60.0)+240)
    var index:=0
    var since_progress:=0
    var checkpoint=body.global_position
    for frame in limit:
        await physics_frame
        var position=body.global_position
        var difference=to-position
        if Vector2(difference.x,difference.z).length()<.95 and absf(difference.y)<.8:
            return {"reached":true,"frames":frame,"route_length":length}
        index=arena.advance_route(path,index,position)
        var waypoint=path[index] if index<path.size() else to
        var direction=Vector2(waypoint.x-position.x,waypoint.z-position.z).normalized()
        body.velocity.x=move_toward(body.velocity.x,direction.x*5.0,28.0/60.0)
        body.velocity.z=move_toward(body.velocity.z,direction.y*5.0,28.0/60.0)
        if not body.is_on_floor():body.velocity.y-=9.8/60.0
        body.move_and_slide()
        since_progress+=1
        if since_progress>=120:
            if body.global_position.distance_to(checkpoint)<.30:
                return {"reached":false,"reason":"stuck","position":str(body.global_position),"waypoint":str(waypoint),"frame":frame,"collision_count":body.get_slide_collision_count()}
            checkpoint=body.global_position
            since_progress=0
    return {"reached":false,"reason":"timeout","position":str(body.global_position),"target":str(to),"route_length":length}

func check_walks() -> Array:
    var player=CharacterBody3D.new()
    player.collision_layer=0
    player.collision_mask=1|4|8
    player.floor_snap_length=.33
    player.floor_max_angle=deg_to_rad(48.0)
    var capsule=CapsuleShape3D.new()
    capsule.radius=.34
    capsule.height=1.82
    var shape=CollisionShape3D.new()
    shape.shape=capsule
    shape.position.y=capsule.height*.5
    player.add_child(shape)
    arena.add_child(player)
    await physics_frame
    var results:Array=[]
    for team in [2,3]:
        for spawn in arena.spawns[team]:
            for site in arena.sites:
                for pair in [[spawn,site],[site,spawn]]:
                    var record=await walk_route(player,pair[0],pair[1])
                    record["team"]=team
                    record["from"]=str(pair[0])
                    record["to"]=str(pair[1])
                    results.append(record)
                    print("NAV_WALK ",JSON.stringify(record))
                    if not record.reached:report_issue("walk",record.duplicate())
    var landmarks:Dictionary={
        "church_west":Vector2(-109.0,42.1),
        "rieger":Vector2(-21.0,2.4),
        "hradebni_arch":Vector2(57.95,-30.89),
        "bastion":Vector2(120.0,21.0),
        "promenade":Vector2(-22.0,81.1),
        "park":Vector2(-27.63,79.06),
        "west_boundary":Vector2(-155.0,55.0),
        "north_boundary":Vector2(-90.0,-160.0),
    }
    for name in landmarks:
        var xy:Vector2=landmarks[name]
        var ground=arena.ground_at(xy.x,xy.y)
        var id=arena.navigation.get_closest_point(ground)
        var place=arena.navigation.get_point_position(id)
        var site=arena.sites[0] if place.distance_to(arena.sites[0])<place.distance_to(arena.sites[1]) else arena.sites[1]
        for pair in [[place,site],[site,place]]:
            var record=await walk_route(player,pair[0],pair[1])
            record["landmark"]=name
            record["from"]=str(pair[0])
            record["to"]=str(pair[1])
            results.append(record)
            print("NAV_LANDMARK ",JSON.stringify(record))
            if not record.reached:report_issue("landmark_walk",record.duplicate())
    player.queue_free()
    return results

func run() -> void:
    var args=OS.get_cmdline_user_args()
    out=args[0]
    arena=CityArena.new()
    root.add_child(arena)
    if args.has("collision-only"):prepare_collision_only()
    else:
        arena.build("policka")
        collider_root=arena.get_node("Policka")
    await physics_frame
    await physics_frame
    if not arena.finalize():quit(1);return
    var graph=arena.navigation
    var point_count=graph.get_point_count()
    var raw_points:Array=arena.lane_data.points
    for i in range(raw_points.size()):
        if not graph.has_point(i):report_issue("missing_ground",{"id":i,"point":raw_points[i]});continue
        var position=graph.get_point_position(i)
        if not clear_capsule(position):report_issue("capsule_contact",{"id":i,"position":[position.x,position.y,position.z]})
    print("NAV_NODES ",point_count," / ",raw_points.size()," capsule issues=",issues.size())
    var count:=0
    for e in arena.lane_data.edges:
        var a=int(e[0]);var b=int(e[1])
        if not graph.has_point(a) or not graph.has_point(b):continue
        var p=graph.get_point_position(a);var q=graph.get_point_position(b)
        if not arena.walk_connector_clear(p,q):report_issue("edge_forward",{"edge":[a,b]})
        if not arena.walk_connector_clear(q,p):report_issue("edge_reverse",{"edge":[a,b]})
        count+=1
        if count%5000==0:print("NAV_EDGES ",count," issues=",issues.size())
    var boundary=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
    var perimeter_count=check_perimeter(boundary)
    var water=collider_root.get_node_or_null("COLLISION_PLAYER_WATER") as MeshInstance3D
    var water_count=check_water(water) if water else 0
    if not water:report_issue("water_missing",{})
    var paths:=0
    for team in [2,3]:
        for spawn in arena.spawns[team]:
            for site in arena.sites:
                for pair in [[spawn,site],[site,spawn]]:
                    var route=arena.path_between(pair[0],pair[1])
                    if route.is_empty() or route[-1].distance_to(pair[1])>.3:
                        report_issue("objective_route",{"team":team,"from":str(pair[0]),"to":str(pair[1])})
                    paths+=1
    var walks:Array=[]
    if args.has("walk") and issues.is_empty():walks=await check_walks()
    var result={"nodes":point_count,"edges_both_directions":count*2,"perimeter_checks":perimeter_count,"water_crossings":water_count,"objective_routes":paths,"walks":walks,"issues":issues}
    var file=FileAccess.open(out,FileAccess.WRITE)
    file.store_string(JSON.stringify(result,"  "));file.close()
    print("NAV_DEBUG ",JSON.stringify({"nodes":point_count,"directions":count*2,"perimeter":perimeter_count,"water":water_count,"objective_routes":paths,"issues":issues.size()}))
    arena.queue_free()
    await process_frame
    await process_frame
    quit(0 if issues.is_empty() else 1)
