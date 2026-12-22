extends SceneTree
# Lit, reproducible in-engine inspection. Uses real skeletal animation and the project's firearm factory.
const Motion := preload("res://operators/motion.gd")
const NAMES = ["policie_stit","policie_filtr","terorista_zmije","terorista_mraz"]
var camera:Camera3D
var scene:Node3D
var views=[]
var base=OS.get_environment("B")
var output=OS.get_environment("PROOF")
func _initialize():run.call_deferred()

func light(pos:Vector3,energy:float,c:Color,shadow=false):
    var l=DirectionalLight3D.new()
    scene.add_child(l)
    l.position=pos
    l.look_at(Vector3.ZERO)
    l.light_energy=energy
    l.light_color=c
    l.shadow_enabled=shadow
    l.directional_shadow_max_distance=12
    l.shadow_bias=.015
    l.shadow_blur=1.6

func setup():
    scene=Node3D.new()
    root.add_child(scene)
    camera=Camera3D.new()
    scene.add_child(camera)
    camera.current=true
    var e=Environment.new()
    e.background_mode=Environment.BG_COLOR
    e.background_color=Color("647787")
    e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color=Color("d4e4ff")
    e.ambient_light_energy=.45
    e.reflected_light_source=Environment.REFLECTION_SOURCE_BG
    e.tonemap_mode=Environment.TONE_MAPPER_FILMIC
    camera.environment=e
    light(Vector3(3,5,-4),1.26,Color("fff3db"),true)
    light(Vector3(-3,1,-1.7),.38,Color("c7daf9"))
    light(Vector3(-2,3,4),1.53,Color("ebf6ff"))
    var floor_node=CityModels.box(scene,Vector3(90,.03,90),Vector3(0,-.015,0),CityModels.material(Color("515e6b")))
    floor_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.msaa_3d=Viewport.MSAA_4X
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED

func focus(a:float,up:float,h:float,sz:float,x=0.,z=-.05):
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=sz
    var target=Vector3(x,h,z)
    camera.position=target+Vector3(sin(a)*4,up,-cos(a)*4)
    camera.look_at(target,Vector3.UP)

func snap(n:String):
    await process_frame
    await RenderingServer.frame_post_draw
    var img=root.get_texture().get_image()
    var err=img.save_png(output+"/"+n+".png")
    if err!=OK:push_error(n)
    print("SAVED ",n)

func add_model(i:int,x:float,k:String):
    var model=load("res://operators/"+NAMES[i]+".glb").instantiate()
    scene.add_child(model)
    model.position.x=x
    var sk=model.find_child("Skeleton3D",true,false)
    var player=model.find_children("*","AnimationPlayer",true,false)[0]
    player.active=false
    var m=Motion.new()
    m.bind(sk)
    m.kind={"m4a1":"rifle","glock":"pistol","ak47":"rifle","awp":"marksman"}.get(k,k)
    var mount=Node3D.new()
    model.add_child(mount)
    var gun=CityModels.gun(k)
    mount.add_child(gun)
    var d={"kind":k,"home":gun.get_node("Weapon/Pose/Support").transform if gun.has_node("Weapon/Pose") else Transform3D.IDENTITY,"body":model,"m":m,"mount":mount,"gun":gun,"kind":k}
    views.append(d)
    return d

func evaluate(d):
    var m=d.m
    if d.gun.has_node("Weapon/Pose"):
        var player=d.gun.get_node("AnimationPlayer")
        player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
        var clip="Reload" if m.reload_t>0 else ("Fire" if m.shot_age<.2 else ("Run" if m.run else "Idle"))
        player.play(clip)
        var at=m.reload_t*player.get_animation(clip).length if m.reload_t else (m.shot_age if clip=="Fire" else fposmod(m.time,player.get_animation(clip).length))
        player.seek(at,true)
        var sockets=d.gun.get_node("Weapon/Pose")
        m.tools={"frame":sockets.transform,"home":d.home,"model":d.kind,"clip":clip,"ak":d.kind=="ak47","progress":at/player.get_animation(clip).length,"right":sockets.transform*sockets.get_node("Grip").transform,"left":sockets.transform*sockets.get_node("Support").transform,"mag":sockets.transform*sockets.get_node("Magazine").transform,"ak":d.kind=="ak47","clip":clip,"progress":m.reload_t}
    m.evaluate()
    d.mount.transform=m.gun
    d.mount.visible=not m.release
    var mag=d.gun.find_child("MagBody",true,false)
    if mag:mag.transform=m.mag

func run():
    setup()
    for i in 4:
        var d=add_model(i,(1.5-i)*.84,["m4a1","awp","glock","ak47"][i])
        d.body.rotation.y=[-.49,-.24,.24,.50][i]
        d.m.pitch=[-.51,-.39,-.27,-.43][i]
        evaluate(d)
    focus(0,.19,.92,2.09)
    await snap("lineup")
    for d in views:
        d.body.rotation.y=0
        d.m.pitch=0
        evaluate(d)
    for v in [["front",0,.0],["back",PI,.0],["side",1.571,.25],["side2",-1.571,.25],["top",.0,38.0]]:
        if absf(v[1])>1.5 and absf(v[1])<2:
            for d in views:d.body.rotation.y=-v[1]
            focus(0,v[2],.91,2.13)
        else:
            for d in views:d.body.rotation.y=0
            focus(v[1],v[2],.91,2.13)
        await snap(v[0])
    # lens.gd owns the in-game face and grip views.
    var a=views[0]
    a.body.position.x=0
    for o in views:o.body.visible=o==a
    var m=a.m
    for v in [["still",{}],["kneel",{"crouch":1.0}],["low",{"crouch":1.0,"motion":1.0,"cycle":.23}],["run",{"motion":1.0,"run":1.0,"cycle":.12}],["sidewalk",{"motion":1.0,"heading":Vector3.RIGHT,"cycle":.67}],["jump",{"air":1.0}],["mag",{"reload_t":.4}],["aim",{"ads":1.0}],["death",{"fallen":1.0}]]:
        for key in v[1]:m.set(key,v[1][key])
        evaluate(a)
        focus(-.72,.49,.9,2.08)
        await snap(v[0]+"_a")
        focus(PI*.5,.02,.9,2.08)
        await snap(v[0]+"_b")
        for key in v[1]:m.set(key,Vector3.FORWARD if key=="heading" else 0.0)
    print("STUDIO DONE ",RenderingServer.get_current_rendering_driver_name())
    quit()

