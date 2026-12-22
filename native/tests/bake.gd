extends SceneTree
# Sample the live pose solver, including contact and direction checks. No independent animation source.
const Motion := preload("res://operators/motion.gd")
var sk:Skeleton3D
var library := {}
var metrics := {}
var base := OS.get_environment("B")
func _initialize():
    call_deferred("bake")

func record(label:String, duration:float, props:Dictionary, progress:Callable=func(_m,_t): pass) -> void:
    var m=Motion.new()
    m.bind(sk)
    for k in props:m.set(k,props[k])
    var d={"time":[],"bones":{}}
    var stride:=label.begins_with("Run") or label.begins_with("Crouch") or label.begins_with("Walk")
    var n=ceili(duration*30)
    var slow:=is_equal_approx(duration,TAU/2.35)
    if slow:n=80;duration=n/30.
    var row={"max_grip":0.0,"max_foot":0.0,"max_shift":0.0,"max_drift":0.0,"max_gap":0.0,"max_length":0.0,"max_angle":0.0,"samples":0,"seconds":duration}
    var anchors={}
    for i in sk.get_bone_count():d.bones[sk.get_bone_name(i)]=[]
    for frame in range(2*n+1):
        var t=frame/float(2*n)
        m.time=t*duration
        m.cycle=fposmod(t+m.clip_phase(),1.) if stride else t
        if slow:m.time=t*TAU/2.35
        progress.call(m,t)
        m.evaluate()
        row.max_grip=maxf(row.max_grip,m.reach_error)
        row.max_foot=maxf(row.max_foot,m.foot_error)
        row.max_shift=maxf(row.max_shift,m.shoulder_shift)
        for side in ["L","R"]:
            var index=0 if side=="L" else 1
            var hand=sk.get_bone_global_pose(m.bones["Palm"+side])
            var grip=m.grip_l if side=="L" else m.grip_r
            var diff=hand*((Motion.L_GRIP if index==0 else Motion.R_GRIP)+Vector3(0,0,.072))-grip.origin
            row.max_grip=maxf(row.max_grip,diff.length())
            row.max_angle=maxf(row.max_angle,rad_to_deg(hand.basis.get_rotation_quaternion().angle_to(grip.basis.get_rotation_quaternion())))
            for k in ["Forearm","Hand","Shin","Boot"]:
                var j=m.bones[k+side]
                row.max_length=maxf(row.max_length,absf(sk.get_bone_pose_position(j).length()-sk.get_bone_rest(j).origin.length()))
            if m.ground[index]:
                var boot=sk.get_bone_global_pose(m.bones["Boot"+side])
                var sole=boot*Vector3(0,-.085,0)+m.heading*t*m.step_length()
                if not anchors.has(side): anchors[side]=sole
                row.max_gap=maxf(row.max_gap,absf(sole.y))
                row.max_drift=maxf(row.max_drift,sole.distance_to(anchors[side]))
                row.samples+=1
            else:
                anchors.erase(side)
        if slow and frame%2:continue
        d.time.append(duration*t)
        for j in sk.get_bone_count():
            var p=sk.get_bone_pose_position(j)
            var q=sk.get_bone_pose_rotation(j)
            assert(p.is_finite() and q.is_finite())
            d.bones[sk.get_bone_name(j)].append([p.x,p.y,p.z,q.x,q.y,q.z,q.w])
    metrics[label]=row
    library[label]=d
    if row.max_grip>.01 or row.max_foot>.008 or row.max_drift>.015 or row.max_angle>2 or row.max_length>.001:print("CHECK ",label," ",row)

