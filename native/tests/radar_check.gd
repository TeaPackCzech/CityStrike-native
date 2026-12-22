extends SceneTree
# Confirm that the batched radar and the loaded navigation graph agree.
const Radar=preload("res://scripts/radar.gd")
func _initialize():run.call_deferred()

func run():
    var arena=CityArena.new()
    root.add_child(arena)
    arena.build("policka")
    await physics_frame
    await physics_frame
    if not arena.finalize():quit(1);return
    var graph=arena.navigation
    var radius:float=(170*.48-3)*(2*Radar.RANGE)/170
    var cases:Array=[]
    cases.append_array(arena.spawns[2])
    cases.append_array(arena.spawns[3])
    cases.append_array(arena.sites)
    cases.append(Vector3(148.2,0,-92.4))
    cases.append(Vector3(-22,0,81.1))
    var old_us=0
    var new_us=0
    var segments=0
    for point in cases:
        var origin:=Vector2(point.x,point.z)
        var before=Time.get_ticks_usec()
        var expected={}
        for id in graph.get_point_ids():
            var a:Vector3=graph.get_point_position(id)
            var p:=Vector2(a.x,a.z)
            if p.distance_to(origin)>radius:continue
            for other in graph.get_point_connections(id):
                if other<id:continue
                var b:Vector3=graph.get_point_position(other)
                var q:=Vector2(b.x,b.z)
                if q.distance_to(origin)<radius:expected[Vector4(p.x,p.y,q.x,q.y)]=true
        var mid=Time.get_ticks_usec()
        var actual:PackedVector2Array=Radar.nearby_lines(arena,origin,radius)
        new_us+=Time.get_ticks_usec()-mid
        old_us+=mid-before
        segments+=actual.size()/2
        for i in range(0,actual.size(),2):
            var p:Vector2=actual[i]
            var q:Vector2=actual[i+1]
            if not expected.erase(Vector4(p.x,p.y,q.x,q.y)):
                push_error("extra radar segment")
                quit(1)
                return
        if not expected.is_empty():
            push_error("missing radar segment")
            quit(1)
            return
    print("RADAR ",cases.size()," views, ",segments," exact links, graph_us=",old_us," tile_us=",new_us)
    arena.queue_free()
    await process_frame
    quit()
