extends SceneTree

func _initialize() -> void: run.call_deferred()

func run() -> void:
    var arena := CityArena.new()
    root.add_child(arena)
    arena.build("litomysl")
    await physics_frame
    await physics_frame
    if not arena.finalize():
        quit(1)
        return
    var failures := []
    var nav := arena.navigation
    var checked := 0
    var blocked := 0
    for i in nav.get_point_ids():
        var p := nav.get_point_position(i)
        if not arena.walk_connector_clear(p,p):
            failures.append(["node",i,p])
        for j in nav.get_point_connections(i):
            if j<i: continue
            checked+=1
            if not arena.walk_connector_clear(p,nav.get_point_position(j)):
                blocked+=1
                if failures.size()<12: failures.append(["edge",i,j,p])
    print("NAVIGATION ",nav.get_point_count()," nodes ",checked," edges ",blocked," blocked ",failures.slice(0,12))
    if checked!=arena.lane_data.edges.size():failures.append("missing edges")
    for defender:Vector3 in arena.spawns[2]:
        for attacker:Vector3 in arena.spawns[3]:
            var ray := PhysicsRayQueryParameters3D.create(defender+Vector3.UP*1.58,attacker+Vector3.UP*1.58,1)
            if arena.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
                failures.append(["opening sightline",defender,attacker])
    for team in [2,3]:
        if arena.spawns[team].size()!=10: failures.append(["capacity",team])
        for start:Vector3 in arena.spawns[team]:
            if not arena.walk_connector_clear(start,start): failures.append(["spawn",start])
            for target in arena.sites:
                var path:=arena.path_between(start,target)
                if path.size()<2: failures.append(["no route",start,target])
                for i in range(1,path.size()):
                    if not arena.walk_connector_clear(path[i-1],path[i]): failures.append(["route",start,target,i])
    for site in arena.sites:
        for i in 48:
            var offset:=Vector2.from_angle(i*TAU/48)*arena.site_radius
            var point:=arena.ground_at(site.x+offset.x,site.z+offset.y)
            if not arena.walk_connector_clear(site,point): failures.append(["site sector",site,i])
    print("BOMB 20 spawns / 100 sightlines / 40 paths / 96 sectors. Total issues ",failures.size()," ",failures.slice(0,12))
    arena.queue_free()
    await process_frame
    quit(0 if failures.is_empty() else 1)
