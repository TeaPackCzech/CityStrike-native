extends "res://tests/lens.gd"
# High-resolution stills of the in-game models. The same armature and weapon poses are used in a match.
func run():
    setup_stage()
    var lamps=stage.find_children("*","DirectionalLight3D",false,false)
    lamps[0].light_color=Color("ffdebd")
    lamps[0].light_energy=1.27
    lamps[0].directional_shadow_max_distance=8.5
    lamps[0].directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
    lamps[0].shadow_normal_bias=.34
    lamps[1].light_energy=.31
    lamps[1].light_color=Color("a6cfff")
    lamps[2].light_energy=1.86
    lamps[2].light_color=Color("d4ecff")
    environment.ambient_light_energy=.215
    var props=stage.find_children("*","MeshInstance3D",false,false)
    for n in props:
        var material=n.material_override as ShaderMaterial
        if not material:continue
        material.shader.code=material.shader.code.replace("vec3(.019,.024,.036),vec3(.115,.145,.186),exp(-dot(q,q)*4.85)","vec3(.004,.009,.014), mix(vec3(.067,.141,.19),vec3(.218,.136,.096), smoothstep(.34,.66,SCREEN_UV.x)),exp(-dot(q*vec2(.75,1.),q)*6.8)")
    for i in 4:
        var a=person(i)
        set_gun(a,IDs[i])
    await process_frame
    exhibit(-1)
    for i in 4:
        var a=views[i]
        a.position=Vector3([1.13,.37,-.34,-1.08][i],0,[-.19,.18,.16,-.19][i])
        a.set_look([-.69,-.27,.28,.64][i],[-.052,-.38,-.16,-.08][i])
        a.body.reset_pose()
        a.crouched=i==0 or i==3
        a.body.advance(.34)
        a.handling.aim=[.71,.12,.17,.65][i]
        pose(a,"",.37*i)
    focus(0,-.065,.892,2.395,0,0.)
    for j in 5:await RenderingServer.frame_post_draw
    await snap("ctyri")
    for i in 4:
        var a=exhibit(i)
        a.crouched=false
        a.body.reset_pose()
        a.body.advance(.34)
        a.handling.aim=.66
        a.set_look(0.,-.12)
        pose(a,"",.28)
        focus(.693 if i%2==0 else -.863,-.036,1.429,.986 if i==1 else .884,0,-.405 if i==1 else -.345)
        await snap("detail_"+str(i))
    var officer=exhibit(0)
    officer.handling.aim=.0
    pose(officer,"Fire",.15)
    focus(1.06,.192,1.413,.391,0.,-.462)
    await snap("spoust")
    pose(officer,"ReloadEmpty",.277)
    focus(-1.32,-.1,1.223,.603,0.,-.449)
    await snap("zasobnik")
    print("PORTRAITS DONE")
    quit()
