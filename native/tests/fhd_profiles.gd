extends SceneTree
# Usage with a 120 Hz display: --script tests/fhd_profiles.gd -- /Volumes/CityStrikeBuild/qa/fhd all
# Other runs: fast, capped, long, short, fsr, both. No saved player profile is modified.
# Record real wall times in the window. Shots and screenshots are separate,
# and the clock stops on death, before entering the spectator view.

var game:CityGame
var output:String
var records=[]
var failures=[]
var path_id:String
var vp:Viewport
var monitor_id:=-1
var screen:Vector2i

func _initialize():run.call_deferred()

func verify(ok:bool,msg:String):
    if not ok:
        failures.append(msg)
        push_error(msg)
    else:print("PASS ",msg)

func save_image(name:String):
    for i in 4:await RenderingServer.frame_post_draw
    var image=vp.get_texture().get_image()
    screen=image.get_size()
    verify(screen==Vector2i(1920,1080),"FHD "+name+" "+str(screen))
    verify(image.save_png(output+"/"+name+".png")==OK,"wrote "+name)

func setup_mode(index:int,method:int):
    game.hud.open_settings()
    var menu=game.hud.settings_panel
    if index>0:
        verify(game.settings.supported(method),"supports scaler "+str(method))
        menu.scaler_choice.item_selected.emit(menu.scaler_choice.get_item_index(method))
    if index==-1:
        verify(game.settings.supported(game.settings.FSR),"supports FSR 1")
        menu.scaler_choice.item_selected.emit(menu.scaler_choice.get_item_index(game.settings.FSR))
        menu.draft.render_scale=.9
        menu.rebuild()
    else:
        menu.profile_choice.item_selected.emit(index)
    await process_frame
    verify(game.settings.profile_index(menu.draft)==index,"menu profile "+str(index))
    if index==0:
        menu.find_child("Prepare120",true,false).pressed.emit()
        await process_frame
        verify(menu.draft.monitor==monitor_id+1 and menu.draft.window_mode==2 and menu.draft.resolution==2 and menu.draft.fps_limit==120 and not menu.draft.vsync and menu.draft.render_scale==1.0 and menu.draft.upscaler==0 and menu.draft.shadows and menu.draft.ssao and menu.draft.reflections and menu.draft.msaa==2 and menu.draft.fxaa and menu.draft.glow,"120 Hz button")
    if index!=0:
        menu.draft.monitor=monitor_id+1
        menu.draft.window_mode=2
    if OS.get_cmdline_user_args()[1]!="capped":menu.draft.fps_limit=0
    menu.draft.vsync=false
    menu.draft.resolution=2
    menu.draft.show_fps=false
    menu.apply()
    await create_timer(.8).timeout
    print("PRESENT ",DisplayServer.window_get_current_screen()," ",DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())," mode=",DisplayServer.window_get_mode()," size=",root.size)
    verify(DisplayServer.window_get_current_screen()==monitor_id and DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,"external exclusive")
    var profile=game.settings.profile(maxi(index,0),method)
    if index==-1:
        profile.upscaler=game.settings.FSR
        profile.render_scale=.9
    verify(vp.scaling_3d_mode==profile.upscaler and is_equal_approx(vp.scaling_3d_scale,profile.render_scale) and vp.msaa_3d==profile.msaa,"active viewport")
    var saved=game.settings.values.duplicate(true)
    game.settings.values=game.settings.defaults()
    game.settings.read_saved()
    verify(game.settings.values==saved,"external settings reload")
    if index==0:await save_image("video")
    if index==-1:await save_image("video-fsr")
    screen=vp.get_texture().get_image().get_size()
    verify(screen==Vector2i(1920,1080),"1920x1080 viewport")
    menu.close()
    await process_frame

