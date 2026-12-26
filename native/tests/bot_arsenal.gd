extends SceneTree

const DT:=1.0/60
var game:=CityGame.new()
var failures:=0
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
    var count:=0
    for id:String in game.equipment:
        var spec:Dictionary=game.equipment[id]
        if spec.slot not in ["primary","secondary","melee","flash","smoke"]:continue
        a.team=2 if spec.get("team","both")=="defenders" else 3
        enemy.team=5-a.team
        a.spawn_at(Vector3(-12,.01,9),false,-PI/2)
        var distance:=10.0
        if id=="utility":distance=.94
        if id in ["flash","smoke"]:distance=22.5
        enemy.spawn_at(a.position+Vector3.RIGHT*distance,false,PI/2)
        a.credits=12000
        if id=="utility":
            a.ammunition[a.inventory.secondary]={"mag":0,"reserve":0}
        else:
            a.buy(id)
            a.equip("utility")
        if id=="smoke":a.health=40
        var brain:=game.BotBrain.new(a.actor_id,game.now)
        game.bot_brains[a.actor_id]=brain
        var order:={"target":a.position,"role":"guard","stop":.6}
        var fired:=false
        for frame in 260:
            await physics_frame
            game.now+=DT
            if id=="smoke" and frame>150:brain.pressure_until=game.now+.1
            var cmd:=brain.command(game,a,DT,order)
            a.step(DT,cmd,true)
            if a.equipped==id and a.try_fire(cmd.fire,cmd.get("aim",false)):
                fired=true
                game.fire_weapon(a)
                break
        if not fired:failures+=1
        else:count+=1
        print("PASS " if fired else "FAIL ",spec.name," held=",a.equipped," hp=",enemy.health)
        for g in game.grenades:g.node.queue_free()
        game.grenades.clear()
    if count!=27:failures+=1
    game.hud.quitting=true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(180)
    print("BOT ARSENAL failures=",failures," fired=",count)
    quit(1 if failures else 0)
