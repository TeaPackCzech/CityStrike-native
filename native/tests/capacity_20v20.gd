extends SceneTree

var game:CityGame
var failures:=0
var checks:=0

func _initialize() -> void:run.call_deferred()

func check(ok:bool,what:String) -> void:
    checks+=1
    if not ok:failures+=1
    print("PASS " if ok else "FAIL ",what)

func clear_capsules(points:Array,actor:CityActor) -> bool:
    var query:=PhysicsShapeQueryParameters3D.new()
    query.shape=actor.capsule
    query.collision_mask=1|8
    for i in points.size():
        var point:Vector3=points[i]
        query.transform=Transform3D(Basis.IDENTITY,point+Vector3.UP*.91)
        if not game.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():return false
        for j in i:
            if point.distance_to(points[j])<1.04:return false
    return true

func run() -> void:
    game=CityGame.new()
    game.skip_preview=true
    game.cache_limit=1
    root.add_child(game)
    await process_frame
    check(CityRules.MAX_TEAM==20 and game.hud.team_size.max_value==20,"20-per-team menu and rules")
    check(game.hud.board_rows[0].size()==20 and game.hud.board_rows[1].size()==20,"40 scoreboard rows")
    for map in ["policka","litomysl","kvetnice","training"]:
        for mode in ["domination","bomb","hostage"]:
            if not CityGame.supports_mode(map,mode):continue
            var ok:=await game.start_local(map,20,2,mode)
            check(ok,map+" "+mode+" starts at 20 per team")
            if not ok:continue
            game.set_physics_process(false)
            check(game.players.size()==40 and game.count_team(2)==20 and game.count_team(3)==20,map+" "+mode+" full 40-player roster")
            var actor:=game.local_actor()
            if game.domination:
                var battle:=game.domination
                for key in battle.slots:
                    var group:Array=battle.slots[key]
                    check(group.size()>=20 and clear_capsules(group,actor),map+" spawn "+str(key)+" clear capacity "+str(group.size()))
                    for team in [2,3]:
                        if key<0 and key!=-team:continue
                        if key>=0:
                            battle.state.owners[key]=team
                            battle.state.meters[key]=1.0 if team==2 else -1.0
                        var count:=0
                        for player:CityActor in game.players.values():
                            if player.team==team and battle.deploy(player,maxi(key,-1)):count+=1
                        check(count==20,map+" spawn "+str(key)+" team "+str(team)+" deployed "+str(count))
                        for player:CityActor in game.players.values():battle.bench(player)
            else:
                for team in [2,3]:
                    var points:Array=game.arena.round_slots[team]
                    check(points.size()>=20 and clear_capsules(points,actor),map+" classic team "+str(team)+" 20 clear slots")
            game.leave_session()
            await process_frame
            game.set_physics_process(true)
    game.hud.quitting=true
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    print("CAPACITY CHECKS ",checks," FAILURES ",failures)
    quit(1 if failures>0 else 0)
