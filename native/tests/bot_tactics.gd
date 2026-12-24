extends SceneTree

var game := CityGame.new()
var failures := 0
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok:bool, title:String) -> void:
    checks+=1
    if not ok: failures+=1
    print("PASS " if ok else "FAIL ",title)

func start(map_id:String, mode:String) -> bool:
    if not await game.start_local(map_id,6,CityRules.DEFENDERS,mode): return false
    game.set_physics_process(false)
    if mode!="domination":
        game.handle_event(game.rules.start_round(game.now))
        game.now=game.rules.deadline
        game.handle_event(game.rules.advance(game.now,{2:6,3:6},{2:6,3:6}))
    return true

func team_orders(team:int) -> Dictionary:
    var result := {}
    for actor:CityActor in game.players.values():
        if actor.team!=team or not actor.bot or not actor.alive: continue
        var order:Dictionary
        if game.game_mode=="bomb": order=game.bomb_order(actor)
        elif game.game_mode=="hostage": order=game.hostage_order(actor)
        else: order=game.domination.bot_order(actor)
        result[actor.actor_id]=order
    return result

func roles(orders:Dictionary, role:String) -> Array:
    return orders.values().filter(func(order:Dictionary):return order.get("role","")==role)

func reachable(orders:Dictionary) -> bool:
    for id in orders:
        var actor:CityActor=game.players[id]
        if game.arena.path_between(actor.position,orders[id].target).is_empty(): return false
    return true

func distributed(orders:Dictionary, minimum:int) -> bool:
    var points := {}
    for order in orders.values(): points[order.target.snapped(Vector3(1,1,1))]=true
    return points.size()>=minimum

func run() -> void:
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    for map_id in ["training","policka","litomysl","kvetnice"]:
        if not await start(map_id,"bomb"): quit(1);return
        var attack:=team_orders(3)
        var defense:=team_orders(2)
        check(roles(attack,"plant").size()==1 and roles(attack,"flank").size()>0 and roles(attack,"entry").size()>0,map_id+" bomb attack roles")
        var guarded := {}
        for order in defense.values(): guarded[order.anchor]=true
        check(guarded.size()==2 and distributed(defense,4),map_id+" A/B coverage with distinct positions")
        check(distributed(attack,4) and reachable(attack) and reachable(defense),map_id+" actual navigable approach and hold positions")
        for id in defense:
            if defense[id].role!="reserve":continue
            var before:Vector3=defense[id].anchor
            var other:Vector3=game.arena.sites[1-game.arena.sites.find(before)]
            game.now+=8.1
            var brain=game.BotBrain.new(id,game.now)
            # Inject a fresh visual report in a teammate's actual memory.
            var mate_id:int=defense.keys().filter(func(x):return x!=id)[0]
            brain.last_seen=other+Vector3.UP*1.3
            brain.seen_at=game.now
            game.bot_brains[mate_id]=brain
            check(game.bomb_order(game.players[id]).anchor==other,map_id+" reserve rotates on fresh contact")
            break
        game.bomb_pos=game.arena.sites[0]
        game.bomb_carrier=0
        game.bomb_dropped=true
        attack=team_orders(3)
        check(roles(attack,"recover").size()==1 and roles(attack,"support").size()==5,map_id+" single recovery with cover")
        game.bomb_dropped=false
        game.rules.phase=CityRules.Phase.PLANTED
        game.rules.deadline=game.now+40.0
        attack=team_orders(3)
        defense=team_orders(2)
        check(roles(defense,"defuse").size()==1 and roles(defense,"retake").size()==4 and distributed(defense,4),map_id+" coordinated retake")
        check(roles(attack,"postplant").size()==6 and distributed(attack,4),map_id+" post-plant crossfire")
        game.now=game.rules.deadline-7.5
        attack=team_orders(3)
        check(roles(attack,"escape").size()==6 and attack.values().all(func(order:Dictionary):return order.target.distance_to(game.bomb_pos)>float(game.config.blast_radius)),map_id+" timely withdrawal outside blast radius")
        game.now=game.rules.deadline-3.0
        check(roles(team_orders(2),"escape").size()==5,map_id+" defenders retreat when defuse is impossible")
        game.leave_session()
        await process_frame
    for map_id in ["training","policka"]:
        if not await start(map_id,"hostage"):quit(1);return
        var defense:=team_orders(2)
        var rescue:=roles(defense,"rescue")
        check(rescue.size()==2 and rescue[0].target!=rescue[1].target and roles(defense,"support").size()==3,map_id+" separate rescuers and extraction security")
        check(roles(defense,"support").any(func(order:Dictionary):return order.anchor!=game.rescue_point),map_id+" pickup route has a supporting operator")
        var escorted:=0
        for id in defense:
            if defense[id].role!="rescue":continue
            for h in game.hostages:
                if h.node.global_position==defense[id].target:
                    h.escort=id
                    game.players[id].position=h.node.global_position
                    escorted+=1
        defense=team_orders(2)
        check(escorted==2 and roles(defense,"escort").size()==2,map_id+" own hostages escorted")
        check(roles(team_orders(3),"intercept").size()==6,map_id+" evacuation interception")
        game.leave_session()
        await process_frame
    for map_id in ["policka","litomysl","kvetnice"]:
        if not await start(map_id,"domination"):quit(1);return
        game.domination.deploy(game.local_actor(),-1)
        game.domination.prepare()
        var team:=team_orders(3)
        var flags:Dictionary={}
        var inside:=true
        for id in team:
            var goal:int=game.domination.assignments[id]
            flags[goal]=true
            inside=inside and game.domination.site_at(team[id].target)==goal
        check(team.size()==6 and flags.size()>=2 and inside and distributed(team,4),map_id+" distributed in-zone capture slots")
        var actor:CityActor=game.players[team.keys()[0]]
        var goal:int=game.domination.assignments[actor.actor_id]
        actor.position=team[actor.actor_id].target
        game.domination.state.owners[goal]=actor.team
        game.domination.state.meters[goal]=-0.5
        game.domination.state.blue[goal]=2
        check(game.domination.bot_order(actor).role=="guard",map_id+" switches from capturing to defending contested flag")
        var flanker:CityActor
        for id in team:
            if absi(id)%3==1 and id!=actor.actor_id: flanker=game.players[id];break
        if flanker:
            var enemy_goal:int=game.domination.assignments[flanker.actor_id]
            game.domination.state.owners[enemy_goal]=5-flanker.team
            game.domination.state.elapsed=40.0
            var flank_order:=game.domination.bot_order(flanker)
            if flank_order.role=="capture_flank":
                flanker.position=flank_order.target
                var final_order:=game.domination.bot_order(flanker)
                check(final_order.role=="capture" and game.domination.site_at(final_order.target)==game.domination.assignments[flanker.actor_id],map_id+" flank rejoins capture after approach")
            else: check(false,map_id+" flank active on enemy flag")
        game.leave_session()
        await process_frame
    game.hud.quitting=true
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(180)
    print("BOT TACTICS checks=",checks," failures=",failures)
    quit(1 if failures else 0)
