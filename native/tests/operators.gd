extends SceneTree
# Automated bind-pose, motion and live weapon integration checks. Run with godot -s res://tests/operators.gd.
const Motion = preload("res://operators/motion.gd")
var passed:=0
var failed:=0
var views:=[]
var worst:={}
var errors:={}
var count:=0
var evidence:={}
var out=OS.get_environment("PROOF")

func _initialize():
    run.call_deferred()

func check(ok:bool,what:String):
    if ok:
        passed+=1
        print("PASS ",what)
    else:
        failed+=1
        push_error(what)

func person(i:int) -> CityActor:
    var a:=CityActor.new()
    a.config=JSON.parse_string(FileAccess.get_file_as_string("res://data/match.json"))
    a.equipment=JSON.parse_string(FileAccess.get_file_as_string("res://data/equipment.json"))
    a.team=CityRules.DEFENDERS if i<2 else CityRules.ATTACKERS
    a.character_variant=i%2
    a.actor_id=i+1
    root.add_child(a)
    a.set_process(false)
    a.spawn_at(Vector3(i*2,0,0),false)
    a.handling.advance(1.0)
    a.body.advance(.5)
    views.append(a)
    return a

func set_gun(a:CityActor,id:String):
    var item=a.equipment[id]
    a.inventory[item.slot]=id
    a.ammunition[id]={"mag":int(item.magazine),"reserve":int(item.reserve)}
    a.equip(id)
    a.fire_cooldown=0
    a.reload_left=0
    a.fire_was_down=false
    a.handling.reset()
    a.handling.present()
    a.body.reset_pose()

func measure(a:CityActor,key:String,t:float):
    var m=a.body.motion
    var sk=m.sk
    var err:=0.0
    for side in ["L","R"]:
        var grip=m.grip_l if side=="L" else m.grip_r
        var wrist=sk.get_bone_global_pose(m.bones["Palm"+side])
        var reached:Vector3=wrist*((Motion.L_GRIP if side=="L" else Motion.R_GRIP)+Vector3(0,0,.072))
        err=maxf(err,reached.distance_to(grip.origin))
        if not reached.is_finite():err=100.
    var p=m.sk.get_bone_global_pose(m.bones.Weapon)
    var mount=a.mount if a.local_view else a.third_mount
    var actual=m.sk.to_local(mount.global_position)
    var offset=actual.distance_to(p.origin)
    count+=1
    if err>worst.get("error",0.):worst={"error":err,"key":key,"time":t,"shift":m.shoulder_shift}
    for v in [["socket",err],["weapon",offset],["shoulder",m.shoulder_shift]]:
        errors[key+"."+v[0]]=maxf(v[1],errors.get(key+"."+v[0],0.0))

func exercise(a:CityActor,local:bool):
    a.set_local_view(local)
    var key="view" if local else "world"
    for id in ["carbine","quiet","heavy","burst","assault","marksman","auto_scatter","p_dw","dual","g3sg1","machinegun","smoke","utility","bomb"]:
        set_gun(a,id)
        var h=a.handling
        var m=a.body.motion
        var name=key+"."+a.model_kind+"."
        if h.active():
            for clip in h.view_player.get_animation_list():
                if clip=="RESET":continue
                h.play(clip)
                var n=ceili(h.duration*24)
                for frame in range(n+1):
                    var t=frame/float(n)
                    h.elapsed=h.duration*t
                    a.reload_left=(1.0-t)*a.equipment[id].reload if clip.begins_with("Reload") else 0.
                    m.shot_age=h.elapsed if clip.begins_with("Fire") else 10.
                    h.present()
                    a.body.advance(0)
                    measure(a,name+clip,t)
            h.reset()
            h.present()
        for j in 35:
            var y=(j-17)*.085
            a.set_look(0,y)
            a.body.advance(0)
            measure(a,name+"Pitch",y)
        a.set_look(0,0)
        if not h.active():
            for j in range(61):
                var t=j/60.0
                a.reload_left=(1.0-t)*a.equipment[id].get("reload",0.0)
                m.shot_age=t*.6
                a.body.advance(0)
                measure(a,name+"Action",t)
            a.reload_left=0
            m.shot_age=1
    a.set_local_view(false)

func check_running_pose(actor:CityActor) -> void:
    # A single bad toe-off can move the whole torso twice in opposite directions.
    # Measure consecutive poses on the actual rig, including several loop seams.
    for speed:float in [3.25, 4.2, 5.0]:
        set_gun(actor, "carbine")
        var m = actor.body.motion
        var previous_height := 0.0
        var previous_step := 0.0
        var largest_step := 0.0
        var largest_change := 0.0
        actor.velocity = Vector3.FORWARD * speed
        for frame in 180:
            actor.position += actor.velocity / 60.0
            actor.body.advance(1.0 / 60.0)
            var height:float = m.sk.get_bone_global_pose(m.bones.Head).origin.y
            var step := height - previous_height
            if frame >= 30:
                largest_step = maxf(largest_step, absf(step))
                largest_change = maxf(largest_change, absf(step - previous_step))
            previous_step = step
            previous_height = height
        check(largest_step < .016 and largest_change < .010,
              "run at %.2f m/s, vertical head step %.4f m, change %.4f m" % [speed, largest_step, largest_change])

