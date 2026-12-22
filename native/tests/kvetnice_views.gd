extends SceneTree

# Ground-relative eye height, ground-relative focal point and vertical FOV.
const VIEWS = {
    "01-Proutnice":[[-9,2.1,-2],[-29,3.8,-13],51],
    "02-Molo":[[-13,1.79,-54],[8,1.18,-53],61],
    "03-Louka":[[-49,1.76,51],[-31,1.54,49],55],
    "04-Klub":[[-30,1.89,-15],[-25,3.3,-34],53],
    "05-Lavka":[[11,1.87,6],[-16,2,-3],51],
    "06-Na-Ladech":[[-106,1.72,-43],[-87,2.2,-28],61],
    "07-Hriste":[[5,1.77,34],[4,2.4,22],59],
    "08-Tvrz":[[93.5,2.2,19],[104,2.3,9],48],
    "09-Rybnik":[[16,6.6,-71],[-20,2,-47],45],
    "10-Vyrez":[[0,198,20],[0,2,4],68],
    "11-Sad":[[-79,2,61],[-73,1.84,49],57],
    "12-U-mola":[[2,2.09,-57],[-17,2.1,-47],56],
    "13-Koruny":[[-44,1.75,2],[-30,1.87,-14],56],
    "14-Zastavka":[[-30,1.78,94],[-49,2.2,84],55],
    "15-U-vody":[[-23,1.75,15],[-4,1.37,0],64],
    "16-Trh":[[-23,1.83,54],[-39,1.7,51],56],
    "17-Lodka":[[8,1.52,-61],[-6,1.9,-51],54]
}
func _initialize() -> void: run.call_deferred()
func pos(arena:CityArena,p:Array) -> Vector3:
    return arena.ground_at(p[0],p[2])+Vector3.UP*p[1]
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
    arena.build("kvetnice")
    var camera := Camera3D.new()
    camera.near=.066
    camera.far=950
    scene.add_child(camera)
    camera.make_current()
    await physics_frame
    await physics_frame
    var dest:=OS.get_cmdline_user_args()[0]
    DirAccess.make_dir_recursive_absolute(dest)
    for key in VIEWS:
        camera.position=pos(arena,VIEWS[key][0])
        camera.look_at(pos(arena,VIEWS[key][1]))
        camera.fov=VIEWS[key][2]
        arena.pond_reflection.sight_time=1
        for j in 10:await RenderingServer.frame_post_draw
        var err:=scene.get_texture().get_image().save_jpg(dest+"/"+key+".jpg",.965)
        print("CAPTURE ",key," ",err," ",scene.size," reflection ",arena.pond_reflection.viewing_water)
        if err!=OK:
            quit(1)
            return
    print("RENDERER ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_current_rendering_driver_name())
    scene.queue_free()
    await process_frame
    await process_frame
    quit()
