extends SceneTree
var issues:Array = []
func _initialize() -> void: run.call_deferred()

func run() -> void:
    var map_id := "kvetnice" if "--kvetnice" in OS.get_cmdline_user_args() else ("litomysl" if "--litomysl" in OS.get_cmdline_user_args() else "policka")
    var game := CityGame.new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    if not await game.start_local(map_id,CityRules.MAX_TEAM,2,"domination"):
        quit(1)
        return
    game.set_physics_process(false)
    var battle := game.domination
    var arena := game.arena
    var count := 0
    var routes := 0
    var template := game.local_actor()
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = template.capsule
    query.collision_mask=1|8
    for key in battle.slots:
        var group:Array = battle.slots[key]
        for p:Vector3 in group:
            count += 1
            query.transform=Transform3D(Basis.IDENTITY,p+Vector3.UP*.91)
            if not arena.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): issues.append(["collision",key,p])
            if key>=0 and p.distance_to(battle.centers[key])>18.0: issues.append(["outside deployment area",key,p])
            if key<0 and battle.site_at(p)>=0: issues.append(["base inside",key,p])
        for i in 5:
            var path := arena.path_between(group[0],battle.centers[i])
            if path.is_empty(): issues.append(["disconnected",key,i])
            else: routes+=1
        for team in [2,3]:
            if key<0 and key!=-team: continue
            if key>=0: battle.state.owners[key]=team
            var deployed := 0
            for actor:CityActor in game.players.values():
                if actor.team==team and battle.deploy(actor,maxi(key,-1)): deployed+=1
            if deployed!=CityRules.MAX_TEAM: issues.append(["capacity",key,team,deployed])
            for actor:CityActor in game.players.values(): battle.bench(actor)
    print("GEOMETRY ",count," actor capsules, ",routes," routes, 12 deployments x20, issues ",issues)
    for i in 5:
        var dir:=battle.centers[i]
        for team in [2,3]:
            var base:Vector2=battle.bases[team]
            var path:=arena.path_between(arena.ground_at(base.x,base.y),dir)
            var distance:=0.0
            for j in range(1,path.size()):distance+=path[j-1].distance_to(path[j])
            print("Route from ",team," to ","ABCDE"[i]," ",roundi(distance)," m")
    game.hud.quitting=true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(160)
    quit(0 if issues.is_empty() else 1)