func run():
    var camera=Camera3D.new()
    root.add_child(camera)
    camera.current=true
    for i in 4:
        var a=person(i)
        var v=a.body.visual
        var sk=a.body.motion.sk
        var library=v.get_node("AnimationPlayer")
        check(v.scene_file_path.ends_with(a.body.ROSTER[i]+".glb") and sk.get_bone_count()==54,v.scene_file_path+" 54 bones")
        check(library.get_animation_list().size()==63 and library.has_animation("KneelReload"),"63 clips")
        check(sk.get_bone_parent(sk.find_bone("Tip0R"))==sk.find_bone("Digit0R") and sk.get_bone_parent(sk.find_bone("End0R"))==sk.find_bone("Tip0R") and sk.get_bone_parent(sk.find_bone("ThumbTipL"))==sk.find_bone("ThumbL"),"thumb, linked finger")
        var valid=true
        for mesh in [a.body.suit,a.body.arms,a.body.gloves,a.body.sleeves_fp]:
            for j in mesh.mesh.get_surface_count():
                var mat=mesh.get_active_material(j)
                if mat==null or mat.albedo_texture==null or mat.normal_texture==null or not mat.normal_enabled or mat.roughness_texture==null:valid=false
        check(valid,"surface maps")
    check_running_pose(views[2])
    var a:CityActor=views[0]
    var replica:CityActor=views[1]
    var m=a.body.motion
    a.velocity=Vector3(3.5355,0,-3.5355)
    a.body.advance(.3)
    check(m.run>.99 and m.motion>.99 and m.heading.x>.69 and m.heading.z<-.69,"forward strafe")
    a.velocity=Vector3(0,3.8,0)
    a.body.advance(.25)
    check(m.air>.95 and m.ascend>0,"jump")
    a.velocity=Vector3.ZERO
    a.body.advance(.075)
    check(m.land>.89,"land")
    a.crouched=true
    a.body.advance(.4)
    check(m.crouch>.99 and m.pose.Head.origin.y<1.17,"kneeling")
    print("KNEE ",m.pose.ShinR.origin," HEAD ",m.pose.Head.origin)
    a.crouched=false
    a.body.advance(.4)
    a.set_look(1.,.15)
    a.body.advance(.04)
    check(m.turn!=0 and m.turn_phase>0,"planted turn")
    a.set_look(0,0)
    set_gun(a,"carbine")
    m=a.body.motion
    var initial=m.pose.Digit0R.basis
    check(a.try_fire(true),"shot accepted")
    a.handling.advance(.032)
    a.handling.present()
    a.body.advance(.032)
    check(m.shot_age<.04 and not initial.is_equal_approx(m.pose.Digit0R.basis),"index finger acts")
    a.handling.advance(.2)
    a.start_reload()
    a.step(.64,{},false)
    a.body.advance(.64)
    check(m.reload_t>0.1 and m.reload_t<.4,"live reload")
    a.body.using_item=true
    a.take_hit(30,false)
    replica.apply_snapshot(a.snapshot())
    replica.body.advance(.04)
    check(replica.body.shot_serial==a.body.shot_serial and replica.body.hit_serial>0 and replica.body.variant==a.body.variant and replica.body.using_item and replica.body.motion.reload_t>0.1,"remote shot, reload, interaction, hit and selected model")
    a.take_hit(500,false)
    a.body.advance(1.)
    check(m.pose.Head.origin.y<.36 and not a.alive,"death")
    a.spawn_at(Vector3.ZERO,false)
    check(a.alive and a.body.motion.fallen==0 and a.body.motion.pose.Head.origin.y>1.5,"reset to standing")
    for member:CityActor in views:
        camera.current=true
        exercise(member,false)
        exercise(member,true)
    print("WORST ",worst)
    var bad:=[]
    for k in errors:
        if not k.ends_with("shoulder") and errors[k]>.010:bad.append([k,errors[k]])
    print("OFF TARGET ",bad.slice(0,18))
    check(bad.is_empty(),"grip targets and mounted weapons within 10 mm")
    evidence={"pass":passed,"fail":failed,"samples":count,"worst":worst,"errors":errors}
    if not out.is_empty():
        var f=FileAccess.open(out+"/runtime.json",FileAccess.WRITE)
        f.store_string(JSON.stringify(evidence,"  "))
        f.close()
    for v in views:v.queue_free()
    await create_timer(1.15).timeout
    print("OPERATORS ",passed," passed, ",failed," failed, ",count," poses")
    quit(1 if failed>0 else 0)

