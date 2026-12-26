extends SceneTree

var game:=CityGame.new()
func _initialize() -> void:run.call_deferred()

func run() -> void:
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    if not await game.start_local("training",1,2,"bomb"):quit(1);return
    game.handle_event(game.rules.start_round(game.now))
    game.rules.phase=CityRules.Phase.COMBAT
    game.rules.deadline=game.now+120
    game.now+=58.13333333
    game.smoke_grenade(Vector3(0,0,9))
    var cloud:Dictionary=game.clouds[0]
    var until:float=cloud.until
    print("SMOKE EXPIRY due=",until)
    for i in 990:
        await physics_frame
        if absf(game.now-until)<.04:print("SMOKE now=",game.now," valid=",is_instance_valid(cloud.node)," count=",game.clouds.size())
    var ok:=not is_instance_valid(cloud.node) and game.clouds.is_empty()
    print("BOT SMOKE EXPIRY pass=",ok)
    game.hud.quitting=true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(180)
    quit(0 if ok else 1)
