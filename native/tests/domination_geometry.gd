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
    var distant_count := 0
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
            if key>=0:
                battle.state.owners[key]=team
                battle.state.meters[key]=1.0 if team==2 else -1.0
            var deployed := 0
            for actor:CityActor in game.players.values():
                if actor.team==team and battle.deploy(actor,maxi(key,-1)):
                    deployed+=1
                    if key>=0 and actor.global_position.distance_to(battle.centers[key])>18.0: issues.append(["regular deployment distance",key,team])
            if deployed!=CityRules.MAX_TEAM: issues.append(["capacity",key,team,deployed])
            for actor:CityActor in game.players.values(): battle.bench(actor)
    for i in battle.centers.size():
        var center:Vector3 = battle.centers[i]
        for p:Vector3 in battle.contested_slots[i]:
            distant_count+=1
            var distance := Vector2(p.x-center.x,p.z-center.z).length()
            query.transform=Transform3D(Basis.IDENTITY,p+Vector3.UP*.91)
            if distance<30.0 or distance>50.0 or battle.site_at(p)>=0 or not arena.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): issues.append(["invalid distant slot",i,p,distance])
        for team in [2,3]:
            var enemy:CityActor
            var owner:CityActor
            for actor:CityActor in game.players.values():
                if actor.team==team:
                    if owner==null or actor==game.local_actor(): owner=actor
                else: enemy=actor
            var direction := 1.0 if team==2 else -1.0
            battle.state.owners[i]=team
            battle.state.meters[i]=direction
            battle.state.blue[i]=0
            battle.state.red[i]=0
            # The hostile actor arrives after the last occupancy snapshot.
            enemy.spawn_at(center,false)
            var deployed := 0
            for actor:CityActor in game.players.values():
                if actor.team!=team: continue
                if battle.deploy(actor,i):
                    deployed+=1
                    var p := actor.global_position
                    var d := Vector2(p.x-center.x,p.z-center.z).length()
                    if d<30.0 or d>50.0: issues.append(["contested deployment distance",i,team,d])
            if deployed!=CityRules.MAX_TEAM: issues.append(["contested capacity",i,team,deployed])
            for actor:CityActor in game.players.values(): battle.bench(actor)
            battle.state.meters[i]=direction*.1
            var panel = game.hud.deployment
            if owner==game.local_actor():
                panel.refresh(owner,true)
                panel.selected=i
                panel.refresh(owner,true)
                if panel.deploy.disabled or not panel.deploy.text.contains("30–50 m"): issues.append(["contested UI disabled",i,team])
            if not battle.deploy(owner,i): issues.append(["partial owned flag rejected",i,team])
            else:
                var p := owner.global_position
                var d := Vector2(p.x-center.x,p.z-center.z).length()
                if d<30.0 or d>50.0: issues.append(["partial deployment distance",i,team,d])
            battle.bench(owner)
            if battle.deploy(enemy,i): issues.append(["attacker deployed before capture",i,team])
            battle.state.owners[i]=0
            battle.state.meters[i]=0.0
            if owner==game.local_actor():
                panel.refresh(owner,true)
                if not panel.deploy.disabled: issues.append(["neutral UI enabled",i,team])
                panel.hide()
            if battle.deploy(owner,i) or battle.deploy(enemy,i): issues.append(["neutral deployment",i,team])
            battle.state.meters[i]=-direction*.99
            if battle.deploy(owner,i) or battle.deploy(enemy,i): issues.append(["partial neutral deployment",i,team])
            battle.state.owners[i]=5-team
            battle.state.meters[i]=-direction
            if not battle.deploy(enemy,i): issues.append(["new owner rejected",i,team])
            elif enemy.global_position.distance_to(center)>18.0: issues.append(["new owner distance",i,team])
            battle.bench(enemy)
    print("CONTESTED GEOMETRY ",distant_count," positions, both teams x5 flags, 20 players each")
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
