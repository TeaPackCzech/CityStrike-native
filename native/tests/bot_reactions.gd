extends SceneTree

const DT:=1.0/60
var game:=CityGame.new()
var failures:=0
func _initialize() -> void:run.call_deferred()

func check(ok:bool,label:String) -> void:
    if not ok:failures+=1
    print("PASS " if ok else "FAIL ",label)

func run() -> void:
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    if not await game.start_local("training",2,2,"bomb"):quit(1);return
    game.set_physics_process(false)
    game.handle_event(game.rules.start_round(game.now))
    game.rules.phase=CityRules.Phase.COMBAT
    var a:CityActor=game.players[-2]
    var mate:CityActor=game.players[-3]
    var enemy:=game.local_actor()
    game.players[-1].alive=false
    game.players[-1].collision_layer=0
    a.spawn_at(Vector3(-31,.01,8),false,PI/2)
    mate.spawn_at(Vector3(-35,.01,18),false,0)
    enemy.spawn_at(Vector3(29,.01,9),false,PI/2)
    await physics_frame
    var brain:=game.BotBrain.new(a.actor_id,game.now)
    game.bot_brains[a.actor_id]=brain
    enemy.fire_control.shot_basis=Basis(Vector3.UP,PI/2)
    enemy.fire_control.shot_cone=0
    game.fire_weapon(enemy)
    check(brain.pressure_until>game.now and brain.target_id==0 and brain.heard_until<game.now,"near miss outside hearing radius gives bearing only")
    var order:={"target":Vector3(32,0,8),"role":"entry","stop":.6}
    var lateral:=0.0
    for i in 45:
        await physics_frame
        game.now+=DT
        var cmd:=brain.command(game,a,DT,order)
        a.step(DT,cmd,true)
        lateral=maxf(lateral,absf(a.position.z-8))
    print("lateral displacement ",lateral)
    check(lateral>1.0,"leaves incoming fire lane")
    game.bot_tactics.reset()
    game.bot_routes.clear()
    a.position=Vector3(-35,.01,0)
    var goal:=Vector3(35,.01,0)
    game.route_direction(a,goal)
    var route:Dictionary=game.bot_routes[a.actor_id]
    var danger:Vector3=route.path[5]
    mate.position=danger
    mate.take_hit(2000,false)
    game.on_death(mate,enemy,"test")
    game.now+=1.5
    a.position.x+=1.0
    game.route_direction(a,goal)
    var new_path:PackedVector3Array=game.bot_routes[a.actor_id].path
    check(not new_path.is_empty() and not new_path.has(danger),"replans around a teammate death")
    check(Array(game.arena.navigation.get_point_ids()).all(func(id):return game.arena.navigation.get_point_weight_scale(id)==1.0),"planning leaves shared AStar costs unchanged")
    a.position=Vector3(-12,.01,9)
    enemy.position=Vector3(5,.01,9)
    a.set_look(-PI/2,0)
    a.velocity=Vector3.ZERO
    a.credits=12000
    a.buy("assault")
    a.buy("frag")
    a.equip("assault")
    a.handling.reset()
    brain=game.BotBrain.new(a.actor_id,game.now)
    game.bot_brains[a.actor_id]=brain
    order.target=a.position
    for i in 240:
        await physics_frame
        game.now+=DT
        var cmd:=brain.command(game,a,DT,order)
        a.step(DT,cmd,true)
        if a.equipped=="frag" and a.try_fire(cmd.fire):
            game.fire_weapon(a)
            break
    check(not game.grenades.is_empty(),"equips and throws HE at sustained contact")
    if not game.grenades.is_empty():
        for i in 101:
            await physics_frame
            game.now+=DT
            game.update_grenades(DT)
        print("HE victim HP=",enemy.health," own HP=",a.health)
        check(enemy.health<100 and a.health==100,"real grenade lands in blast range without self damage")
    game.hud.quitting=true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(180)
    print("BOT REACTIONS failures=",failures)
    quit(1 if failures else 0)
