extends "res://tests/operators.gd"
# Capture from the live CityActor, including its weapon AnimationPlayer and first person camera.
var cam:Camera3D
var environment:Environment
var stage:Node3D
var frames:=0
var fps:=30.0
const IDs=["carbine","marksman","burst","assault"]

func light(p:Vector3,w:float,c:Color,shadow=false):
    var l=DirectionalLight3D.new()
    stage.add_child(l)
    l.position=p
    l.look_at(Vector3.ZERO)
    l.light_energy=w
    l.light_color=c
    l.shadow_enabled=shadow
    l.directional_shadow_max_distance=12
    l.shadow_bias=.015
    l.shadow_blur=1.5

func setup_stage():
    stage=Node3D.new()
    root.add_child(stage)
    cam=Camera3D.new()
    stage.add_child(cam)
    cam.current=true
    var e=Environment.new()
    e.background_mode=Environment.BG_COLOR
    e.background_color=Color("2a333c")
    e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color=Color("b1c2d2")
    e.ambient_light_energy=.41
    e.reflected_light_source=Environment.REFLECTION_SOURCE_BG
    e.tonemap_mode=Environment.TONE_MAPPER_FILMIC
    cam.environment=e
    environment=e
    var room=WorldEnvironment.new()
    stage.add_child(room)
    room.environment=e
    light(Vector3(3.2,4.35,-3.3),1.08,Color("ffe7cf"),true)
    light(Vector3(-3,.5,-2.1),.46,Color("c4d6ff"))
    light(Vector3(-2,3,4),1.40,Color("d4ecff"))
    # A continuous cyclorama around the moving actor and a matte floor that receives shadows.
    var floor_node=CityModels.box(stage,Vector3(90,.03,90),Vector3(0,-.015,0),CityModels.material(Color("19212a"),.04,.89))
    floor_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var deck=ShaderMaterial.new()
    deck.shader=Shader.new()
    deck.shader.code="""shader_type spatial;
        varying vec3 p;
        void vertex(){p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
        void fragment(){
            float d=distance(CAMERA_POSITION_WORLD,p);
            vec2 s=fract(p.xz*.881)-.5;
            float edge=1.-smoothstep(.0,.004,min(.5-abs(s.x),.5-abs(s.y)));
            float grain=fract(52.982*fract(dot(floor(p.xz*210.),vec2(.06711,.005837))));
            float fade=smoothstep(4.3,12.,d);
            ALBEDO=vec3(.021,.029,.039)*(1.-.27*edge+.09*(grain-.5))*(1.-fade);
            ROUGHNESS=.89;
            SPECULAR=.25*(1.-fade);
            vec2 q=SCREEN_UV-vec2(.5,.60);
            EMISSION=mix(vec3(.019,.024,.036),vec3(.115,.145,.186),exp(-dot(q,q)*4.85))*fade;
        }"""
    floor_node.material_override=deck
    var mat=ShaderMaterial.new()
    mat.shader=Shader.new()
    mat.shader.code="""shader_type spatial;
        render_mode unshaded, cull_disabled,shadows_disabled;
        void fragment() {
            vec2 q=SCREEN_UV-vec2(.5,.60);
            ALBEDO=mix(vec3(.019,.024,.036),vec3(.115,.145,.186),exp(-dot(q,q)*4.85));
        }"""
    var screen=MeshInstance3D.new()
    screen.mesh=SphereMesh.new()
    screen.mesh.radius=31.
    screen.mesh.height=62.
    screen.material_override=mat
    screen.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    stage.add_child(screen)
    root.msaa_3d=Viewport.MSAA_4X
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED

func focus(a:float,up:float,h:float,sz:float,x=0.,z=-.05):
    cam.current=true
    cam.projection=Camera3D.PROJECTION_PERSPECTIVE
    cam.fov=19.
    var target=Vector3(x,h,z)
    var distance=.5*sz/tan(deg_to_rad(cam.fov*.5))
    cam.position=target+Vector3(sin(a),up,-cos(a)).normalized()*distance
    cam.look_at(target,Vector3.UP)

func snap(n:String):
    await process_frame
    await RenderingServer.frame_post_draw
    var img=root.get_texture().get_image()
    var err=img.save_png(out+"/"+n+".png")
    if err!=OK:push_error(n)
    print("SAVED ",n)

func exhibit(i:int):
    for j in 4:
        var a=views[j]
        a.visible=i==j or i<0
        a.set_local_view(false)
        a.position=Vector3.ZERO
        a.set_look(0,.0)
        a.body.advance(0)
    cam.current=true
    return views[i]

func pose(a:CityActor,clip:String,t:float):
    var h=a.handling
    if h.active():
        if clip!=h.action:
            if clip.is_empty():h.reset()
            else:h.play(clip)
        h.elapsed=h.duration*t
        h.standby=t
        h.present()
    a.reload_left=(1.0-t)*a.equipment[a.equipped].get("reload",0) if clip.begins_with("Reload") else 0.
    a.body.motion.shot_age=h.elapsed if clip.begins_with("Fire") else 5.
    a.body.advance(0.)

func lineup():
    exhibit(-1)
    for i in 4:
        var a=views[i]
        a.position=Vector3((1.5-i)*.865,0,abs(1.5-i)*.10)
        a.set_look([-.22,-.23,.20,.29][i],[-.45,-.34,-.16,-.39][i])
        a.body.reset_pose()
        pose(a,"",.53*i)
    focus(0,.025,.942,2.205,0,0)
    await snap("roster")

func run():
    setup_stage()
    for i in 4:
        var a=person(i)
        set_gun(a,IDs[i])
    await process_frame
    await lineup()
    for j in 4:
        var a=exhibit(j)
        var h=a.handling
        var k=a.model_kind
        a.set_local_view(true)
        pose(a,"",.14)
        await snap("fp_"+k)
        pose(a,"Reload",.438)
        await snap("fp_reload_"+k)
        pose(a,"",0.)
        h.aim=1.
        pose(a,"",0)
        await snap("fp_aim_"+k)
        h.aim=0.
        a.set_local_view(false)
        cam.current=true
        var times=[.0,.2,.44,.67,.794,.89]
        for i in times.size():
            pose(a,"ReloadEmpty" if i>0 else "",times[i])
            focus(-1.07,.15,1.35,.715,0,-.334)
            await snap("grip_"+k+str(i))
        pose(a,"",.145)
        focus(.87,.147,1.337,.423,0,-.47)
        await snap("trigger"+str(j))
        focus(-.96,.21,1.337,.423,0,-.47)
        await snap("hold"+str(j))
        focus(.407,.074,1.595,.487,0,-.08)
        await snap("face"+str(j))
    var a=exhibit(0)
    for id in ["quiet","heavy","auto_scatter","p_dw","dual","g3sg1","utility","smoke","bomb"]:
        a.set_local_view(true)
        set_gun(a,id)
        pose(a,"",.28)
        a.body.advance(.6)
        await snap("fp_"+a.model_kind)
    a.set_local_view(false)
    cam.current=true
    set_gun(a,"carbine")
    for v in [["Attach",.27],["Attach",.66],["Detach",.857],["Inspect",.55]]:
        pose(a,v[0],v[1])
        focus(-1.02,.087,1.35,1.04,0,-.354)
        await snap("hand_"+v[0]+str(roundi(v[1]*100)))
    print("LENS DONE ",RenderingServer.get_current_rendering_driver_name())
    quit()

