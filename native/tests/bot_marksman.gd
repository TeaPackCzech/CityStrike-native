extends SceneTree

const DT:=1.0/60
var game:=CityGame.new()
func _initialize() -> void:run.call_deferred()

func run() -> void:
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    if not await game.start_local("training",1,2,"bomb"):quit(1);return
    game.set_physics_process(false)
    game.handle_event(game.rules.start_round(game.now))
    game.rules.phase=CityRules.Phase.COMBAT
    var a:CityActor=game.players[-1]
    var enemy:=game.local_actor()
    var hits:=0
    var premature:=0
    var shots:=0
    var order:={"target":Vector3(35,0,9),"role":"entry","stop":.6}
    for i in 8:
        game.bot_brains.clear()
        game.bot_routes.clear()
        game.bot_tactics.reset()
        game.bot_difficulty=1 if i<4 else 2
        a.spawn_at(Vector3(-37,.01,9),false,-PI/2+.63)
        a.credits=12000
        a.buy("marksman")
        a.handling.reset()
        a.fire_control.rng.seed=1234+i
        var sign_dir:=1 if i%2==0 else -1
        enemy.spawn_at(Vector3(37,.01,9-sign_dir*2.7),false,PI/2)
        var brain:=game.BotBrain.new(a.actor_id,game.now)
        game.bot_brains[a.actor_id]=brain
        var cloud:={"point":Vector3(0,0,9),"until":game.now+.38}
        game.clouds.append(cloud)
        for frame in 96:
            await physics_frame
            game.now+=DT
            enemy.step(DT,{"move":Vector2(-sign_dir,0)},true)
            var cmd:=brain.command(game,a,DT,order)
            if game.now<cloud.until and (cmd.fire or brain.target_id!=0):premature+=1
            a.step(DT,cmd,true)
            var zoom:int=a.handling.zoom
            if a.try_fire(cmd.fire,cmd.get("aim",false)):
                shots+=1
                var target_speed:=enemy.velocity.length()
                game.fire_weapon(a)
                print("trial=",i," difficulty=",game.bot_difficulty," distance=",a.position.distance_to(enemy.position)," speed=",target_speed," tick=",frame," zoom=",zoom," HP=",enemy.health)
                if enemy.health<100 and zoom==2 and target_speed>3.5 and a.position.distance_to(enemy.position)>70.0:hits+=1
                break
        game.clouds.clear()
    var ok:=shots==8 and hits>=6 and premature==0
    print("MOVING AWP shots=",shots," hits=",hits," through smoke=",premature," pass=",ok)
    game.hud.quitting=true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(180)
    quit(0 if ok else 1)
