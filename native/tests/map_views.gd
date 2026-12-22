extends SceneTree

func _initialize() -> void: run.call_deferred()

func run() -> void:
    var args=OS.get_cmdline_user_args()
    var config:Dictionary={}
    var reference=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
    for frame in reference.frames:config[frame.key]=frame.view
    var scene=SubViewport.new()
    scene.size=Vector2i(1920,1080)
    scene.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    scene.world_3d=World3D.new()
    scene.msaa_3d=Viewport.MSAA_4X
    scene.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    root.add_child(scene)
    var arena=load("res://scripts/arena.gd").new()
    scene.add_child(arena)
    arena.build("policka")
    var camera=Camera3D.new()
    camera.near=.25
    camera.far=8000
    scene.add_child(camera)
    camera.make_current()
    var keys=Array(args).slice(2)
    if keys.is_empty(): keys=Array(config.keys())
    for key in keys:
        var row=config[key]
        camera.position=Vector3(row[2][0],row[2][1],row[2][2])
        camera.look_at(Vector3(row[1][0],row[1][1],row[1][2]))
        camera.fov=row[3]
        for i in 12: await RenderingServer.frame_post_draw
        var start=Time.get_ticks_msec()
        var frames=0
        while Time.get_ticks_msec()-start<2000:
            await RenderingServer.frame_post_draw
            frames+=1
        print("STEADY ",key," ",float(frames)*1000.0/(Time.get_ticks_msec()-start)," FPS")
        var path=args[1]+"/"+key+".png"
        var err=scene.get_texture().get_image().save_png(path)
        print("CAPTURE ",key," ",err," FPS ",Engine.get_frames_per_second()," size ",scene.size," drawcalls ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
        if err!=OK:quit(1);return
    if OS.get_environment("CITYSTRIKE_QA_4K")=="1":
        scene.size=Vector2i(3840,2160)
        for key in ["city","facade","promenade"]:
            var row=config[key]
            camera.position=Vector3(row[2][0],row[2][1],row[2][2])
            camera.look_at(Vector3(row[1][0],row[1][1],row[1][2]))
            camera.fov=row[3]
            for i in 12:await RenderingServer.frame_post_draw
            var err=scene.get_texture().get_image().save_png(args[1]+"/"+key+"-4k.png")
            print("CAPTURE_4K ",key," ",err)
            if err!=OK:quit(1);return
    print("RENDERER ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_current_rendering_driver_name())
    scene.queue_free()
    await process_frame
    await process_frame
    quit()