func run_sample(index:int,method:int,scene:String,point:Vector3,target:Vector3):
    seed(4531)
    if not await game.start_local("policka",3,CityRules.DEFENDERS):verify(false,"start");return
    for i in 12:
        await physics_frame
        if game.rules.phase==CityRules.Phase.BRIEFING:break
    verify(game.rules.phase==CityRules.Phase.BRIEFING,"briefing before shop")
    var player=game.local_actor()
    player.credits=8000
    verify(game.server_buy(player,"carbine")=="Zakoupeno" and game.players.size()==6 and game.game_mode=="bomb","Polička 3v3 Bomb, carbine")
    var prefs=game.settings.values
    verify(game.arena.pond_reflection.is_processing()==prefs.reflections and game.arena.environment.ssao_enabled==prefs.ssao and game.arena.environment.glow_enabled==prefs.glow and game.arena.light.shadow_enabled==prefs.shadows,"effects applied")
    var ground=game.arena.ground_at(point.x,point.z)
    player.global_position=ground+Vector3.UP*.1
    player.velocity=Vector3.ZERO
    var direction=target-player.eye_position()
    var heading=atan2(-direction.x,-direction.z)
    game.look_yaw=heading
    game.look_pitch=0.0
    player.set_look(heading,0.0)
    for i in 25:await RenderingServer.frame_post_draw
    game.now=game.rules.deadline
    game.handle_event(game.rules.advance(game.now,{2:3,3:3},{2:3,3:3}))
    var delays=[]
    var gpu=[]
    var cpu=[]
    var draw_count=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)
    var draw_start=draw_count
    var pipelines=[]
    var start=Time.get_ticks_usec()
    var last=start
    var rid=vp.get_viewport_rid()
    var fired=false
    var mag=30
    Input.action_press("forward")
    var duration=15_000_000 if OS.get_cmdline_user_args()[1]=="long" else 5_000_000
    while Time.get_ticks_usec()-start<duration:
        var elapsed=float(Time.get_ticks_usec()-start)*.000001
        game.look_yaw=heading+sin(elapsed*1.8)*.04
        if elapsed>.9 and not fired:
            fired=true
            Input.action_press("fire")
        if elapsed>2.6:Input.action_release("fire")
        await RenderingServer.frame_post_draw
        var now=Time.get_ticks_usec()
        var compiled=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)
        if compiled!=draw_count:
            pipelines.append({"frame":delays.size(),"time_ms":(last-start)*.001,"ms":(now-last)*.001,"new":compiled-draw_count})
            draw_count=compiled
        delays.append((now-last)*.001)
        gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
        cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
        last=now
        if not player.alive:break
        mag=mini(mag,int(player.ammunition.get("carbine",{}).get("mag",30)))
    Input.action_release("forward")
    Input.action_release("fire")
    var distance=player.global_position.distance_to(ground)
    verify(mag>=0 and mag<30 and distance>2 and distance<82,"walked and fired")
    var n=delays.size()
    var worst_count=ceili(n*.01)
    var sorted=delays.duplicate()
    sorted.sort()
    var slowest=0.0
    for i in range(n-worst_count,n):slowest+=sorted[i]
    var g=gpu.duplicate()
    var c=cpu.duplicate()
    g.sort()
    c.sort()
    var stats={"shadows":prefs.shadows,"reflections":prefs.reflections,"fxaa":prefs.fxaa,"ssao":prefs.ssao,"glow":prefs.glow,"fps_limit":Engine.max_fps,"profile":index,"scene":scene,"method":vp.scaling_3d_mode,"scale":vp.scaling_3d_scale,"msaa":vp.msaa_3d,"vsync":DisplayServer.window_get_vsync_mode(),"frames":n,"mean_fps":n*1.e6/(last-start),"one_percent_low":1000.0*worst_count/slowest,"max_frame_ms":sorted.back(),"median_ms":sorted[n/2],"p99_ms":sorted[floori(n*.99)],"gpu_ms":g[n/2],"cpu_render_ms":c[n/2],"distance_m":distance,"mag":mag,"alive":player.alive,"size":[screen.x,screen.y],"window":[vp.size.x,vp.size.y]}
    print("MATCH ",JSON.stringify(stats))
    var name=scene+"-"+str(index)+"-"+str(method)
    await save_image(name)
    var raw=FileAccess.open(output+"/"+name+".json",FileAccess.WRITE)
    raw.store_string(JSON.stringify({"stats":stats,"draw_compilations_initial":draw_start,"pipeline_events":pipelines,"ms":delays,"gpu":gpu,"cpu":cpu}))
    raw.close()
    records.append(stats)
    game.leave_session()
    await process_frame
    await process_frame

func run():
    var args=OS.get_cmdline_user_args()
    if args.size()!=2 or not args[0].begins_with("/Volumes/CityStrikeBuild/"):
        quit(1)
        return
    output=args[0]
    var which=args[1]
    for i in DisplayServer.get_screen_count():
        var refresh=DisplayServer.screen_get_refresh_rate(i)
        if refresh>=119.0 and (monitor_id<0 or refresh>DisplayServer.screen_get_refresh_rate(monitor_id)):monitor_id=i
    if monitor_id<0:
        push_error("Requires a 120 Hz monitor")
        quit(1)
        return
    vp=root
    DirAccess.make_dir_recursive_absolute(output)
    game=CityGame.new()
    game.skip_preview=true
    game.settings.path=output+"/test.cfg"
    game.settings.values=game.settings.defaults()
    game.settings.values.fps_limit=0
    vp.add_child(game)
    await process_frame
    print("RUN ",ProjectSettings.get_setting("application/config/version")," ",RenderingServer.get_video_adapter_name()," ",RenderingServer.get_current_rendering_driver_name()," refresh=",DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())," window=",root.size," onscreen=",DisplayServer.window_get_size())
    RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(),true)
    var modes=[[0,0]]
    if which=="all":modes.append_array([[1,3],[2,3],[3,3],[2,1],[-1,1]])
    if which=="fsr":modes=[[-1,1]]
    if which=="both":modes=[[-1,1],[0,0]]
    for mode in modes:
        var index=mode[0]
        var method=mode[1]
        await setup_mode(index,method)
        await run_sample(index,method,"city",Vector3(148.2,0,-92.4),Vector3(124,0,-121))
        await run_sample(index,method,"promenade",Vector3(-22,0,81.1),Vector3(12,0,77.3))
        if which in ["fast","all","capped","long","both","fsr"] and index in [-1,0]:
            await run_sample(index,method,"city-repeat",Vector3(148.2,0,-92.4),Vector3(124,0,-121))
            await run_sample(index,method,"spawn",game.arena.spawns[2][0],game.arena.sites[0])
    var summary=FileAccess.open(output+"/report.json",FileAccess.WRITE)
    summary.store_string(JSON.stringify({"version":ProjectSettings.get_setting("application/config/version"),"display_hz":DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen()),"driver":RenderingServer.get_current_rendering_driver_name(),"device":RenderingServer.get_video_adapter_name(),"samples":records,"failures":failures},"  "))
    summary.close()
    game.hud.quitting=true
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    await create_timer(.5).timeout
    print("END FAILURES ",failures)
    quit(0 if failures.is_empty() else 1)
