extends SceneTree

# Measure the real game at Full HD in Metal, with HUD, actors, weapons,
# moving first-person camera and live bot logic. No saved settings are edited.
var game:CityGame
var view:SubViewport
var output:String
var results:Array=[]

func _initialize() -> void: run.call_deferred()

func sample(name:String, point:Vector3, target:Vector3) -> void:
    var player=game.local_actor()
    var ground=game.arena.ground_at(point.x,point.z)
    if ground.y < -90.0:
        push_error("Unwalkable test position: "+name)
        return
    player.global_position=ground+Vector3.UP*.1
    player.velocity=Vector3.ZERO
    var direction=target-player.eye_position()
    var heading=atan2(-direction.x,-direction.z)
    game.look_yaw=heading
    game.look_pitch=0.0
    player.set_look(heading,0.0)
    for i in 12:await RenderingServer.frame_post_draw
    var delays:Array[float]=[]
    var begin=Time.get_ticks_usec()
    var prev=begin
    Input.action_press("forward")
    while Time.get_ticks_usec()-begin<4_000_000:
        var elapsed=float(Time.get_ticks_usec()-begin)/1_000_000.0
        game.look_yaw=heading+sin(elapsed*1.8)*.04
        await RenderingServer.frame_post_draw
        var now=Time.get_ticks_usec()
        delays.append(float(now-prev)/1000.0)
        prev=now
        if not player.alive:break
    Input.action_release("forward")
    delays.sort()
    var total=0.0
    for delay in delays:total+=delay
    var worst_count=maxi(1,ceili(delays.size()*.01))
    var slowest=0.0
    for i in range(delays.size()-worst_count,delays.size()):slowest+=delays[i]
    var record={"scene":name,"size":[view.size.x,view.size.y],"frames":delays.size(),"mean_fps":1000.0*delays.size()/maxf(1.0,total),"one_percent_low":1000.0*worst_count/maxf(1.0,slowest),"max_frame_ms":delays.back(),"player_alive":player.alive,"distance_m":player.global_position.distance_to(ground)}
    results.append(record)
    print("MATCH_FHD ",JSON.stringify(record))
    await RenderingServer.frame_post_draw
    if view.get_texture().get_image().save_png(output+"/match-"+name+".png")!=OK:push_error("Screenshot failed: "+name)

func run() -> void:
    output=OS.get_cmdline_user_args()[0]
    view=SubViewport.new()
    view.size=Vector2i(1920,1080)
    view.world_3d=World3D.new()
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    game=CityGame.new()
    game.skip_preview=true
    game.settings.values.vsync=false
    game.settings.values.fps_limit=0
    game.settings.values.render_scale=1.0
    game.settings.values.shadows=true
    game.settings.values.msaa=2
    game.settings.values.fxaa=true
    game.settings.values.resolution=2
    game.settings.values.brightness=1.0
    view.add_child(game)
    await process_frame
    if not await game.start_local("policka",3,CityRules.DEFENDERS):quit(1);return
    await physics_frame
    var player=game.local_actor()
    player.credits=8000
    if game.server_buy(player,"carbine")!="Zakoupeno":quit(1);return
    game.now=game.rules.deadline
    game.handle_event(game.rules.advance(game.now,{2:3,3:3},{2:3,3:3}))
    await sample("city",Vector3(148.2,0,-92.4),Vector3(124,0,-121))
    if not player.alive:
        game.handle_event(game.rules.start_round(game.now))
        game.now=game.rules.deadline
        game.handle_event(game.rules.advance(game.now,{2:3,3:3},{2:3,3:3}))
    await sample("promenade",Vector3(-22,0,81.1),Vector3(12,0,77.3))
    var file=FileAccess.open(output+"/match-performance.json",FileAccess.WRITE)
    file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"results":results},"  "))
    file.close()
    game.hud.quitting=true
    game.leave_session()
    game.hud.stop_audio()
    view.queue_free()
    await process_frame
    await create_timer(.4).timeout
    quit(0 if results.size()==2 else 1)
