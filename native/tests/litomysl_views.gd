extends SceneTree

const VIEWS = {
    "Radnice":[Vector3(5,6.1,29),Vector3(-19,16,2),58],
    "Podsin":[Vector3(17.2,5.25,21.5),Vector3(27.5,5.6,36),72],
    "Toulovcovo":[Vector3(36,6.9,-51),Vector3(68,10,-66),57],
    "Rytiri":[Vector3(9,5.76,43),Vector3(29,9.3,40),54],
    "Pansky":[Vector3(18,6.9,82),Vector3(-10,9,65),55],
    "Strechy":[Vector3(65,71,77),Vector3(-6,4,-21),61],
    "Vez":[Vector3(5,28,24),Vector3(-21,26,3),52],
    "Ulice":[Vector3(-20,5.3,-70),Vector3(-11,7.3,-25),64],
    "Pruchod":[Vector3(-21.7,5.17,25),Vector3(-17,5.45,47),70],
    "Sloup":[Vector3(55,7.3,136),Vector3(37,9.5,121),56]
}

func _initialize() -> void: run.call_deferred()

func run() -> void:
    var scene := SubViewport.new()
    scene.size=Vector2i(1920,1080)
    scene.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    scene.world_3d=World3D.new()
    scene.msaa_3d=Viewport.MSAA_4X
    scene.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
    root.add_child(scene)
    var arena := CityArena.new()
    scene.add_child(arena)
    arena.build("litomysl")
    var camera := Camera3D.new()
    camera.near=.08
    camera.far=1000
    scene.add_child(camera)
    camera.make_current()
    var dest:=OS.get_cmdline_user_args()[0]
    DirAccess.make_dir_recursive_absolute(dest)
    for key in VIEWS:
        camera.position=VIEWS[key][0]
        camera.look_at(VIEWS[key][1])
        camera.fov=VIEWS[key][2]
        for j in 8:await RenderingServer.frame_post_draw
        var err:=scene.get_texture().get_image().save_png(dest+"/"+key+".png")
        print("CAPTURE ",key," ",err," ",scene.size)
        if err!=OK:
            quit(1)
            return
    print("RENDERER ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_current_rendering_driver_name())
    scene.queue_free()
    await process_frame
    await process_frame
    quit()
