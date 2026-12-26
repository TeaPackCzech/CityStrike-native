extends SceneTree

const DT := 1.0/60
var game := CityGame.new()
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok:bool,label:String) -> void:
    if not ok: failures+=1
    print("PASS " if ok else "FAIL ",label)

func tick_bot(a:CityActor,order:Dictionary) -> Dictionary:
    if not game.bot_brains.has(a.actor_id):
        game.bot_brains[a.actor_id]=game.BotBrain.new(a.actor_id,game.now)
    var cmd:Dictionary=game.bot_brains[a.actor_id].command(game,a,DT,order)
    a.step(DT,cmd,true)
    return cmd

func run() -> void:
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    if not await game.start_local("training",10,2,"bomb"): quit(1);return
    game.set_physics_process(false)
    game.handle_event(game.rules.start_round(game.now))
    game.rules.phase=CityRules.Phase.COMBAT
    var squad:Array[CityActor]=[]
    var enemy:=game.local_actor()
    for a:CityActor in game.players.values():
        if a.team==3:
            a.position=Vector3(-35+1.15*squad.size(),.02,0)
            a.set_look(-PI/2,0)
            squad.append(a)
        else:
            a.alive=false
            a.collision_layer=0
    var order:={"target":Vector3(35,.07,0),"stop":.6,"role":"entry"}
    var left:={}
    var right:={}
    var paths:={}
    var spread:=0.0
    for frame in 300:
        await physics_frame
        game.now+=DT
        var low:=INF
        var high:=-INF
        for a in squad:
            tick_bot(a,order)
            if frame==0: paths[str(game.bot_routes[a.actor_id].path)]=true
            low=minf(low,a.position.z)
            high=maxf(high,a.position.z)
            var motion:=Vector2(a.velocity.x,a.velocity.z)
            if motion.length()>2.0:
                var angle:=angle_difference(atan2(-motion.x,-motion.y),a.yaw)
                if angle>.63: left[a.actor_id]=true
                if angle<-.63: right[a.actor_id]=true
        if frame>120:spread+=high-low
    for member in squad:print("formation ",member.actor_id," ",member.position," next ",game.bot_routes[member.actor_id].index)
    print("formation mean width=",spread/179," m left=",left.size()," right=",right.size()," paths=",paths.size())
    check(spread/179>6.0 and squad.all(func(a):return a.position.x>-23),"ten in single file spread out while advancing")
    check(left.size()>=8 and right.size()>=8,"moving flank scans in both directions")
    var bot:=squad[0]
    for a in squad:
        if a!=bot:
            a.alive=false
            a.collision_layer=0
    enemy.spawn_at(Vector3(37,.02,9),false,PI/2)
    bot.position=Vector3(-37,.02,9)
    bot.set_look(-PI/2,0)
    bot.velocity=Vector3.ZERO
    bot.credits=12000
    bot.buy("marksman")
    bot.equip("marksman")
    bot.handling.reset()
    bot.fire_control.rng.seed=210
    game.bot_brains.clear()
    game.bot_routes.clear()
    order.target=enemy.position
    var fired:=false
    var scoped:=false
    var hit:=false
    for frame in 150:
        await physics_frame
        game.now+=DT
        var cmd:=tick_bot(bot,order)
        scoped=bot.handling.scoped()
        if bot.try_fire(cmd.fire,cmd.get("aim",false)):
            fired=true
            game.fire_weapon(bot)
            hit=enemy.health<100
            print("AWP distance=",bot.position.distance_to(enemy.position)," tick=",frame," scoped=",scoped," cone=",bot.fire_control.shot_cone," victim HP=",enemy.health)
            break
    check(fired and scoped and hit and bot.position.distance_to(enemy.position)>72,"AWP acquires, stops, scopes and hits beyond map vision")
    enemy.spawn_at(Vector3(-12,.01,0),false,PI/2)
    bot.position=Vector3(-16,.01,0)
    bot.set_look(-PI/2,0)
    game.bot_brains.clear()
    order.target=bot.position
    for frame in 60:
        await physics_frame
        game.now+=DT
        tick_bot(bot,order)
    check(bot.equipped==bot.inventory.secondary,"sniper draws loaded pistol at four metres")
    enemy.position=Vector3(14,.01,0)
    bot.position=Vector3(-14,.01,0)
    bot.velocity=Vector3.ZERO
    bot.health=30
    bot.set_look(-PI/2,0)
    game.bot_brains.clear()
    var hidden:=0
    for frame in 165:
        await physics_frame
        game.now+=DT
        tick_bot(bot,order)
        if frame%15==0:print("cover ",frame," bot=",bot.position," target=",game.bot_brains[bot.actor_id].cover_point," left=",game.bot_brains[bot.actor_id].hide_until-game.now)
        if not game.clear_reach(enemy.eye_position(),bot.eye_position()):hidden+=1
    print("hidden ticks=",hidden," position=",bot.position)
    check(hidden>30,"wounded bot physically breaks line of sight behind a prop")
    game.leave_session()
    await process_frame
    if not await game.start_local("policka",20,2,"domination"):quit(1);return
    game.set_physics_process(false)
    game.domination.deploy(game.local_actor(),-1)
    game.domination.prepare()
    var guns:={}
    for a:CityActor in game.players.values():
        if not a.bot:continue
        for slot in ["primary","secondary"]:guns[a.inventory[slot]]=true
    print("opening firearms ",guns.keys())
    check(guns.size()==24,"all 24 firearms distributed in 20v20")
    game.hud.quitting=true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(180)
    print("BOT DYNAMICS failures=",failures)
    quit(1 if failures else 0)
