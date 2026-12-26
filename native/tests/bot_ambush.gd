extends SceneTree

const DT := 1.0/60
var game := CityGame.new()

func _initialize() -> void: run.call_deferred()

func run() -> void:
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    if not await game.start_local("training",10,2,"bomb"):
        quit(1)
        return
    game.set_physics_process(false)
    game.handle_event(game.rules.start_round(game.now))
    game.rules.phase=CityRules.Phase.COMBAT
    var squad:Array[CityActor]=[]
    var shooter:=game.local_actor()
    for a:CityActor in game.players.values():
        if a.team==3:
            a.spawn_at(Vector3(-35+1.15*squad.size(),.02,9),false,-PI/2)
            squad.append(a)
            game.bot_brains[a.actor_id]=game.BotBrain.new(a.actor_id,game.now)
        elif a!=shooter:
            a.alive=false
            a.collision_layer=0
    shooter.spawn_at(Vector3(29,.02,9),false,PI/2)
    shooter.credits=12000
    shooter.buy("marksman")
    shooter.equip("marksman")
    shooter.handling.reset()
    await physics_frame
    # One straight AWP round along the line, outside hearing range.
    shooter.fire_control.shot_basis=Basis(Vector3.UP,PI/2)
    shooter.fire_control.shot_cone=0
    game.fire_weapon(shooter)
    var lead:=squad.pop_back() as CityActor
    var alerted:=0
    var targets:=0
    for a in squad:
        var brain=game.bot_brains[a.actor_id]
        if brain.pressure_until>game.now: alerted+=1
        if brain.target_id!=0: targets+=1
    var order:={"target":Vector3(35,.07,9),"stop":.6,"role":"entry"}
    for frame in 60:
        await physics_frame
        game.now+=DT
        for a in squad:
            var cmd:Dictionary=game.bot_brains[a.actor_id].command(game,a,DT,order)
            a.step(DT,cmd,true)
    var left:=0
    var right:=0
    for a in squad:
        var dz:=a.position.z-9
        if dz>1: left+=1
        if dz< -1: right+=1
    var ok:=not lead.alive and squad.size()==9 and alerted>=6 and targets==0 and left>0 and right>0 and left+right>=6
    print("BOT AMBUSH lead_dead=",not lead.alive," alerted=",alerted," instant_targets=",targets," clear_after_1s=",left+right," of ",squad.size()," positive_z=",left," negative_z=",right," pass=",ok)
    game.hud.quitting=true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(180)
    quit(0 if ok else 1)
