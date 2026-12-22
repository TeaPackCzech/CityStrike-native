extends "res://tests/reel.gd"
# Close focus at 60 Hz. Sample the live weapon player and the weight-bearing glove.
func run():
    setup_stage()
    var lamps=stage.find_children("*","DirectionalLight3D",false,false)
    lamps[0].directional_shadow_max_distance=5.
    lamps[0].directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
    lamps[0].shadow_normal_bias=.21
    lamps[2].light_energy=1.02
    environment.ambient_light_energy=.338
    var a=person(0)
    await process_frame
    for shot in 4:
        set_gun(a,["carbine","burst","assault","carbine"][shot])
        var sk=a.body.motion.sk
        var prev=Vector3.ZERO
        var n=[150,150,126,234][shot]
        for j in n:
            var u=j/float(n-1)
            var t=j/60.
            var id=""
            var f=0.
            if shot==3:
                id="ReloadEmpty"
                f=smoothstep(.03,.98,u)
            elif shot!=2:
                var since=t-(.71 if shot==0 else .87)
                var seconds=a.handling.view_player.get_animation("Fire").length
                if since>=.0 and since<seconds:
                    id="Fire"
                    f=since/seconds
                a.handling.aim=smoothstep(.22,.6,t)*(1.-smoothstep(1.48,2.1,t))
            a.body.motion.time=t
            pose(a,id,f)
            var l=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("PalmL")).origin
            var r=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("PalmR")).origin
            var target=r.lerp(l,.42)
            var angle=1.43-.78*u
            var height=.34
            var elev=.14-.38*u
            if shot==1:
                angle=.98+1.09*u
                height=.262
                elev=-.225+.45*u
            if shot==2:
                target=l.lerp(r,.11)
                angle=-1.5+1.19*u
                elev=.12-.76*u
                height=.295
            if shot==3:
                target=l.lerp(r,.30)
                angle=-1.59+.42*sin(u*PI)
                height=.509
                elev=.11-.23*sin(u*PI)
            prev=target if j==0 else prev.lerp(target,.22 if shot!=3 else .29)
            focus(angle,elev,prev.y,height,prev.x,prev.z)
            await roll()
    print("REEL DONE ",frames)
    quit()

