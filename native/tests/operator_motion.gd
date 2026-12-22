extends "res://tests/operators.gd"
# Inspect discontinuities of both wrists, both elbows, shoulders, and the animated grip coordinate frame.
func run():
    var camera=Camera3D.new()
    root.add_child(camera)
    camera.current=true
    var a=person(0)
    var samples:=0
    var measure_rows={}
    var issues=[]
    for local in [false,true]:
        a.set_local_view(local)
        if not local:camera.current=true
        for id in ["carbine","quiet","heavy","burst","assault","marksman"]:
            set_gun(a,id)
            var h=a.handling
            for action in ["Reload","ReloadEmpty","Attach","Detach","Fire","Inspect","Draw","Holster"]:
                if not h.view_player.has_animation(action):continue
                h.play(action)
                var n=ceili(h.duration*60)
                var row={}
                var prev={}
                var peak:float=.0
                var event:=""
                var speed:float=0.
                for j in range(n+1):
                    var t=j/float(n)
                    h.elapsed=h.duration*t
                    a.reload_left=(1.0-t)*a.equipment[id].reload if action.begins_with("Reload") else 0.
                    a.body.motion.shot_age=h.elapsed if action=="Fire" else 10.
                    h.present()
                    a.body.advance(0)
                    var m=a.body.motion
                    for joint in ["HandL","HandR","PalmL","PalmR","ForearmL","ForearmR","ArmL","ArmR"]:
                        var pose:Transform3D=m.sk.get_bone_global_pose(m.bones[joint])
                        if j>0:
                            var prior:Transform3D=prev[joint]
                            var angle:=rad_to_deg(prior.basis.get_rotation_quaternion().angle_to(pose.basis.get_rotation_quaternion()))
                            var travel:=prior.origin.distance_to(pose.origin)
                            if angle>peak:
                                peak=angle
                                event=joint+" @"+str(snappedf(t,.001))
                            speed=maxf(speed,travel)
                        prev[joint]=pose
                    samples+=1
                row={"peak_angle":peak,"peak_travel":speed,"peak_location":event}
                var key=("fp." if local else "world.")+a.model_kind+"."+action
                measure_rows[key]=row
                if peak>40. or speed>.125:issues.append([key,snappedf(peak,.1),snappedf(speed,.001),event])
    print("MOTION ",samples," poses, ",measure_rows.size()," series. Discontinuities ",issues)
    if not out.is_empty():
        var f=FileAccess.open(out+"/dynamics.json",FileAccess.WRITE)
        f.store_string(JSON.stringify({"samples":samples,"series":measure_rows,"issues":issues},"  "))
        f.close()
    a.queue_free()
    await process_frame
    await process_frame
    quit(1 if issues else 0)

