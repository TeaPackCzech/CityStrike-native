extends SceneTree

func _initialize() -> void:run.call_deferred()

func run() -> void:
    var game=CityGame.new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    if not await game.start_local("training",1,CityRules.DEFENDERS):quit(1);return
    game.set_physics_process(false)
    var player=game.local_actor()
    var material=CityModels.material(Color("a7b3b0"))
    game.arena.solid_box(Vector3(0,1.53,0),Vector3(3.0,.22,3.0),material,1)
    player.global_position=Vector3(0,.08,4.0)
    for i in 30:
        await physics_frame
        player.step(1.0/60,{"crouch":true},true)
    if player.capsule.height>1.3:push_error("Player failed to crouch");quit(1);return
    player.global_position=Vector3(0,.08,0)
    player.velocity=Vector3.ZERO
    for i in 30:
        await physics_frame
        player.step(1.0/60,{},true)
    var protected_height=player.capsule.height
    var retained_crouch=player.crouched
    var stayed_inside=Vector2(player.position.x,player.position.z).length()<.25
    print("HEADROOM_COVERED height=",protected_height," crouched=",retained_crouch," inside=",stayed_inside)
    player.global_position=Vector3(0,.08,4.0)
    player.velocity=Vector3.ZERO
    for i in 30:
        await physics_frame
        player.step(1.0/60,{},true)
    var stood=is_equal_approx(player.capsule.height,1.82) and not player.crouched
    var safe=protected_height<1.45 and retained_crouch and stayed_inside and stood and (player.collision_mask&8)!=0
    print("HEADROOM_OPEN height=",player.capsule.height," stood=",stood," water_layer=",(player.collision_mask&8)!=0," ","PASS" if safe else "FAIL")
    game.hud.quitting=true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    var drain=Time.get_ticks_msec()+400
    while Time.get_ticks_msec()<drain:
        await process_frame
        OS.delay_msec(4)
    quit(0 if safe else 1)