func bake():
    var actor=load("res://operators/policie_stit.glb").instantiate()
    root.add_child(actor)
    sk=actor.find_child("Skeleton3D",true,false)
    record("Idle",TAU/2.35,{})
    record("Aim",.36,{},func(m,t):m.ads=smoothstep(0,1,t))
    record("Scan",1.6,{"ads":1.0},func(m,t):m.pitch=.82*sin(t*TAU))
    var directions={"Forward":Vector3.FORWARD,"Back":Vector3.BACK,"Left":Vector3.LEFT,"Right":Vector3.RIGHT,"ForwardLeft":Vector3(-1,0,-1).normalized(),"ForwardRight":Vector3(1,0,-1).normalized(),"BackLeft":Vector3(-1,0,1).normalized(),"BackRight":Vector3(1,0,1).normalized()}
    for key in directions:
        for gait in ["Walk","Run","Crouch"]:
            var speed={"Walk":2.35,"Run":5.0,"Crouch":1.85}[gait]
            var stride={"Walk":1.48,"Run":2.64,"Crouch":1.14}[gait]
            record(gait+key,roundf(30.*stride/speed)/30.,{"motion":1.0,"run":float(gait=="Run"),"heading":directions[key],"crouch":float(gait=="Crouch")})
    for s in [-1,1]:
        record("TurnLeft" if s==1 else "TurnRight",.59,{"turn":s*PI/2},func(m,t):
            m.turn_phase=t
            m.yaw_offset=-m.turn*smoothstep(.04,.91,t))
    record("KneelDown",.32,{},func(m,t):m.crouch=smoothstep(0,1,t))
    record("KneelIdle",TAU/2.35,{"crouch":1.0})
    record("KneelUp",.32,{},func(m,t):m.crouch=1.0-smoothstep(0,1,t))
    record("Jump",.35,{},func(m,t):
        m.air=smoothstep(0,.7,t)
        m.ascend=1-t)
    record("Fall",.41,{"air":1.0},func(m,t):
        m.air=1-.7*smoothstep(.58,1,t)
        m.ascend=-t)
    record("Land",.25,{},func(m,t):
        m.air=.3*(1-smoothstep(0,.22,t))
        m.land=m.gate(t,0,.24,.31,1))
    for k in ["pistol","smg","rifle","shotgun","marksman"]:
        var kind=k.capitalize()
        record(kind+"Hold",TAU/2.35,{"kind":k})
        record(kind+"Fire",.61 if k=="shotgun" else .23,{"kind":k,"kick":.073 if k in ["shotgun","marksman"] else .038},func(m,_t):m.shot_age=m.time)
        record(kind+"Reload",{"pistol":1.65,"smg":2.1,"rifle":2.25,"shotgun":2.4,"marksman":2.55}[k],{"kind":k},func(m,t):m.reload_t=t)
    record("KneelFire",.23,{"crouch":1.0},func(m,_t):m.shot_age=m.time)
    record("KneelReload",2.25,{"crouch":1.0},func(m,t):m.reload_t=t)
    record("Draw",.28,{},func(m,t):m.equip=1-smoothstep(0,1,t))
    record("Holster",.23,{},func(m,t):m.equip=smoothstep(0,1,t))
    record("KnifeIdle",TAU/2.35,{"kind":"blade"})
    record("Slash",.51,{"kind":"blade"},func(m,_t):m.shot_age=m.time)
    record("Stab",.74,{"kind":"blade","stab":true},func(m,_t):m.shot_age=m.time)
    record("GrenadeReady",TAU/2.35,{"kind":"grenade"})
    record("Throw",.54,{"kind":"grenade"},func(m,_t):m.shot_age=m.time)
    record("Carry",TAU/2.35,{"kind":"bomb"})
    for k in ["Plant","Defuse"]:
        record(k,2.1,{"crouch":1.0,"kind":"bomb" if k=="Plant" else "pistol"},func(m,t):m.action=m.gate(t,0,.18,.81,1))
    record("Hit",.36,{},func(m,_t):m.hit_age=m.time)
    record("Death",.93,{},func(m,t):
        m.hit_age=m.time
        m.fallen=t)
    for pair in [["clips.json",library],["contacts.json",metrics]]:
        var file=FileAccess.open(base+"/"+pair[0],FileAccess.WRITE)
        file.store_string(JSON.stringify(pair[1],"",false,true))
        file.close()
    print("Baked ",library.size()," actions.")
    quit()

